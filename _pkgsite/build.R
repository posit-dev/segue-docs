# Writes the segue reference pages into reference/ with pkgsite.
#
# Run from the root of this project:
#
#   Rscript _pkgsite/build.R                # clones or updates posit-dev/segue
#   Rscript _pkgsite/build.R ../segue       # uses a local checkout instead
#
# The templates and the index grouping are set in the `pkgsite` section of
# _quarto.yml.

library(pkgsite)

args <- commandArgs(trailingOnly = TRUE)

if (length(args) > 0) {
  pkg <- args[1]
} else {
  pkg <- file.path("_packages", "segue")
  if (dir.exists(pkg)) {
    system2("git", c("-C", pkg, "pull", "--quiet"))
  } else {
    dir.create("_packages", showWarnings = FALSE)
    system2(
      "git",
      c("clone", "--quiet", "https://github.com/posit-dev/segue", pkg)
    )
  }
}

stopifnot(file.exists(file.path(pkg, "DESCRIPTION")))

# Remove pages for topics that no longer exist
unlink("reference", recursive = TRUE)

write_reference(
  pkg = pkg,
  quarto_file_path = ".",
  examples = TRUE
)

# pkgsite indents each description with non-breaking spaces. Mark them with
# a class instead, so styles.scss can lay out the index.
index <- file.path("reference", "index.qmd")
lines <- readLines(index)
desc <- grepl("^(&nbsp;)+", lines)
lines[desc] <- paste0("[", sub("^(&nbsp;)+", "", lines[desc]), "]{.ref-desc}")
writeLines(lines, index)
