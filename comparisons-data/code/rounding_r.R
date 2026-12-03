library(haven)
library(dplyr)
library(tidyr)
library(purrr)
library(tibble)
library(sessioninfo)
library(lubridate)

source("comparisons-data/code/rounding_helpers.R")

# segue::sas_round() and sas_format() are on the `sas-round` branch of segue
# and not installed, so they are loaded from the local checkout (read only).
segue_path <- path.expand("~/github/segue")
pkgload::load_all(segue_path, export_all = FALSE, quiet = TRUE)
segue_commit <- system2(
  "git",
  c("-C", segue_path, "rev-parse", "--short", "HEAD"),
  stdout = TRUE
)
segue_branch <- system2(
  "git",
  c("-C", segue_path, "branch", "--show-current"),
  stdout = TRUE
)
segue_changes <- system2(
  "git",
  c("-C", segue_path, "status", "--porcelain"),
  stdout = TRUE
)
segue_uncommitted <- length(segue_changes) > 0

# ------------------------------------------------------------------------------
# R counterparts of the SAS rounding tests in code/rounding_sas.sas.
#
# The inputs are the SAS doubles themselves (read bit-for-bit from the SAS
# data sets), so any difference in the comparison comes from the rounding, not
# from how the test values were typed. How the values are parsed from text is
# compared separately (`parse` below).
#
# Besides R functions, "exact_*" methods give reference answers computed with
# rational arithmetic (gmp):
#   exact_dec_*  round the decimal number as typed (e.g. 2.675), when the test
#                value was typed as a plain decimal
#   exact_bin_*  round the exact binary value of the double
#                (2.67499999999999982236431605997495353221893310546875)
#   *_away       ties away from zero (SAS ROUND, ROUNDZ)
#   *_even       ties to even (SAS ROUNDE, IEC 60559)
# ------------------------------------------------------------------------------

time_stamp <- now()

cases <- read_sas("comparisons-data/results/rounding_cases_sas.sas7bdat")
args <- read_sas("comparisons-data/results/rounding_args_sas.sas7bdat")
sas_funs <- read_sas("comparisons-data/results/rounding_funs_sas.sas7bdat")
sas_formats <- read_sas(
  "comparisons-data/results/rounding_formats_sas.sas7bdat"
)

# The doubles must be exactly what SAS had
stopifnot(
  all(dbl_to_hex(cases$x[!is.na(cases$x)]) == cases$x_hex[!is.na(cases$x)])
)

cases <-
  cases |>
  mutate(plain = is_plain_decimal(expr))

# ------------------------------------------------------------------------------
# Rounding to a unit

unit_pairs <-
  sas_funs |>
  filter(fun %in% c("ROUND", "ROUNDE", "ROUNDZ")) |>
  distinct(case_id, arg_id) |>
  inner_join(cases |> select(case_id, x, expr, plain), by = "case_id") |>
  inner_join(
    args |> select(arg_id, unit = arg, unit_expr = expr),
    by = "arg_id"
  ) |>
  filter(!is.na(unit), unit > 0)

# Powers of ten get R's round(x, digits) and janitor::round_half_up()
unit_digits <-
  args |>
  filter(role == "unit", !is.na(arg), arg > 0) |>
  filter(unit_intent_ok(expr)) |>
  mutate(
    q = as.list(unit_to_bigq(expr)),
    digits = round(-log10(arg))
  ) |>
  mutate(
    is_pow10 = map2_lgl(q, digits, function(q, d) {
      q == as.bigq(10)^as.bigz(-d) | q == as.bigq(1, as.bigz(10)^d)
    })
  ) |>
  filter(is_pow10) |>
  select(arg_id, digits)

r_unit <-
  unit_pairs |>
  left_join(unit_digits, by = "arg_id") |>
  mutate(
    round_div = round(x / unit) * unit,
    half_up_div = sign(x) * floor(abs(x) / unit + 0.5) * unit
  )

with_digits <- !is.na(r_unit$digits)
r_unit$round_digits <- NA_real_
r_unit$round_digits[with_digits] <-
  round(r_unit$x[with_digits], r_unit$digits[with_digits])
r_unit$janitor_half_up <- NA_real_
r_unit$janitor_half_up[with_digits] <-
  janitor::round_half_up(r_unit$x[with_digits], r_unit$digits[with_digits])

r_unit_long <-
  r_unit |>
  select(
    case_id,
    arg_id,
    round_digits,
    round_div,
    half_up_div,
    janitor_half_up
  ) |>
  pivot_longer(
    c(-case_id, -arg_id),
    names_to = "r_method",
    values_to = "r_result"
  ) |>
  filter(
    !(r_method %in% c("round_digits", "janitor_half_up") & is.na(r_result))
  )

