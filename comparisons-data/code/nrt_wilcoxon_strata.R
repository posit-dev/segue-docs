library(tidyverse)
library(segue)
library(sessioninfo)

# ------------------------------------------------------------------------------

source("comparisons-data/code/sim_skewed_data.R")
num_sim <- 100
wilcoxon_strata_r <- NULL

# ------------------------------------------------------------------------------

for (i in 1:num_sim) {
  set.seed(i)
  sim_exp <- sim_skewed_data(200)

  wilcoxon_strata_2_sided <-
    numeric_rank_test(y_1,
                      group = x,
                      strata = z,
                      data = sim_exp,
                      method = "wilcoxon_stratified") |>
    tidy() |>
    mutate(
      seed = i,
      mean_x_A = mean(sim_exp$y_1[sim_exp$x == "A"]),
      mean_x_B = mean(sim_exp$y_1[sim_exp$x == "B"]),
      digits = 10
    )
  wilcoxon_strata_2_lesser <-
    numeric_rank_test(
      y_1,
      group = x,
      strata = z,
      data = sim_exp,
      method = "wilcoxon_stratified",
      alternative = "lesser"
    ) |>
    tidy() |>
    mutate(
      seed = i,
      mean_x_A = mean(sim_exp$y_1[sim_exp$x == "A"]),
      mean_x_B = mean(sim_exp$y_1[sim_exp$x == "B"]),
      digits = 10
    )
  wilcoxon_strata_2_greater <-
    numeric_rank_test(
      y_1,
      group = x,
      strata = z,
      data = sim_exp,
      method = "wilcoxon_stratified",
      alternative = "greater"
    ) |>
    tidy() |>
    mutate(
      seed = i,
      mean_x_A = mean(sim_exp$y_1[sim_exp$x == "A"]),
      mean_x_B = mean(sim_exp$y_1[sim_exp$x == "B"]),
      digits = 10
    )
  wilcoxon_strata_r <-
    bind_rows(
      wilcoxon_strata_r,
      wilcoxon_strata_2_sided,
      wilcoxon_strata_2_lesser,
      wilcoxon_strata_2_greater
    )
}

# ------------------------------------------------------------------------------

for (i in 1:num_sim) {
  set.seed(i)
  sim_exp <- sim_skewed_data(200, decimals = 1)

  wilcoxon_strata_2_sided <-
    numeric_rank_test(y_1,
                      group = x,
                      strata = z,
                      data = sim_exp,
                      method = "wilcoxon_stratified") |>
    tidy() |>
    mutate(
      seed = i,
      mean_x_A = mean(sim_exp$y_1[sim_exp$x == "A"]),
      mean_x_B = mean(sim_exp$y_1[sim_exp$x == "B"]),
      digits = 1
    )
  wilcoxon_strata_2_lesser <-
    numeric_rank_test(
      y_1,
      group = x,
      strata = z,
      data = sim_exp,
      method = "wilcoxon_stratified",
      alternative = "lesser"
    ) |>
    tidy() |>
    mutate(
      seed = i,
      mean_x_A = mean(sim_exp$y_1[sim_exp$x == "A"]),
      mean_x_B = mean(sim_exp$y_1[sim_exp$x == "B"]),
      digits = 1
    )
  wilcoxon_strata_2_greater <-
    numeric_rank_test(
      y_1,
      group = x,
      strata = z,
      data = sim_exp,
      method = "wilcoxon_stratified",
      alternative = "greater"
    ) |>
    tidy() |>
    mutate(
      seed = i,
      mean_x_A = mean(sim_exp$y_1[sim_exp$x == "A"]),
      mean_x_B = mean(sim_exp$y_1[sim_exp$x == "B"]),
      digits = 1
    )
  wilcoxon_strata_r <-
    bind_rows(
      wilcoxon_strata_r,
      wilcoxon_strata_2_sided,
      wilcoxon_strata_2_lesser,
      wilcoxon_strata_2_greater
    )
}

# ------------------------------------------------------------------------------

wilcoxon_strata_r <- wilcoxon_strata_r |> mutate(language = "r")

wilcoxon_strata_si <- session_info()
wilcoxon_strata_si

saveRDS(wilcoxon_strata_r, file = "comparisons-data/results/nrt_wilcoxon_strata_r.rds")
saveRDS(wilcoxon_strata_si, file = "comparisons-data/results/nrt_wilcoxon_strata_si.rds")

# ------------------------------------------------------------------------------

if (!interactive()) {
  q("no")
}
