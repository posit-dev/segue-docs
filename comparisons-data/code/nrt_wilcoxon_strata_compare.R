library(tidyverse)
library(haven)
library(sessioninfo)

# ------------------------------------------------------------------------------

r_res <-
  readRDS("comparisons-data/results/nrt_wilcoxon_strata_r.rds") |>
  mutate(language = "r") |>
  select(-statistic)
sas_res <-
  read_sas("comparisons-data/results/nrt_wilcoxon_strata_sas.sas7bdat") |>
  mutate(language = "sas") |>
  select(-statistic, -parameter)

# ------------------------------------------------------------------------------

nrt_wilcoxon_strata_compare <-
  bind_rows(r_res, sas_res) |>
  select(-starts_with("mean")) |>
  filter(alternative == "two_sided") |>
  pivot_wider(
    id_cols = c(method, digits, alternative, seed),
    names_from = language,
    values_from = p.value
  ) |>
  mutate(tol_abs = r - sas,
         tol_abs_log = log10(r) - log10(sas))


signif(range(nrt_wilcoxon_strata_compare$tol_abs), 2)

# ------------------------------------------------------------------------------

saveRDS(
  nrt_wilcoxon_strata_compare,
  file = "comparisons-data/results/nrt_wilcoxon_strata_compare.rds"
)

# ------------------------------------------------------------------------------

session_info()

# ------------------------------------------------------------------------------

if (!interactive()) {
  q("no")
}


