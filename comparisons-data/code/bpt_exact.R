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

compute_exact_stats <- function(events, total, ...) {
  y <- factor(
    rep(letters[1:2], c(events, total - events)),
    levels = letters[1:2]
  )
  res <- bin_prop_test(y, method = "exact", ...)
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

bpt_exact_r <- NULL
for (i in seq_len(nrow(conditions))) {
  res <- map2_dfr(
    cases$events,
    cases$totals,
    ~ compute_exact_stats(
      .x,
      .y,
      null_value = conditions$null_value[i],
      alternative = conditions$alternative[i]
    )
  )
  bpt_exact_r <- bind_rows(bpt_exact_r, res)
}

bpt_exact_r <-
  bpt_exact_r |>
  mutate(language = "r")

# ------------------------------------------------------------------------------

saveRDS(bpt_exact_r, file = "comparisons-data/results/bpt_exact_r.rds")

# ------------------------------------------------------------------------------

bpt_exact_si <- session_info()
bpt_exact_si
saveRDS(bpt_exact_si, file = "comparisons-data/results/bpt_exact_si.rds")

# ------------------------------------------------------------------------------

if (!interactive()) {
  q("no")
}
