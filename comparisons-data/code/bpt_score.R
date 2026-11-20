library(segue)
library(purrr)
library(tidyr)
library(dplyr)
library(tibble)
library(broom)
library(sessioninfo)
library(lubridate)

# ------------------------------------------------------------------------------

time_stamp <- now()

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

compute_score_stats <- function(events, total, ...) {
  y <- factor(
    rep(letters[1:2], c(events, total - events)),
    levels = letters[1:2]
  )
  res <- bin_prop_test(y, method = "score", ...)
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

bpt_score_r <- NULL
for (i in seq_len(nrow(conditions))) {
  res <- map2_dfr(
    cases$events,
    cases$totals,
    ~ compute_score_stats(
      .x,
      .y,
      null_value = conditions$null_value[i],
      alternative = conditions$alternative[i]
    )
  )
  bpt_score_r <- bind_rows(bpt_score_r, res)
}

bpt_score_r <-
  bpt_score_r |>
  mutate(
    language = "r",
    time_stamp = time_stamp
  )

# ------------------------------------------------------------------------------

# The rds file keeps the doubles bit-for-bit. A CSV is not used because
# parsing decimal text back into R is not always correctly rounded.
saveRDS(bpt_score_r, file = "comparisons-data/results/bpt_score_r.rds")

# ------------------------------------------------------------------------------

session_info()

# ------------------------------------------------------------------------------

if (!interactive()) {
  q("no")
}
