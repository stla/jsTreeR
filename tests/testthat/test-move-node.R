resolve_pkg_file <- function(...) {
  rel <- file.path(...)
  candidates <- c(
    file.path("..", "..", "inst", rel),
    file.path("inst", rel),
    system.file(rel, package = "jsTreeR")
  )
  found <- candidates[nzchar(candidates) & file.exists(candidates)]
  if (length(found) == 0L) {
    stop("Could not locate package file: ", rel)
  }
  normalizePath(found[1L], winslash = "/", mustWork = TRUE)
}

to_file_url <- function(path) {
  norm <- normalizePath(path, winslash = "/", mustWork = TRUE)
  paste0("file://", ifelse(startsWith(norm, "/"), "", "/"), norm)
}

find_headless_browser <- function() {
  candidates <- c(
    Sys.which(c("google-chrome", "chromium", "chromium-browser", "chrome", "msedge")),
    if (.Platform$OS.type == "windows") {
      c(
        file.path(Sys.getenv("PROGRAMFILES"), "Google/Chrome/Application/chrome.exe"),
        file.path(Sys.getenv("PROGRAMFILES(X86)"), "Google/Chrome/Application/chrome.exe"),
        file.path(Sys.getenv("LOCALAPPDATA"), "Google/Chrome/Application/chrome.exe"),
        file.path(Sys.getenv("PROGRAMFILES(X86)"), "Microsoft/Edge/Application/msedge.exe"),
        file.path(Sys.getenv("PROGRAMFILES"), "Microsoft/Edge/Application/msedge.exe")
      )
    } else if (identical(Sys.info()[["sysname"]], "Darwin")) {
      c(
        "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
        "/Applications/Chromium.app/Contents/MacOS/Chromium"
      )
    }
  )
  candidates <- unname(candidates[nzchar(candidates) & file.exists(candidates)])
  if (length(candidates) == 0L) NULL else candidates[1L]
}

run_jstreer_browser_suite <- function() {
  browser <- find_headless_browser()
  skip_if(is.null(browser), "No headless Chromium/Chrome/Edge browser available.")

  jq <- jquerylib::jquery_core(major_version = 3, minified = TRUE)
  jq_path <- system.file(jq$src$file, jq$script, package = jq$package)
  jstree_path <- resolve_pkg_file("htmlwidgets", "lib", "jstree", "dist", "jstree.min.js")
  jstreer_path <- resolve_pkg_file("htmlwidgets", "jstreer.js")

  html_path <- tempfile(fileext = ".html")
  user_dir <- tempfile("chrome_profile_")
  dir.create(user_dir, recursive = TRUE)
  on.exit(unlink(c(html_path, user_dir), recursive = TRUE, force = TRUE), add = TRUE)

  html <- paste(
    "<!DOCTYPE html>",
    "<html>",
    "<head><meta charset='utf-8'></head>",
    "<body>",
    "<div id='tree_reorder'></div>",
    "<div id='tree_to_folder'></div>",
    "<div id='tree_to_root'></div>",
    "<div id='tree_between'></div>",
    "<pre id='result'></pre>",
    sprintf("<script src='%s'></script>", to_file_url(jq_path)),
    sprintf("<script src='%s'></script>", to_file_url(jstree_path)),
    "<script>",
    "var shinyCalls = [];",
    "var errors = [];",
    "window.onerror = function(msg, src, line, col, err) {",
    "  errors.push(err ? (err.name + ': ' + err.message) : msg);",
    "};",
    "window.HTMLWidgets = {",
    "  shinyMode: true,",
    "  widget: function(def) { window.__jstreerDef = def; }",
    "};",
    "window.Shiny = {",
    "  addCustomMessageHandler: function() {},",
    "  setInputValue: function(name, value, opts) {",
    "    shinyCalls.push({ name: name, value: value, opts: opts || null });",
    "  }",
    "};",
    "</script>",
    sprintf("<script src='%s'></script>", to_file_url(jstreer_path)),
    "<script>",
    "function runScenario(elId, actionFn) {",
    "  return new Promise(function(resolve) {",
    "    var el = document.getElementById(elId);",
    "    var inst = window.__jstreerDef.factory(el, 400, 400);",
    "    $('#' + elId).on('ready.jstree', function(e, data) {",
    "      shinyCalls.length = 0;",
    "      var beforeErrors = errors.length;",
    "      try {",
    "        actionFn(data.instance);",
    "      } catch (err) {",
    "        errors.push(err.name + ': ' + err.message);",
    "      }",
    "      resolve({",
    "        errors: errors.slice(beforeErrors),",
    "        shinyCalls: shinyCalls.slice()",
    "      });",
    "    });",
    "    inst.renderValue({",
    "      data: [",
    "        { text: 'A' },",
    "        { text: 'B', children: [{ text: 'B1' }] },",
    "        { text: 'C', children: [{ text: 'C1' }] }",
    "      ],",
    "      dragAndDrop: true,",
    "      checkCallback: true,",
    "      theme: 'default',",
    "      multiple: false,",
    "      checkbox: false,",
    "      search: false,",
    "      types: false,",
    "      unique: false,",
    "      sort: false,",
    "      wholerow: false,",
    "      contextMenu: false,",
    "      grid: false,",
    "      selectLeavesOnly: false,",
    "      checkWithText: true,",
    "      coreOptions: {}",
    "    });",
    "  });",
    "}",
    "$(function() {",
    "  var keepAlive = setInterval(function() {}, 50);",
    "  Promise.all([",
    "    runScenario('tree_reorder', function(tree) {",
    "      var rootChildren = tree.get_node('#').children;",
    "      tree.move_node(rootChildren[0], '#', 2);",
    "    }),",
    "    runScenario('tree_to_folder', function(tree) {",
    "      var rootChildren = tree.get_node('#').children;",
    "      tree.move_node(rootChildren[0], rootChildren[2], 'last');",
    "    }),",
    "    runScenario('tree_to_root', function(tree) {",
    "      var rootChildren = tree.get_node('#').children;",
    "      var c1 = tree.get_node(rootChildren[2]).children[0];",
    "      tree.move_node(c1, '#', 0);",
    "    }),",
    "    runScenario('tree_between', function(tree) {",
    "      var rootChildren = tree.get_node('#').children;",
    "      var b1 = tree.get_node(rootChildren[1]).children[0];",
    "      tree.move_node(b1, rootChildren[2], 'last');",
    "    })",
    "  ]).then(function(results) {",
    "    document.getElementById('result').textContent = JSON.stringify({",
    "      reorder: results[0],",
    "      to_folder: results[1],",
    "      to_root: results[2],",
    "      between_folders: results[3]",
    "    });",
    "    clearInterval(keepAlive);",
    "  });",
    "});",
    "</script>",
    "</body>",
    "</html>",
    sep = "\n"
  )
  writeLines(html, html_path, useBytes = TRUE)

  args <- c(
    "--headless",
    "--disable-gpu",
    "--no-sandbox",
    "--dump-dom",
    "--virtual-time-budget=5000",
    paste0("--user-data-dir=", normalizePath(user_dir, winslash = "/", mustWork = TRUE)),
    to_file_url(html_path)
  )
  out <- system2(browser, args = args, stdout = TRUE, stderr = FALSE)
  dom <- paste(out, collapse = "\n")
  m <- regexec("<pre id=\"result\">(.*?)</pre>", dom)
  parts <- regmatches(dom, m)[[1L]]
  expect_true(length(parts) >= 2L && nzchar(parts[2L]))
  jsonlite::fromJSON(parts[2L], simplifyVector = FALSE)
}

