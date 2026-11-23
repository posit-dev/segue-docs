library(tidyverse)
library(survival)
library(segue)
library(sessioninfo)

# ------------------------------------------------------------------------------

source("comparisons-data/code/sim_survial_types.R")
source("comparisons-data/code/tidy_survfit_times.R")
num_sim <- 100
cst_survival_sas <- NULL
cst_survival_landmark_sas <- NULL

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
      type = "right",
      method = "survival_sas"
    )

  res_right <-
    res_right_obj |>
    tidy() |>
    mutate(
      seed = i,
      type = "right",
      language = "r",
      decimals = 6,
      method = "survival_sas"
    )

  res_right_landmark <-
    res_right_obj$results |>
    tidy_survfit_times(time_points) |>
    mutate(
      seed = i,
      type = "right",
      language = "r",
      decimals = 6,
      method = "survival_sas"
    )

  set.seed(i)
  sim_surv_left <- sim_survial_types(i, n = 200, type = "left", decimals = 6)

  res_left_obj <-
    censored_survival_table(
      time,
      event,
      data = sim_surv_left,
      type = "left",
      method = "survival_sas"
    )

  res_left <-
    res_left_obj |>
    tidy() |>
    mutate(
      seed = i,
      type = "left",
      language = "r",
      decimals = 6,
      method = "survival_sas"
    )

  res_left_landmark <-
    res_left_obj$results |>
    tidy_survfit_times(time_points) |>
    mutate(
      seed = i,
      type = "left",
      language = "r",
      decimals = 6,
      method = "survival_sas"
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
      type = "interval",
      method = "survival_sas"
    )

  res_interval <-
    res_interval_obj |>
    tidy() |>
    mutate(
      seed = i,
      type = "interval",
      language = "r",
      decimals = 6,
      method = "survival_sas"
    )

  res_interval_landmark <-
    res_interval_obj$results |>
    tidy_survfit_times(time_points) |>
    mutate(
      seed = i,
      type = "interval",
      language = "r",
      decimals = 6,
      method = "survival_sas"
    )

  cst_survival_sas <-
    cst_survival_sas |>
    bind_rows(res_right, res_left, res_interval)
  cst_survival_landmark_sas <-
    cst_survival_landmark_sas |>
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
      type = "right",
      method = "survival_sas"
    )

  res_right <-
    res_right_obj |>
    tidy() |>
    mutate(
      seed = i,
      type = "right",
      language = "r",
      decimals = 1,
      method = "survival_sas"
    )

  res_right_landmark <-
    res_right_obj$results |>
    tidy_survfit_times(time_points) |>
    mutate(
      seed = i,
      type = "right",
      language = "r",
      decimals = 1,
      method = "survival_sas"
    )

  set.seed(i)
  sim_surv_left <- sim_survial_types(i, n = 200, type = "left", decimals = 1)

  res_left_obj <-
    censored_survival_table(
      time,
      event,
      data = sim_surv_left,
      type = "left",
      method = "survival_sas"
    )

  res_left <-
    res_left_obj |>
    tidy() |>
    mutate(
      seed = i,
      type = "left",
      language = "r",
      decimals = 1,
      method = "survival_sas"
    )

  res_left_landmark <-
    res_left_obj$results |>
    tidy_survfit_times(time_points) |>
    mutate(
      seed = i,
      type = "left",
      language = "r",
      decimals = 1,
      method = "survival_sas"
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
      type = "interval",
      method = "survival_sas"
    )

  res_interval <-
    res_interval_obj |>
    tidy() |>
    mutate(
      seed = i,
      type = "interval",
      language = "r",
      decimals = 1,
      method = "survival_sas"
    )

  res_interval_landmark <-
    res_interval_obj$results |>
    tidy_survfit_times(time_points) |>
    mutate(
      seed = i,
      type = "interval",
      language = "r",
      decimals = 1,
      method = "survival_sas"
    )

  cst_survival_sas <-
    cst_survival_sas |>
    bind_rows(res_right, res_left, res_interval)
  cst_survival_landmark_sas <-
    cst_survival_landmark_sas |>
    bind_rows(res_right_landmark, res_left_landmark, res_interval_landmark)
}

# ------------------------------------------------------------------------------

saveRDS(
  cst_survival_sas,
  file = "comparisons-data/results/cst_survival_sas.rds"
)

saveRDS(
  cst_survival_landmark_sas,
  file = "comparisons-data/results/cst_survival_landmark_sas.rds"
)

# ------------------------------------------------------------------------------

cst_survival_sas_si <- session_info()
cst_survival_sas_si
saveRDS(
  cst_survival_sas_si,
  file = "comparisons-data/results/cst_survival_sas_si.rds"
)

# ------------------------------------------------------------------------------

if (!interactive()) {
  q("no")
}
