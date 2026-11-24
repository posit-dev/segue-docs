library(tidyverse)
library(haven)
library(sessioninfo)

# ------------------------------------------------------------------------------

r_exact_sas_res <-
  readRDS("comparisons-data/results/bpt_exact_sas_r.rds") |>
  select(num_events, num_total, p, alternative, language, p.value)
sas_exact_sas_res <- read_sas("comparisons-data/results/bpt_exact_sas.sas7bdat") |>
  select(num_events, num_total, p, alternative, language, p.value, statistic)

bpt_exact_sas_compare <-
  bind_rows(r_exact_sas_res, sas_exact_sas_res) |>
  pivot_wider(
    id_cols = c(num_events, num_total, p, alternative),
    names_from = language,
    values_from = p.value
  ) |>
  # Proc Freq sometimes does not compute values. Those rows are kept (with
  # missing p-values) so that the missing results can be summarized.
  mutate(tol_abs = r - sas, method = "exact_sas")

# ------------------------------------------------------------------------------

saveRDS(
  bpt_exact_sas_compare,
  file = "comparisons-data/results/bpt_exact_sas_compare.rds"
)

# ------------------------------------------------------------------------------

session_info()

# ------------------------------------------------------------------------------

if (!interactive()) {
  q("no")
}