# ------------------------------------------------------------------------------
# Exact references for rounding to a unit (and to 1, for the one-argument
# forms, arg_id = 0)

exact_round <- function(q_x, q_u, ties) {
  q_to_dbl(as.bigq(q_round(q_x / q_u, ties)) * q_u)
}

ref_pairs <-
  bind_rows(
    unit_pairs |> select(case_id, arg_id, x, expr, plain, unit_expr),
    sas_funs |>
      filter(fun == "ROUND_1ARG") |>
      distinct(case_id, arg_id) |>
      inner_join(cases |> select(case_id, x, expr, plain), by = "case_id") |>
      mutate(unit_expr = "1")
  ) |>
  filter(is.finite(x), unit_intent_ok(unit_expr))

q_unit <- unit_to_bigq(ref_pairs$unit_expr)
q_bin <- as.bigq(ref_pairs$x)

exact_bin <-
  ref_pairs |>
  select(case_id, arg_id) |>
  mutate(
    exact_bin_away = exact_round(q_bin, q_unit, "away"),
    exact_bin_even = exact_round(q_bin, q_unit, "even")
  )

dec_rows <- ref_pairs$plain
q_dec <- dec_to_bigq(ref_pairs$expr[dec_rows])

exact_dec <-
  ref_pairs[dec_rows, ] |>
  select(case_id, arg_id) |>
  mutate(
    exact_dec_away = exact_round(q_dec, q_unit[dec_rows], "away"),
    exact_dec_even = exact_round(q_dec, q_unit[dec_rows], "even")
  )

r_exact_long <-
  bind_rows(
    exact_bin |>
      pivot_longer(
        c(-case_id, -arg_id),
        names_to = "r_method",
        values_to = "r_result"
      ),
    exact_dec |>
      pivot_longer(
        c(-case_id, -arg_id),
        names_to = "r_method",
        values_to = "r_result"
      )
  )

# ------------------------------------------------------------------------------
# One-argument functions (arg_id = 0)

onearg <-
  sas_funs |>
  filter(arg_id == 0) |>
  distinct(case_id) |>
  inner_join(cases |> select(case_id, x), by = "case_id")

r_onearg_long <-
  onearg |>
  mutate(
    arg_id = 0,
    round = round(x),
    half_up = sign(x) * floor(abs(x) + 0.5),
    janitor_half_up = janitor::round_half_up(x, 0),
    trunc = trunc(x),
    floor = floor(x),
    ceiling = ceiling(x)
  ) |>
  select(-x) |>
  pivot_longer(
    c(-case_id, -arg_id),
    names_to = "r_method",
    values_to = "r_result"
  )

# ------------------------------------------------------------------------------
# TRUNC(x, length): keep the first `length` bytes

r_trunc_long <-
  sas_funs |>
  filter(fun == "TRUNC") |>
  distinct(case_id, arg_id) |>
  inner_join(cases |> select(case_id, x), by = "case_id") |>
  inner_join(args |> select(arg_id, len = arg), by = "arg_id") |>
  filter(len >= 3, len <= 8) |>
  mutate(
    r_method = "trunc_bytes",
    r_result = trunc_bytes(x, len)
  ) |>
  select(case_id, arg_id, r_method, r_result)

# ------------------------------------------------------------------------------
# segue::sas_round(), one call per unit (it takes a single unit)

# sas_round() errors for units that SAS rejects; SAS returns missing there
segue_unit <- function(x, unit) {
  tryCatch(
    segue::sas_round(x, unit = unit[1]),
    error = function(e) rep(NA_real_, length(x))
  )
}

r_segue_long <-
  bind_rows(
    unit_pairs |> select(case_id, arg_id, x, unit),
    onearg |> mutate(arg_id = 0, unit = 1)
  ) |>
  group_by(arg_id) |>
  mutate(r_result = segue_unit(x, unit)) |>
  ungroup() |>
  mutate(r_method = "segue_sas_round") |>
  select(case_id, arg_id, r_method, r_result)

rounding_r_funs <-
  bind_rows(
    r_unit_long,
    r_exact_long,
    r_onearg_long,
    r_trunc_long,
    r_segue_long
  ) |>
  mutate(r_result_hex = dbl_to_hex(r_result)) |>
  arrange(case_id, arg_id, r_method)

# ------------------------------------------------------------------------------
# Formats: SAS 32.d against sprintf("%.df") and exact fixed-point text

fixed_fmts <-
  sas_formats |>
  filter(grepl("^32\\.[0-9]+$", fmt)) |>
  distinct(case_id, fmt) |>
  mutate(d = as.integer(sub("^32\\.", "", fmt))) |>
  inner_join(cases |> select(case_id, x, expr, plain), by = "case_id") |>
  filter(is.finite(x))

