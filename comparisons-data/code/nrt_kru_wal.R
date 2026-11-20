library(tidyverse)
library(segue)
library(sessioninfo)

# ------------------------------------------------------------------------------

source("comparisons-data/code/sim_skewed_data.R")
num_sim <- 100
kru_wal_r <- NULL

# ------------------------------------------------------------------------------

for (i in 1:num_sim) {
  set.seed(i)
  sim_exp <- sim_skewed_data(200)

  kru_wal_2_sided <-
    numeric_rank_test(y_2,
                      group = z,
                      data = sim_exp,
                      method = "kruskal_wallis") |>
    tidy() |>
    mutate(
      seed = i,
      mean_z_a = mean(sim_exp$y_2[sim_exp$z == "a"]),
      mean_z_b = mean(sim_exp$y_2[sim_exp$z == "b"]),
      mean_z_c = mean(sim_exp$y_2[sim_exp$z == "c"]),
      digits = 10
    )

  kru_wal_r <- bind_rows(kru_wal_r, kru_wal_2_sided)
}

# ------------------------------------------------------------------------------

for (i in 1:num_sim) {
  set.seed(i)
  sim_exp <- sim_skewed_data(200, decimals = 1)

  kru_wal_2_sided <-
    numeric_rank_test(y_2,
                      group = z,
                      data = sim_exp,
                      method = "kruskal_wallis") |>
    tidy() |>
    mutate(
      seed = i,
      mean_z_a = mean(sim_exp$y_2[sim_exp$z == "a"]),
      mean_z_b = mean(sim_exp$y_2[sim_exp$z == "b"]),
      mean_z_c = mean(sim_exp$y_2[sim_exp$z == "c"]),
      digits = 1
    )
  kru_wal_r <- bind_rows(kru_wal_r, kru_wal_2_sided)
}

# ------------------------------------------------------------------------------

kru_wal_r <- kru_wal_r |> mutate(language = "r")

kru_wal_si <- session_info()
kru_wal_si

saveRDS(kru_wal_r, file = "comparisons-data/results/nrt_kru_wal_r.rds")
saveRDS(kru_wal_si, file = "comparisons-data/results/nrt_kru_wal_si.rds")

# ------------------------------------------------------------------------------

if (!interactive()) {
  q("no")
}
