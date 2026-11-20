library(haven)
library(dplyr)
library(tidyr)
library(purrr)
library(tibble)
library(sessioninfo)

source("comparisons-data/code/rounding_helpers.R")

# ------------------------------------------------------------------------------
# Compare the SAS rounding results (code/rounding_sas.sas) with R
# (code/rounding_r.R). Results go to results/rounding_compare.rds; the
# printed tables are summarised in code/rounding_sas.md.
# ------------------------------------------------------------------------------

options(width = 140, pillar.print_max = 60, pillar.print_min = 60)

cases <- read_sas("comparisons-data/results/rounding_cases_sas.sas7bdat")
args <- read_sas("comparisons-data/results/rounding_args_sas.sas7bdat")
sas_funs <- read_sas("comparisons-data/results/rounding_funs_sas.sas7bdat")
sas_formats <- read_sas(
  "comparisons-data/results/rounding_formats_sas.sas7bdat"
)
sas_parse <- read_sas("comparisons-data/results/rounding_parse_sas.sas7bdat")
sas_session <- read_sas(
  "comparisons-data/results/rounding_session_sas.sas7bdat"
)
rounding_r <- readRDS("comparisons-data/results/rounding_r.rds")

sas_session
rounding_r$session

# ------------------------------------------------------------------------------
# Helpers

same_value <- function(a, b) {
  both_na <- is.na(a) & is.na(b)
  both_ok <- !is.na(a) & !is.na(b)
  equal <- both_ok & a == b
  both_na | equal
}

# How two results differ: "agree", "ulp" (a last-bits difference, up to 4
# units in the last place), "rounding" (a different rounding decision),
# "missing_sas" or "missing_r"
diff_kind <- function(sas, r) {
  scale <- pmax(abs(sas), abs(r))
  ulp <- 2^(floor(log2(scale)) - 52)
  close <- abs(sas - r) <= 4 * ulp
  kind <- rep("rounding", length(sas))
  kind[!is.na(close) & close] <- "ulp"
  kind[is.na(sas) & !is.na(r)] <- "missing_sas"
  kind[!is.na(sas) & is.na(r)] <- "missing_r"
  kind[same_value(sas, r)] <- "agree"
  factor(
    kind,
    levels = c("agree", "ulp", "rounding", "missing_sas", "missing_r")
  )
}

# ------------------------------------------------------------------------------
# Functions: every SAS function against every R method on the same
# (case, argument)

funs_cmp <-
  sas_funs |>
  inner_join(
    rounding_r$funs,
    by = c("case_id", "arg_id"),
    relationship = "many-to-many"
  ) |>
  inner_join(cases |> select(case_id, case_set, x), by = "case_id") |>
  mutate(kind = diff_kind(result, r_result))

funs_agreement <-
  funs_cmp |>
  count(fun, r_method, kind) |>
  pivot_wider(
    names_from = kind,
    values_from = n,
    values_fill = 0,
    names_expand = TRUE
  ) |>
  mutate(
    n = agree + ulp + rounding + missing_sas + missing_r,
    pct_agree = round(100 * agree / n, 2)
  ) |>
  relocate(n, pct_agree, .after = r_method) |>
  arrange(fun, desc(pct_agree))

# The pairings that matter
key_pairs <- tribble(
  ~fun          , ~r_method         ,
  "ROUND"       , "exact_dec_away"  ,
  "ROUND"       , "exact_bin_away"  ,
  "ROUND"       , "round_digits"    ,
  "ROUND"       , "janitor_half_up" ,
  "ROUND"       , "half_up_div"     ,
  "ROUND"       , "segue_sas_round" ,
  "ROUNDE"      , "exact_dec_even"  ,
  "ROUNDE"      , "exact_bin_even"  ,
  "ROUNDE"      , "round_digits"    ,
  "ROUNDE"      , "round_div"       ,
  "ROUNDZ"      , "exact_bin_away"  ,
  "ROUNDZ"      , "exact_dec_away"  ,
  "ROUNDZ"      , "half_up_div"     ,
  "ROUND_1ARG"  , "exact_dec_away"  ,
  "ROUND_1ARG"  , "half_up"         ,
  "ROUND_1ARG"  , "janitor_half_up" ,
  "ROUND_1ARG"  , "round"           ,
  "ROUND_1ARG"  , "segue_sas_round" ,
  "ROUNDE_1ARG" , "round"           ,
  "ROUNDZ_1ARG" , "half_up"         ,
  "INT"         , "trunc"           ,
  "INTZ"        , "trunc"           ,
  "FLOOR"       , "floor"           ,
  "FLOORZ"      , "floor"           ,
  "CEIL"        , "ceiling"         ,
  "CEILZ"       , "ceiling"         ,
  "TRUNC"       , "trunc_bytes"
)

