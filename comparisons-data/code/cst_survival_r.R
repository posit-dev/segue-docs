library(tidyverse)
library(survival)
library(segue)
library(sessioninfo)

# ------------------------------------------------------------------------------

source("comparisons-data/code/sim_survial_types.R")
source("comparisons-data/code/tidy_survfit_times.R")
num_sim <- 100
cst_survival_r <- NULL
cst_survival_landmark_r <- NULL

# Time points for the landmark estimates (the same as in cst_survival_sas.sas)
time_points <- c(2.5, 5, 7.5, 10, 12.5, 15)

# ------------------------------------------------------------------------------

for (i in 1:num_sim) {
  set.seed(i)
  sim_surv_right <- sim_survial_types(i, n = 200, type = "right", decimals = 6)

  res_right_obj <-
    censored_survival_table(
      time,
      event,
      data = sim_surv_right,
      type = "right"
    )

  res_right <-
    res_right_obj |>
    tidy() |>
    mutate(
      seed = i,
      type = "right",
      language = "r",
      decimals = 6,
      method = "survival"
    )

  res_right_landmark <-
    res_right_obj$results |>
    tidy_survfit_times(time_points) |>
    mutate(
      seed = i,
      type = "right",
      language = "r",
      decimals = 6,
      method = "survival"
    )

  set.seed(i)
  sim_surv_left <- sim_survial_types(i, n = 200, type = "left", decimals = 6)

  res_left_obj <-
    censored_survival_table(
      time,
      event,
      data = sim_surv_left,
      type = "left"
    )

  res_left <-
    res_left_obj |>
    tidy() |>
    mutate(
      seed = i,
      type = "left",
      language = "r",
      decimals = 6,
      method = "survival"
    )

  res_left_landmark <-
    res_left_obj$results |>
    tidy_survfit_times(time_points) |>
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

  res_interval_obj <-
    censored_survival_table(
      c(time, time2),
      event,
      data = sim_surv_interval,
      type = "interval"
    )

  res_interval <-
    res_interval_obj |>
    tidy() |>
    mutate(
      seed = i,
      type = "interval",
      language = "r",
      decimals = 6,
      method = "survival"
    )

  res_interval_landmark <-
    res_interval_obj$results |>
    tidy_survfit_times(time_points) |>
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
  cst_survival_landmark_r <-
    cst_survival_landmark_r |>
    bind_rows(res_right_landmark, res_left_landmark, res_interval_landmark)

  # Now more ties
  set.seed(i)
  sim_surv_right <- sim_survial_types(
    i,
    n = 200,
    type = "right",
    decimals = 1
  )

  res_right_obj <-
    censored_survival_table(
      time,
      event,
      data = sim_surv_right,
      type = "right"
    )

  res_right <-
    res_right_obj |>
    tidy() |>
    mutate(
      seed = i,
      type = "right",
      language = "r",
      decimals = 1,
      method = "survival"
    )

  res_right_landmark <-
    res_right_obj$results |>
    tidy_survfit_times(time_points) |>
    mutate(
      seed = i,
      type = "right",
      language = "r",
      decimals = 1,
      method = "survival"
    )

  set.seed(i)
  sim_surv_left <- sim_survial_types(i, n = 200, type = "left", decimals = 1)

  res_left_obj <-
    censored_survival_table(
      time,
      event,
      data = sim_surv_left,
      type = "left"
    )

  res_left <-
    res_left_obj |>
    tidy() |>
    mutate(
      seed = i,
      type = "left",
      language = "r",
      decimals = 1,
      method = "survival"
    )

  res_left_landmark <-
    res_left_obj$results |>
    tidy_survfit_times(time_points) |>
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

  res_interval_obj <-
    censored_survival_table(
      c(time, time2),
      event,
      data = sim_surv_interval,
      type = "interval"
    )

  res_interval <-
    res_interval_obj |>
    tidy() |>
    mutate(
      seed = i,
      type = "interval",
      language = "r",
      decimals = 1,
      method = "survival"
    )

  res_interval_landmark <-
    res_interval_obj$results |>
    tidy_survfit_times(time_points) |>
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
  cst_survival_landmark_r <-
    cst_survival_landmark_r |>
    bind_rows(res_right_landmark, res_left_landmark, res_interval_landmark)
}

# ------------------------------------------------------------------------------

saveRDS(
  cst_survival_r,
  file = "comparisons-data/results/cst_survival_r.rds"
)

saveRDS(
  cst_survival_landmark_r,
  file = "comparisons-data/results/cst_survival_landmark_r.rds"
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
