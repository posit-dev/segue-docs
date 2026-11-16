# Copies the comparison results the site needs from the r-to-sas-comparisons
# repository into data/. Run from the root of this project:
#
#   Rscript data-raw/prepare-data.R [path to r-to-sas-comparisons]
#
# The .rds files keep the doubles bit-for-bit, so no values are re-parsed.

library(haven)
library(dplyr)

args <- commandArgs(trailingOnly = TRUE)
src <- if (length(args) > 0) args[1] else "../r-to-sas-comparisons"
res <- file.path(src, "results")
stopifnot(dir.exists(res))

# Rounding: the summary tables written by code/rounding_compare.R
rounding <- readRDS(file.path(res, "rounding_compare.rds"))
saveRDS(
  rounding[c(
    "funs_key", "fmt_agreement", "fuzz_half_profile",
    "sas_session", "r_session"
  )],
  "data/rounding.rds"
)

# Score test: SAS and R p-values already joined
score <- readRDS(file.path(res, "bin_prop_test_score_compare.rds"))
saveRDS(score, "data/binomial-score.rds")

# Exact test: SAS p-values only; the R side is computed when the page renders
exact <-
  read_sas(file.path(res, "bin_prop_test_exact_sas.sas7bdat")) |>
  select(num_events, num_total, p, alternative, sas = p_value)
saveRDS(exact, "data/binomial-exact-sas.rds")

# Rounding: real SAS output for the values used in the examples
show_x <- c("0.5", "1.5", "2.5", "-2.5", "1.005", "2.675", "99.995")
cases <-
  read_sas(file.path(res, "rounding_cases_sas.sas7bdat")) |>
  filter(expr %in% show_x) |>
  distinct(expr, .keep_all = TRUE) |>
  select(case_id, expr, x)
units <-
  read_sas(file.path(res, "rounding_args_sas.sas7bdat")) |>
  filter(role == "unit", expr %in% c("1", "0.01", "0.25")) |>
  select(arg_id, unit = expr)
funs <-
  read_sas(file.path(res, "rounding_funs_sas.sas7bdat")) |>
  filter(fun == "ROUND", case_id %in% cases$case_id, arg_id %in% units$arg_id) |>
  inner_join(units, by = "arg_id") |>
  select(case_id, unit, result)
fmts <-
  read_sas(file.path(res, "rounding_formats_sas.sas7bdat")) |>
  filter(case_id %in% cases$case_id, fmt == "8.2") |>
  select(case_id, decimalconv, out)
saveRDS(
  list(cases = cases, round = funs, format_8_2 = fmts),
  "data/rounding-showcase.rds"
)