funs_key <-
  funs_agreement |>
  inner_join(key_pairs, by = c("fun", "r_method")) |>
  arrange(match(paste(fun, r_method), paste(key_pairs$fun, key_pairs$r_method)))

funs_key_by_set <-
  funs_cmp |>
  inner_join(key_pairs, by = c("fun", "r_method")) |>
  count(fun, r_method, case_set, kind) |>
  pivot_wider(
    names_from = kind,
    values_from = n,
    values_fill = 0,
    names_expand = TRUE
  ) |>
  arrange(fun, r_method, case_set)

# A few disagreements per key pairing, for the write-up
funs_examples <-
  funs_cmp |>
  inner_join(key_pairs, by = c("fun", "r_method")) |>
  filter(kind != "agree", case_set %in% c("special", "grid_3dp", "grid_1dp")) |>
  inner_join(cases |> select(case_id, expr), by = "case_id") |>
  inner_join(args |> select(arg_id, arg_expr = expr), by = "arg_id") |>
  group_by(fun, r_method) |>
  slice_head(n = 8) |>
  ungroup() |>
  transmute(
    fun,
    r_method,
    case_set,
    expr,
    arg_expr,
    x = sprintf("%.17g", x),
    sas = sprintf("%.17g", result),
    r = sprintf("%.17g", r_result),
    kind
  )

# ------------------------------------------------------------------------------
# Invalid arguments: where SAS sets _ERROR_

sas_errors <-
  sas_funs |>
  filter(err == 1) |>
  left_join(args |> select(arg_id, arg_expr = expr), by = "arg_id") |>
  inner_join(cases |> select(case_id, case_label), by = "case_id") |>
  count(fun, arg_expr, name = "n_err") |>
  arrange(fun, arg_expr)

sas_errors_onearg <-
  sas_funs |>
  filter(err == 1, arg_id == 0) |>
  inner_join(cases |> select(case_id, case_label, x_hex), by = "case_id") |>
  select(fun, case_label, x_hex)

# ------------------------------------------------------------------------------
# Fuzz around halfway points. Each probe is compared with the exact rounding
# of its binary value; a "fuzzed" probe is one where the method still gives
# the halfway answer although the value is not halfway.

probe_bases <-
  cases |>
  filter(probe_kind == "base") |>
  inner_join(
    args |> select(probe_unit_id = arg_id, unit_expr = expr),
    by = "probe_unit_id"
  ) |>
  select(base_case_id = case_id, case_set, base_expr = expr, h = x, unit_expr)

probes <-
  cases |>
  filter(probe_kind %in% c("ulp", "abs", "rel")) |>
  select(case_id, base_case_id, probe_kind, probe_offset, probe_unit_id, x) |>
  inner_join(probe_bases, by = "base_case_id")

q_x <- as.bigq(probes$x)
q_h <- dec_to_bigq(probes$base_expr)
q_u <- unit_to_bigq(probes$unit_expr)

probes <-
  probes |>
  mutate(
    # exact distance from the halfway (or integer) point, in rounding units
    dist_units = as.double(abs(q_x - q_h) / q_u),
    toward_zero = sign(x - h) == -sign(h),
    side = case_when(
      x == h ~ "unchanged",
      toward_zero ~ "toward zero",
      .default = "away from zero"
    )
  )

half_methods <- tribble(
  ~method           , ~source , ~reference       ,
  "ROUND"           , "sas"   , "exact_bin_away" ,
  "ROUNDZ"          , "sas"   , "exact_bin_away" ,
  "ROUNDE"          , "sas"   , "exact_bin_even" ,
  "round_digits"    , "r"     , "exact_bin_even" ,
  "round_div"       , "r"     , "exact_bin_even" ,
  "half_up_div"     , "r"     , "exact_bin_away" ,
  "janitor_half_up" , "r"     , "exact_bin_away" ,
  "segue_sas_round" , "r"     , "exact_bin_away"
)

