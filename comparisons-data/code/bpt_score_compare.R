library(tidyverse)
library(haven)
library(sessioninfo)

# ------------------------------------------------------------------------------

r_score_res <-
  readRDS("comparisons-data/results/bpt_score_r.rds") |>
  select(num_events, num_total, p, alternative, language, p.value)
sas_score_res <- read_sas("comparisons-data/results/bpt_score_sas.sas7bdat") |>
  select(num_events, num_total, p, alternative, language, p.value, statistic)
sas_z <- sas_score_res |>
  select(num_events, num_total, p, alternative, z = statistic)

bpt_score_compare <-
  bind_rows(r_score_res, sas_score_res) |>
  pivot_wider(
    id_cols = c(num_events, num_total, p, alternative),
    names_from = language,
    values_from = p.value
  ) |>
  # R's statistic is the chi-square value; SAS's is the signed z, which shows
  # the direction of the deviation from the null.
  left_join(
    sas_z,
    by = c("num_events", "num_total", "p", "alternative")
  ) |>
  # Proc Freq sometimes does not compute values. Those rows are kept (with
  # missing p-values) so that the missing results can be summarized.
  mutate(tol_abs = r - sas, method = "score")

# ------------------------------------------------------------------------------

saveRDS(
  bpt_score_compare,
  file = "comparisons-data/results/bpt_score_compare.rds"
)

# ------------------------------------------------------------------------------

session_info()

# ------------------------------------------------------------------------------

if (!interactive()) {
  q("no")
}
