# Runs after `quarto render`. Uses downlit to turn R function names in code
# blocks and inline code into links to their documentation:
#
# - segue functions link to this site's reference pages (reference/).
# - Functions from other packages, such as dplyr or base R, link to their
#   published documentation.
#
# SAS code blocks are left alone. Based on spark.rstudio.com's _post-render.R.

if (!requireNamespace("downlit", quietly = TRUE)) {
  message("downlit: not installed, skipping. Install it with install.packages(\"downlit\").")
  quit(status = 0)
}

site_dir <- "_site"

# Quarto lists the files it just rendered. When every page came from the
# freeze cache it can be empty, so fall back to the whole output folder.
output_files <- strsplit(Sys.getenv("QUARTO_PROJECT_OUTPUT_FILES"), "\n")[[1]]
html_files <- output_files[grepl("\\.html$", output_files)]
if (length(html_files) == 0) {
  html_files <- list.files(site_dir, pattern = "\\.html$", recursive = TRUE, full.names = TRUE)
}
html_files <- html_files[file.exists(html_files)]

if (length(html_files) == 0) {
  message("downlit: no HTML files found, skipping")
  quit(status = 0)
}

# Treat segue as loaded on every page, so inline code such as `sas_round()`
# is linked even on pages without a library(segue) call.
options(downlit.attached = union("segue", getOption("downlit.attached")))

site_root <- normalizePath(site_dir)

# downlit links every exported segue function, but functions marked
# `@keywords internal` (such as exact_binom_test_sas()) have no reference
# page. Remove those links and keep their text.
unlink_missing_pages <- function(file) {
  doc <- xml2::read_html(file)
  links <- xml2::xml_find_all(doc, "//a[starts-with(@href, '.') and contains(@href, 'reference/')]")
  hrefs <- sub("#.*$", "", xml2::xml_attr(links, "href"))
  missing <- !file.exists(file.path(dirname(file), hrefs))
  if (!any(missing)) {
    return(invisible())
  }
  for (link in links[missing]) {
    for (child in xml2::xml_contents(link)) {
      xml2::xml_add_sibling(link, child, .where = "before")
    }
    xml2::xml_remove(link)
  }
  xml2::write_html(doc, file)
}

message(sprintf("downlit: linking R functions in %d HTML file(s)", length(html_files)))

for (file in html_files) {
  # Link segue functions with a path relative to this page, so the links work
  # wherever the site is hosted (Posit Connect, GitHub Pages, a local preview).
  rel <- substring(normalizePath(file), nchar(site_root) + 2)
  depth <- lengths(regmatches(rel, gregexpr("/", rel)))
  base <- if (depth == 0) "." else paste(rep("..", depth), collapse = "/")
  options(downlit.local_packages = c(segue = base))

  downlit::downlit_html_path(file, file, classes = downlit::classes_pandoc())
  unlink_missing_pages(file)
}

message("downlit: done")
