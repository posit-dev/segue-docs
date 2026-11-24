library(segue)
library(purrr)
library(tidyr)
library(dplyr)
library(tibble)
library(broom)
library(sessioninfo)
library(lubridate)

# ------------------------------------------------------------------------------

cases <-
  crossing(
    events = 1:50,
    totals = 2:50,
  ) |>
  filter(events <= totals)

conditions <- crossing(
  null_value = c(0.01, 0.25, 0.50),
  alternative = c("two_sided", "lesser", "greater")
)

# ------------------------------------------------------------------------------

compute_exact_sas_stats <- function(events, total, ...) {
  y <- factor(
    rep(letters[1:2], c(events, total - events)),
    levels = letters[1:2]
  )
  res <- bin_prop_test(y, method = "exact_sas", ...)
  null <- unname(res$results$null.value)
  tidy(res) |>
    select(estimate, statistic, p.value, alternative) |>
    mutate(
      num_events = events,
      num_total = total,
      p = null
    )
}

# ------------------------------------------------------------------------------

bpt_exact_sas_r <- NULL
for (i in seq_len(nrow(conditions))) {
  res <- map2_dfr(
    cases$events,
    cases$totals,
    ~ compute_exact_sas_stats(
      .x,
      .y,
      null_value = conditions$null_value[i],
      alternative = conditions$alternative[i]
    )
  )
  bpt_exact_sas_r <- bind_rows(bpt_exact_sas_r, res)
}

bpt_exact_sas_r <-
  bpt_exact_sas_r |>
  mutate(language = "r")

# ------------------------------------------------------------------------------

saveRDS(bpt_exact_sas_r, file = "comparisons-data/results/bpt_exact_sas_r.rds")

# ------------------------------------------------------------------------------

bpt_exact_sas_si <- session_info()
bpt_exact_sas_si
saveRDS(
  bpt_exact_sas_si,
  file = "comparisons-data/results/bpt_exact_sas_si.rds"
)

# ------------------------------------------------------------------------------

if (!interactive()) {
  q("no")
}