probe_half <- probes |> filter(case_set == "probe_half")

half_results <-
  bind_rows(
    sas_funs |>
      filter(fun %in% c("ROUND", "ROUNDE", "ROUNDZ")) |>
      transmute(case_id, arg_id, method = fun, value = result),
    rounding_r$funs |>
      filter(r_method %in% half_methods$method) |>
      transmute(case_id, arg_id, method = r_method, value = r_result)
  ) |>
  inner_join(
    probe_half |> select(case_id, probe_unit_id),
    by = c("case_id", "arg_id" = "probe_unit_id")
  )

half_refs <-
  rounding_r$funs |>
  filter(r_method %in% c("exact_bin_away", "exact_bin_even")) |>
  select(case_id, arg_id, reference = r_method, ref_value = r_result)

fuzz_half <-
  half_results |>
  inner_join(half_methods, by = "method") |>
  inner_join(half_refs, by = c("case_id", "arg_id", "reference")) |>
  inner_join(probe_half, by = "case_id") |>
  mutate(fuzzed = !same_value(value, ref_value))

# For each method: how far from the halfway point it still gives the halfway
# answer, and how close a value can be and still be rounded exactly
fuzz_half_summary <-
  fuzz_half |>
  filter(side != "unchanged") |>
  group_by(method, source) |>
  summarise(
    n = n(),
    n_fuzzed = sum(fuzzed),
    max_dist_fuzzed = suppressWarnings(max(dist_units[fuzzed])),
    min_dist_exact = suppressWarnings(min(dist_units[!fuzzed])),
    .groups = "drop"
  ) |>
  arrange(source, method)

# Fraction of bases fuzzed by probe kind and offset (the shape of the cliff)
fuzz_half_profile <-
  fuzz_half |>
  filter(side != "unchanged") |>
  mutate(offset = abs(probe_offset)) |>
  group_by(method, probe_kind, offset) |>
  summarise(n = n(), n_fuzzed = sum(fuzzed), .groups = "drop") |>
  pivot_wider(
    id_cols = c(probe_kind, offset),
    names_from = method,
    values_from = n_fuzzed
  ) |>
  arrange(probe_kind, offset)

# Integers: INT, FLOOR, CEIL (fuzzed) and the Z versions (not fuzzed)
int_methods <- tribble(
  ~fun     , ~reference ,
  "INT"    , "trunc"    ,
  "INTZ"   , "trunc"    ,
  "FLOOR"  , "floor"    ,
  "FLOORZ" , "floor"    ,
  "CEIL"   , "ceiling"  ,
  "CEILZ"  , "ceiling"  ,
  "FUZZ"   , "identity"
)

probe_int <- probes |> filter(case_set == "probe_int")

fuzz_int <-
  sas_funs |>
  filter(arg_id == 0) |>
  inner_join(int_methods, by = "fun") |>
  inner_join(probe_int, by = "case_id") |>
  mutate(
    ref_value = case_when(
      reference == "trunc" ~ trunc(x),
      reference == "floor" ~ floor(x),
      reference == "ceiling" ~ ceiling(x),
      .default = x
    ),
    fuzzed = !same_value(result, ref_value)
  )

fuzz_int_summary <-
  fuzz_int |>
  filter(side != "unchanged") |>
  group_by(fun) |>
  summarise(
    n = n(),
    n_fuzzed = sum(fuzzed),
    max_dist_fuzzed = suppressWarnings(max(dist_units[fuzzed])),
    max_rel_fuzzed = suppressWarnings(max((abs(x - h) / abs(h))[fuzzed])),
    min_dist_exact = suppressWarnings(min(dist_units[!fuzzed & x != round(x)])),
    .groups = "drop"
  )

# Is the fuzz absolute or relative? Fuzzed distance by size of the integer
fuzz_int_by_base <-
  fuzz_int |>
  filter(side != "unchanged", fun %in% c("FLOOR", "CEIL", "INT", "FUZZ")) |>
  group_by(fun, h) |>
  summarise(
    max_dist_fuzzed = suppressWarnings(max(dist_units[fuzzed])),
    min_dist_exact = suppressWarnings(min(dist_units[!fuzzed & x != round(x)])),
    .groups = "drop"
  ) |>
  pivot_wider(
    id_cols = h,
    names_from = fun,
    values_from = c(max_dist_fuzzed, min_dist_exact)
  ) |>
  arrange(h)

