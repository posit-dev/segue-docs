library(tidyverse)
library(segue)
library(sessioninfo)

# ------------------------------------------------------------------------------

source("comparisons-data/code/sim_skewed_data.R")
num_sim <- 100
wilcoxon_r <- NULL

# ------------------------------------------------------------------------------

for (i in 1:num_sim) {
  set.seed(i)
  sim_exp <- sim_skewed_data(200)

  wilcoxon_2_sided <-
    numeric_rank_test(y_1, group = x, data = sim_exp) |>
    tidy() |>
    mutate(
      seed = i,
      mean_x_A = mean(sim_exp$y_1[sim_exp$x == "A"]),
      mean_x_B = mean(sim_exp$y_1[sim_exp$x == "B"]),
      digits = 10
    )
  wilcoxon_2_lesser <-
    numeric_rank_test(y_1, group = x, data = sim_exp, alternative = "lesser") |>
    tidy() |>
    mutate(
      seed = i,
      mean_x_A = mean(sim_exp$y_1[sim_exp$x == "A"]),
      mean_x_B = mean(sim_exp$y_1[sim_exp$x == "B"]),
      digits = 10
    )
  wilcoxon_2_greater <-
    numeric_rank_test(
      y_1,
      group = x,
      data = sim_exp,
      alternative = "greater"
    ) |>
    tidy() |>
    mutate(
      seed = i,
      mean_x_A = mean(sim_exp$y_1[sim_exp$x == "A"]),
      mean_x_B = mean(sim_exp$y_1[sim_exp$x == "B"]),
      digits = 10
    )
  wilcoxon_r <-
    bind_rows(
      wilcoxon_r,
      wilcoxon_2_sided,
      wilcoxon_2_lesser,
      wilcoxon_2_greater
    )
}

# ------------------------------------------------------------------------------

for (i in 1:num_sim) {
  set.seed(i)
  sim_exp <- sim_skewed_data(200, decimals = 1)

  wilcoxon_2_sided <-
    numeric_rank_test(y_1, group = x, data = sim_exp) |>
    tidy() |>
    mutate(
      seed = i,
      mean_x_A = mean(sim_exp$y_1[sim_exp$x == "A"]),
      mean_x_B = mean(sim_exp$y_1[sim_exp$x == "B"]),
      digits = 1
    )
  wilcoxon_2_lesser <-
    numeric_rank_test(y_1, group = x, data = sim_exp, alternative = "lesser") |>
    tidy() |>
    mutate(
      seed = i,
      mean_x_A = mean(sim_exp$y_1[sim_exp$x == "A"]),
      mean_x_B = mean(sim_exp$y_1[sim_exp$x == "B"]),
      digits = 1
    )
  wilcoxon_2_greater <-
    numeric_rank_test(
      y_1,
      group = x,
      data = sim_exp,
      alternative = "greater"
    ) |>
    tidy() |>
    mutate(
      seed = i,
      mean_x_A = mean(sim_exp$y_1[sim_exp$x == "A"]),
      mean_x_B = mean(sim_exp$y_1[sim_exp$x == "B"]),
      digits = 1
    )
  wilcoxon_r <-
    bind_rows(
      wilcoxon_r,
      wilcoxon_2_sided,
      wilcoxon_2_lesser,
      wilcoxon_2_greater
    )
}

# ------------------------------------------------------------------------------

wilcoxon_r <- wilcoxon_r |> mutate(language = "r")

wilcoxon_si <- session_info()
wilcoxon_si

saveRDS(wilcoxon_r, file = "comparisons-data/results/nrt_wilcoxon_r.rds")
saveRDS(wilcoxon_si, file = "comparisons-data/results/nrt_wilcoxon_si.rds")

# ------------------------------------------------------------------------------

if (!interactive()) {
  q("no")
}
