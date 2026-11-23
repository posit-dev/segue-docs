library(tidyverse)
library(survival)
library(segue)
library(sessioninfo)

# ------------------------------------------------------------------------------

source("comparisons-data/code/sim_survial_types.R")
num_sim <- 100
cst_survival_r <- NULL

# ------------------------------------------------------------------------------

for (i in 1:num_sim) {
  set.seed(i)
  sim_surv_right <- sim_survial_types(i, n = 200, type = "right", decimals = 6)

  res_right <-
    censored_survival_table(
      time,
      event,
      data = sim_surv_right,
      type = "right"
    ) |>
    tidy() |>
    mutate(
      seed = i,
      type = "right",
      language = "r",
      decimals = 6,
      method = "survival"
    )

  set.seed(i)
  sim_surv_left <- sim_survial_types(i, n = 200, type = "left", decimals = 6)

  res_left <-
    censored_survival_table(
      time,
      event,
      data = sim_surv_left,
      type = "left"
    ) |>
    tidy() |>
    mutate(
      seed = i,
      type = "left",
      language = "r",
      decimals = 6,
      method = "survival"
    )

  set.seed(i)
  sim_surv_interval <- sim_survial_types(
    i,
    n = 200,
    type = "interval",
    decimals = 6
  )

  res_interval <-
    censored_survival_table(
      c(time, time2),
      event,
      data = sim_surv_interval,
      type = "interval"
    ) |>
    tidy() |>
    mutate(
      seed = i,
      type = "interval",
      language = "r",
      decimals = 6,
      method = "survival"
    )

  cst_survival_r <-
    cst_survival_r |>
    bind_rows(res_right, res_left, res_interval)

  # Now more ties
  set.seed(i)
  sim_surv_right <- sim_survial_types(
    i,
    n = 200,
    type = "right",
    decimals = 1
  )

  res_right <-
    censored_survival_table(
      time,
      event,
      data = sim_surv_right,
      type = "right"
    ) |>
    tidy() |>
    mutate(
      seed = i,
      type = "right",
      language = "r",
      decimals = 1,
      method = "survival"
    )

  set.seed(i)
  sim_surv_left <- sim_survial_types(i, n = 200, type = "left", decimals = 1)

  res_left <-
    censored_survival_table(
      time,
      event,
      data = sim_surv_left,
      type = "left"
    ) |>
    tidy() |>
    mutate(
      seed = i,
      type = "left",
      language = "r",
      decimals = 1,
      method = "survival"
    )

  set.seed(i)
  sim_surv_interval <- sim_survial_types(
    i,
    n = 200,
    type = "interval",
    decimals = 1
  )

  res_interval <-
    censored_survival_table(
      c(time, time2),
      event,
      data = sim_surv_interval,
      type = "interval"
    ) |>
    tidy() |>
    mutate(
      seed = i,
      type = "interval",
      language = "r",
      decimals = 1,
      method = "survival"
    )

  cst_survival_r <-
    cst_survival_r |>
    bind_rows(res_right, res_left, res_interval)
}

# ------------------------------------------------------------------------------

saveRDS(
  cst_survival_r,
  file = "comparisons-data/results/cst_survival_r.rds"
)

# ------------------------------------------------------------------------------

cst_survival_r_si <- session_info()
cst_survival_r_si
saveRDS(
  cst_survival_r_si,
  file = "comparisons-data/results/cst_survival_r_si.rds"
)

# ------------------------------------------------------------------------------

if (!interactive()) {
  q("no")
}