fmt_q_bin <- as.bigq(fixed_fmts$x)
fmt_scale <- as.bigq(as.bigz(10)^fixed_fmts$d)

fmt_r <-
  fixed_fmts |>
  mutate(
    sprintf = sprintf("%.*f", d, x),
    sprintf_round = sprintf("%.*f", d, round(x, d)),
    # format() pads a vector to a common width, so one value at a time
    format_round = map2_chr(
      x,
      d,
      \(x, d) format(round(x, d), nsmall = d, scientific = FALSE, trim = TRUE)
    ),
    segue_sas_format = trimws(map2_chr(x, d, \(x, d) {
      segue::sas_format(x, digits = d)
    })),
    exact_bin_away = bigz_to_fixed(q_round(fmt_q_bin * fmt_scale, "away"), d),
    exact_bin_even = bigz_to_fixed(q_round(fmt_q_bin * fmt_scale, "even"), d)
  )

fmt_dec_rows <- fmt_r$plain
fmt_q_dec <- dec_to_bigq(fmt_r$expr[fmt_dec_rows]) * fmt_scale[fmt_dec_rows]
fmt_r$exact_dec_away <- NA_character_
fmt_r$exact_dec_away[fmt_dec_rows] <-
  bigz_to_fixed(q_round(fmt_q_dec, "away"), fmt_r$d[fmt_dec_rows])
fmt_r$exact_dec_even <- NA_character_
fmt_r$exact_dec_even[fmt_dec_rows] <-
  bigz_to_fixed(q_round(fmt_q_dec, "even"), fmt_r$d[fmt_dec_rows])

rounding_r_formats <-
  fmt_r |>
  select(
    case_id,
    fmt,
    sprintf,
    sprintf_round,
    format_round,
    segue_sas_format,
    exact_bin_away,
    exact_bin_even,
    exact_dec_away,
    exact_dec_even
  ) |>
  pivot_longer(
    c(-case_id, -fmt),
    names_to = "r_method",
    values_to = "r_out"
  ) |>
  filter(!is.na(r_out)) |>
  arrange(case_id, fmt, r_method)

# ------------------------------------------------------------------------------
# Parsing: the same text, in R
#   r_parse      : the SAS expression translated to R code and evaluated
#                  (2.675 typed at the console)
#   r_as_numeric : as.numeric(text), plain decimals only (like INPUT(, 32.))
#   exact        : the correctly rounded double, plain decimals only

parse_src <-
  bind_rows(
    cases |>
      filter(expr != "") |>
      transmute(role = "case", id = case_id, expr),
    args |> transmute(role = "arg", id = arg_id, expr)
  ) |>
  mutate(plain = is_plain_decimal(expr))

parse_r <-
  parse_src |>
  mutate(r_parse = eval_r_code(sas_expr_to_r(expr)))

parse_r$r_as_numeric <- NA_real_
parse_r$r_as_numeric[parse_r$plain] <- as.numeric(parse_r$expr[parse_r$plain])
parse_r$exact <- NA_real_
parse_r$exact[parse_r$plain] <- q_to_dbl(dec_to_bigq(parse_r$expr[
  parse_r$plain
]))

rounding_r_parse <-
  parse_r |>
  select(role, id, expr, plain, r_parse, r_as_numeric, exact) |>
  pivot_longer(
    c(r_parse, r_as_numeric, exact),
    names_to = "r_method",
    values_to = "value"
  ) |>
  filter(!(r_method != "r_parse" & !plain)) |>
  mutate(value_hex = dbl_to_hex(value))

# ------------------------------------------------------------------------------

rounding_r_session <- tibble(
  r_version = R.version.string,
  platform = R.version$platform,
  sizeof_longdouble = .Machine$sizeof.longdouble,
  long_double = capabilities("long.double"),
  janitor_version = as.character(packageVersion("janitor")),
  gmp_version = as.character(packageVersion("gmp")),
  haven_version = as.character(packageVersion("haven")),
  segue_version = as.character(packageVersion("segue")),
  segue_branch = segue_branch,
  segue_commit = segue_commit,
  segue_uncommitted = segue_uncommitted,
  time_stamp = time_stamp
)

rounding_r <- list(
  funs = rounding_r_funs,
  formats = rounding_r_formats,
  parse = rounding_r_parse,
  session = rounding_r_session
)

# ------------------------------------------------------------------------------

# The rds file keeps the doubles bit-for-bit. A CSV is not used because
# parsing decimal text back into R is not always correctly rounded (see
# rounding_r$parse).
saveRDS(rounding_r, file = "comparisons-data/results/rounding_r.rds")

map_int(rounding_r, nrow)

# ------------------------------------------------------------------------------

session_info()

# ------------------------------------------------------------------------------

if (!interactive()) {
  q("no")
}
