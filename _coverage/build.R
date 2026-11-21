# Computes the test coverage of segue and saves it for coverage.qmd.
#
# Run from the root of this project:
#
#   Rscript _coverage/build.R                     # main on GitHub
#   Rscript _coverage/build.R v0.1.0              # a tag or release
#   Rscript _coverage/build.R 046b2ac             # a commit SHA
#   Rscript _coverage/build.R my-branch           # a branch on GitHub
#   Rscript _coverage/build.R --local ../segue    # a local working tree
#
# Writes data/coverage.rds, one SVG badge per R file in assets/coverage/,
# and a badge for the whole package in assets/coverage-badge.svg.

library(cli)
options(rlang_backtrace_on_error = "none")

repo_url <- "https://github.com/posit-dev/segue"
clone_dir <- file.path("_packages", "segue")
badge_dir <- file.path("assets", "coverage")
# Outside badge_dir so it can't clash with the badge for R/segue.R.
overall_badge <- file.path("assets", "coverage-badge.svg")
out_file <- file.path("data", "coverage.rds")

git <- function(...) {
  res <- suppressWarnings(
    system2("git", c("-C", clone_dir, ...), stdout = TRUE, stderr = TRUE)
  )
  status <- attr(res, "status")
  if (is.null(status)) {
    status <- 0L
  }
  list(out = res, ok = status == 0L)
}

args <- commandArgs(trailingOnly = TRUE)

local_path <- NULL
if (length(args) > 0 && args[1] == "--local") {
  if (length(args) < 2) {
    cli_abort("{.arg --local} needs the path to a segue checkout.")
  }
  local_path <- normalizePath(args[2], mustWork = TRUE)
  ref <- "local"
} else if (length(args) > 0) {
  ref <- args[1]
} else {
  ref <- "main"
}

if (!is.null(local_path)) {
  pkg <- local_path
  ref_type <- "local"
  sha <- NA_character_
  commit_date <- NA_character_
  local_git <- suppressWarnings(system2(
    "git",
    c("-C", pkg, "rev-parse", "HEAD"),
    stdout = TRUE,
    stderr = TRUE
  ))
  if (is.null(attr(local_git, "status"))) {
    sha <- local_git[1]
  }
} else {
  cli_progress_step("Updating {.path {clone_dir}}")
  if (!dir.exists(clone_dir)) {
    dir.create(dirname(clone_dir), showWarnings = FALSE)
    system2("git", c("clone", "--quiet", repo_url, clone_dir))
  }
  fetched <- git("fetch", "--quiet", "--tags", "--prune", "--force", "origin")
  if (!fetched$ok) {
    cli_abort(c("Can't fetch from {.url {repo_url}}.", fetched$out))
  }

  # Check the remote branch before the bare name, so a branch reflects GitHub
  # rather than a stale local branch in the clone.
  candidates <- c(
    branch = paste0("refs/remotes/origin/", ref),
    tag = paste0("refs/tags/", ref),
    sha = ref
  )
  sha <- NA_character_
  ref_type <- NA_character_
  for (type in names(candidates)) {
    res <- git(
      "rev-parse",
      "--verify",
      "--quiet",
      paste0(candidates[[type]], "^{commit}")
    )
    if (res$ok) {
      sha <- res$out[1]
      ref_type <- type
      break
    }
  }
  if (is.na(sha)) {
    cli_abort(
      "{.val {ref}} is not a branch, tag, or commit in {.url {repo_url}}."
    )
  }
  commit_date <- git("log", "-1", "--format=%cI", sha)$out[1]

  # Export the commit instead of checking it out, so _pkgsite/build.R keeps
  # the checkout it expects.
  pkg <- file.path(tempfile("segue-"), "segue")
  dir.create(pkg, recursive = TRUE)
  cli_progress_step("Exporting {ref_type} {.val {ref}} ({substr(sha, 1, 7)})")
  status <- system(paste(
    "git -C",
    shQuote(clone_dir),
    "archive",
    sha,
    "| tar -x -C",
    shQuote(pkg)
  ))
  if (status != 0) {
    cli_abort("Can't export {.val {sha}}.")
  }
}

if (!file.exists(file.path(pkg, "DESCRIPTION"))) {
  cli_abort("No {.file DESCRIPTION} in {.path {pkg}}.")
}

cli_progress_step("Installing segue's dependencies")
remotes::install_deps(pkg, dependencies = TRUE, upgrade = "never", quiet = TRUE)

cli_progress_step("Running the tests with covr")
cov <- covr::package_coverage(pkg, quiet = TRUE)

# One file name per element of `cov`. The rows of as.data.frame(cov) are
# sorted, so they can't be used to subset `cov`.
cov_files <- vapply(
  unclass(cov),
  function(x) {
    getSrcFilename(x$srcref, full.names = TRUE)
  },
  character(1)
)
cov_files <- file.path("R", basename(cov_files))
files <- sort(unique(cov_files))

per_file <- lapply(files, function(f) {
  sub_cov <- cov[cov_files == f]
  counts <- covr::tally_coverage(sub_cov, by = "line")
  data.frame(
    file = f,
    lines = nrow(counts),
    covered = sum(counts$value > 0),
    percent = covr::percent_coverage(sub_cov)
  )
})
summary <- tibble::as_tibble(do.call(rbind, per_file))

cli_progress_step("Writing badges to {.path {badge_dir}}")
unlink(badge_dir, recursive = TRUE)
dir.create(badge_dir, recursive = TRUE)
covr::badge(cov, overall_badge, label = "coverage")
for (f in files) {
  covr::badge(
    cov[cov_files == f],
    file.path(
      badge_dir,
      paste0(tools::file_path_sans_ext(basename(f)), ".svg")
    ),
    label = basename(f)
  )
}

desc <- read.dcf(file.path(pkg, "DESCRIPTION"), fields = "Version")

result <- list(
  coverage = cov,
  ref = ref,
  ref_type = ref_type,
  sha = sha,
  date = commit_date,
  computed = Sys.time(),
  versions = c(
    segue = unname(desc[1, "Version"]),
    covr = as.character(packageVersion("covr")),
    R = paste(R.version$major, R.version$minor, sep = ".")
  ),
  percent = covr::percent_coverage(cov),
  summary = summary
)

dir.create(dirname(out_file), showWarnings = FALSE)
saveRDS(result, out_file)
cli_progress_done()

cli_alert_success(
  "segue {.val {ref}}: {round(result$percent, 1)}% coverage, written to {.path {out_file}}"
)