# ------------------------------------------------------------------------------
# Formats: SAS 32.d against R

fmt_cmp <-
  sas_formats |>
  filter(grepl("^32\\.[0-9]+$", fmt), skipped == 0) |>
  mutate(sas_out = trimws(out)) |>
  inner_join(
    rounding_r$formats,
    by = c("case_id", "fmt"),
    relationship = "many-to-many"
  ) |>
  inner_join(cases |> select(case_id, case_set), by = "case_id") |>
  mutate(agree = sas_out == r_out)

fmt_agreement <-
  fmt_cmp |>
  group_by(decimalconv, r_method) |>
  summarise(
    n = n(),
    n_differ = sum(!agree),
    pct_agree = round(100 * mean(agree), 2),
    .groups = "drop"
  ) |>
  arrange(decimalconv, desc(pct_agree))

fmt_agreement_by_set <-
  fmt_cmp |>
  filter(
    r_method %in%
      c(
        "sprintf",
        "exact_bin_even",
        "exact_bin_away",
        "exact_dec_away",
        "segue_sas_format"
      )
  ) |>
  group_by(decimalconv, r_method, case_set) |>
  summarise(n = n(), n_differ = sum(!agree), .groups = "drop") |>
  pivot_wider(
    id_cols = c(r_method, case_set),
    names_from = decimalconv,
    values_from = n_differ
  ) |>
  arrange(r_method, case_set)

fmt_examples <-
  fmt_cmp |>
  filter(
    r_method %in%
      c("sprintf", "exact_bin_even", "exact_dec_away", "segue_sas_format"),
    case_set %in% c("special", "grid_3dp"),
    !agree
  ) |>
  inner_join(cases |> select(case_id, expr), by = "case_id") |>
  group_by(decimalconv, r_method) |>
  slice_head(n = 8) |>
  ungroup() |>
  select(decimalconv, r_method, expr, fmt, sas_out, r_out)

# Why segue::sas_format() differs from SAS 32.d
#   negative_zero : SAS prints "-0", "-0.00", ... for negatives that round to 0
#   digit_limit   : SAS shows more than 15 significant digits as zeros (or,
#                   under STDIEEE, stops at 17); the R text has > 15 digits
#   other         : anything else
sig_digits <- function(txt) {
  digits <- gsub("[^0-9]", "", txt)
  nchar(sub("0+$", "", sub("^0+", "", digits)))
}

fmt_segue_causes <-
  fmt_cmp |>
  filter(r_method == "segue_sas_format", !agree) |>
  mutate(
    sas_value = suppressWarnings(as.numeric(sas_out)),
    cause = case_when(
      grepl("^-", sas_out) & sas_value == 0 ~ "negative_zero",
      pmax(sig_digits(sas_out), sig_digits(r_out)) > 15 ~ "digit_limit",
      .default = "other"
    )
  )

fmt_segue_cause_counts <-
  fmt_segue_causes |>
  count(decimalconv, cause) |>
  pivot_wider(names_from = decimalconv, values_from = n, values_fill = 0)

fmt_segue_other <-
  fmt_segue_causes |>
  filter(cause == "other") |>
  inner_join(cases |> select(case_id, expr, x), by = "case_id") |>
  mutate(x = sprintf("%.17g", x)) |>
  select(decimalconv, case_set, expr, x, fmt, sas_out, r_out) |>
  arrange(decimalconv, case_set)

# COMPATIBLE against STDIEEE, every format
fmt_settings <-
  sas_formats |>
  filter(skipped == 0) |>
  select(case_id, fmt, decimalconv, out) |>
  pivot_wider(names_from = decimalconv, values_from = out) |>
  filter(!is.na(COMPATIBLE), !is.na(STDIEEE))

fmt_settings_diff <-
  fmt_settings |>
  mutate(differ = COMPATIBLE != STDIEEE) |>
  group_by(fmt) |>
  summarise(n = n(), n_differ = sum(differ), .groups = "drop") |>
  filter(n_differ > 0) |>
  arrange(desc(n_differ))

fmt_settings_examples <-
  fmt_settings |>
  filter(COMPATIBLE != STDIEEE) |>
  inner_join(cases |> select(case_id, case_set, expr, x), by = "case_id") |>
  filter(case_set == "special") |>
  mutate(x = sprintf("%.17g", x)) |>
  select(expr, x, fmt, COMPATIBLE, STDIEEE)