test_that("move_node.jstree handles root reordering, root-to-folder, folder-to-root, and folder-to-folder moves", {
  suite <- run_jstreer_browser_suite()

  # 1. Reordering root-level nodes under '#'
  res_reorder <- suite$reorder
  expect_equal(res_reorder$errors, list())
  moved_reorder <- Filter(function(x) x$name == "jsTreeMoved:jsTreeR.copied", res_reorder$shinyCalls)
  expect_length(moved_reorder, 1L)
  expect_equal(moved_reorder[[1L]]$value$from$instance, "tree_reorder")
  expect_equal(unlist(moved_reorder[[1L]]$value$from$path), "A")
  expect_equal(moved_reorder[[1L]]$value$from$position, 0L)
  expect_equal(moved_reorder[[1L]]$value$to$instance, "tree_reorder")
  expect_equal(unlist(moved_reorder[[1L]]$value$to$path), "A")
  expect_equal(moved_reorder[[1L]]$value$to$position, 1L)

  tree_reorder <- Filter(function(x) x$name == "tree_reorder:jsTreeR.list", res_reorder$shinyCalls)
  expect_length(tree_reorder, 1L)
  expect_equal(
    vapply(tree_reorder[[1L]]$value, function(n) n$text, character(1L)),
    c("B", "A", "C")
  )

  # 2. Moving a root-level node into a folder
  res_to_folder <- suite$to_folder
  expect_equal(res_to_folder$errors, list())
  moved_to_folder <- Filter(function(x) x$name == "jsTreeMoved:jsTreeR.copied", res_to_folder$shinyCalls)
  expect_length(moved_to_folder, 1L)
  expect_equal(unlist(moved_to_folder[[1L]]$value$from$path), "A")
  expect_equal(moved_to_folder[[1L]]$value$from$position, 0L)
  expect_equal(unlist(moved_to_folder[[1L]]$value$to$path), c("C", "A"))
  expect_equal(moved_to_folder[[1L]]$value$to$position, 1L)

  # 3. Moving a nested node up to root '#'
  res_to_root <- suite$to_root
  expect_equal(res_to_root$errors, list())
  moved_to_root <- Filter(function(x) x$name == "jsTreeMoved:jsTreeR.copied", res_to_root$shinyCalls)
  expect_length(moved_to_root, 1L)
  expect_equal(unlist(moved_to_root[[1L]]$value$from$path), c("C", "C1"))
  expect_equal(moved_to_root[[1L]]$value$from$position, 0L)
  expect_equal(unlist(moved_to_root[[1L]]$value$to$path), "C1")
  expect_equal(moved_to_root[[1L]]$value$to$position, 0L)

  # 4. Moving a nested node between non-root folders preserves old parent path
  res_between <- suite$between_folders
  expect_equal(res_between$errors, list())
  moved_between <- Filter(function(x) x$name == "jsTreeMoved:jsTreeR.copied", res_between$shinyCalls)
  expect_length(moved_between, 1L)
  expect_equal(unlist(moved_between[[1L]]$value$from$path), c("B", "B1"))
  expect_equal(moved_between[[1L]]$value$from$position, 0L)
  expect_equal(unlist(moved_between[[1L]]$value$to$path), c("C", "B1"))
  expect_equal(moved_between[[1L]]$value$to$position, 1L)
})
