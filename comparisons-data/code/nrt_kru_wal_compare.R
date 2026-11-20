library(tidyverse)
library(haven)
library(sessioninfo)

# ------------------------------------------------------------------------------

r_res <-
  readRDS("comparisons-data/results/nrt_kru_wal_r.rds") |>
  mutate(language = "r")
sas_res <-
  read_sas("comparisons-data/results/nrt_kru_wal_sas.sas7bdat") |>
  mutate(language = "sas") |>
  select(-parameter)

# ------------------------------------------------------------------------------

nrt_kru_wal_compare <-
  bind_rows(r_res, sas_res) |>
  select(-starts_with("mean")) |>
  filter(alternative == "two_sided") |>
  pivot_wider(
    id_cols = c(method, digits, alternative, seed),
    names_from = language,
    values_from = c(statistic, p.value)
  ) |>
  mutate(
    tol_abs = p.value_r - p.value_sas,
    tol_abs_log = log10(p.value_r) - log10(p.value_sas)
  )


signif(range(nrt_kru_wal_compare$tol_abs), 2)

# ------------------------------------------------------------------------------

saveRDS(
  nrt_kru_wal_compare,
  file = "comparisons-data/results/nrt_kru_wal_compare.rds"
)

# ------------------------------------------------------------------------------

session_info()

# ------------------------------------------------------------------------------

if (!interactive()) {
  q("no")
}