# A showcase: a few values in every format under both settings
showcase_exprs <- c(
  "2.675",
  "1.005",
  "0.49999999999999994",
  "99.995",
  "1e23",
  "9007199254740993",
  "1.7976931348623157e308",
  "1e-300"
)

fmt_showcase <-
  sas_formats |>
  inner_join(cases |> select(case_id, case_set, expr), by = "case_id") |>
  filter(case_set == "special", expr %in% showcase_exprs) |>
  mutate(out = trimws(out)) |>
  select(expr, fmt, decimalconv, out) |>
  pivot_wider(names_from = decimalconv, values_from = out)

# ------------------------------------------------------------------------------
# Parsing decimal text: SAS literal and INPUT() against R and the correctly
# rounded value

parse_exact <-
  rounding_r$parse |>
  filter(r_method == "exact") |>
  select(role, id, expr, exact = value)

parse_all <-
  bind_rows(
    sas_parse |>
      transmute(
        role,
        id,
        method = paste("sas", tolower(decimalconv), method, sep = "_"),
        value
      ),
    rounding_r$parse |>
      transmute(role, id, method = r_method, value)
  ) |>
  filter(method != "exact")

parse_cmp <-
  parse_all |>
  inner_join(parse_exact, by = c("role", "id")) |>
  mutate(kind = diff_kind(value, exact))

parse_summary <-
  parse_cmp |>
  count(method, kind) |>
  pivot_wider(
    names_from = kind,
    values_from = n,
    values_fill = 0,
    names_expand = TRUE
  ) |>
  arrange(method)

parse_wrong <-
  parse_cmp |>
  filter(kind != "agree") |>
  mutate(
    value = sprintf("%.17g", value),
    exact = sprintf("%.17g", exact)
  ) |>
  select(method, role, expr, value, exact, kind) |>
  distinct() |>
  arrange(method, expr)

parse_wrong_counts <-
  parse_wrong |>
  count(method, kind)

# Expressions that are not plain decimals: does R give the same double as SAS?
parse_expr <-
  rounding_r$parse |>
  filter(r_method == "r_parse", !plain) |>
  select(role, id, expr, r = value) |>
  inner_join(
    sas_parse |>
      filter(method == "literal", decimalconv == "COMPATIBLE") |>
      select(role, id, sas = value, sas_hex = value_hex),
    by = c("role", "id")
  ) |>
  mutate(
    same = same_value(sas, r),
    r_hex = dbl_to_hex(r)
  ) |>
  distinct(expr, same, sas_hex, r_hex)

# ------------------------------------------------------------------------------

rounding_compare <- list(
  funs_agreement = funs_agreement,
  funs_key = funs_key,
  funs_key_by_set = funs_key_by_set,
  funs_examples = funs_examples,
  sas_errors = sas_errors,
  sas_errors_onearg = sas_errors_onearg,
  fuzz_half_summary = fuzz_half_summary,
  fuzz_half_profile = fuzz_half_profile,
  fuzz_int_summary = fuzz_int_summary,
  fuzz_int_by_base = fuzz_int_by_base,
  fmt_agreement = fmt_agreement,
  fmt_agreement_by_set = fmt_agreement_by_set,
  fmt_examples = fmt_examples,
  fmt_segue_cause_counts = fmt_segue_cause_counts,
  fmt_segue_other = fmt_segue_other,
  fmt_settings_diff = fmt_settings_diff,
  fmt_settings_examples = fmt_settings_examples,
  fmt_showcase = fmt_showcase,
  parse_summary = parse_summary,
  parse_wrong = parse_wrong,
  parse_wrong_counts = parse_wrong_counts,
  parse_expr = parse_expr,
  sas_session = sas_session,
  r_session = rounding_r$session
)

saveRDS(
  rounding_compare,
  file = "comparisons-data/results/rounding_compare.rds"
)

# ------------------------------------------------------------------------------

for (nm in names(rounding_compare)) {
  cat("\n\n=====", nm, "=====\n")
  print(as.data.frame(rounding_compare[[nm]]), right = FALSE)
}

# ------------------------------------------------------------------------------

session_info()

# ------------------------------------------------------------------------------

if (!interactive()) {
  q("no")
}
