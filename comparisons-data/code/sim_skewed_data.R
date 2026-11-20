sim_skewed_data <-
  function(size = 100,
           x_shift = 3,
           z_shift = c(1, -1),
           seed = sample.int(10^5, 1),
           decimals = 10) {
    require(dplyr)
    res <- data.frame(x = rep_len(LETTERS[1:2], size), z = rep_len(letters[1:3], size))
    res$x <- factor(res$x)
    res$z <- factor(res$z)

    rate_x <- if_else(res$x == "A", 3, 3 + x_shift)
    rate_z <- case_when(res$z == "a" ~ 3 + z_shift[1],
                        res$z == "b" ~ 3 + z_shift[2],
                        TRUE ~ 3)
    res$y_1 <- round(rexp(size, rate_x), digits = decimals)
    res$y_2 <- round(rexp(size, rate_z), digits = decimals)
    res$y_3 <- round(rexp(size, rate_x + rate_z - 3), digits = decimals)

    res
  }
