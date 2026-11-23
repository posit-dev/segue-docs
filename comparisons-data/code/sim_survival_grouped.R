# Simulate two-group right-censored survival data.
#
# Event times are Weibull with proportional hazards. The control hazard is
# h(t) = lambda * shape * t^(shape - 1) with lambda = log(2), so the control
# median is 1 (the time unit is "control medians"). The treatment group's
# hazard is multiplied by HR = exp(beta), where beta ~ Normal(effect_mean,
# effect_sd) is drawn once per data set.
#
# Censoring times are independent exponential with rate theta. The rate that
# gives a target censoring proportion is found analytically (see
# find_cens_rate()), so no empirical calibration is needed.
#
# Output columns: time, event, group, median_control, median_treated, seed.
# median_control and median_treated are the true group medians, constant
# within a data set, for computing the effect size.

# Expected proportion censored for exponential censoring with rate `theta`.
# For a group with Weibull rate `lambda`, T = (S / lambda)^(1 / shape) with
# S ~ Exponential(1), and P(T < C) = E[exp(-theta * T)], which is an integral
# over s in (0, Inf), truncated where the integrand is negligible.
expected_cens_prop <- function(theta, hr, shape, n_control, n_treated) {
  prob_event_first <- function(lambda) {
    f <- function(s) exp(-s - theta * (s / lambda)^(1 / shape))
    # Beyond s = 50 the exp(-s) term, and beyond theta * t = 40 the censoring
    # term, make the integrand negligible (< 1e-17). Truncating there keeps
    # integrate() stable for very large and very small theta.
    s_max <- pmin(50, lambda * (40 / theta)^shape)
    integrate(f, lower = 0, upper = s_max, subdivisions = 500L)$value
  }
  lambda_control <- log(2)
  lambda_treated <- log(2) * hr
  p_event <-
    (n_control *
      prob_event_first(lambda_control) +
      n_treated * prob_event_first(lambda_treated)) /
    (n_control + n_treated)
  1 - p_event
}

# Censoring rate (theta) that gives an expected censoring proportion of
# `cens_prop`, found by root finding on log(theta).
find_cens_rate <- function(cens_prop, hr, shape, n_control, n_treated) {
  f <- function(log_theta) {
    expected_cens_prop(exp(log_theta), hr, shape, n_control, n_treated) -
      cens_prop
  }
  root <- uniroot(f, interval = c(-10, 10), tol = 1e-10)$root
  exp(root)
}

sim_survival_grouped <- function(
  n = 100,
  cens_prop = 0.3,
  effect_mean = log(0.7),
  effect_sd = 0.2,
  seed = sample.int(10^5, 1),
  shape = 1.5
) {
  stopifnot(
    "`n` must be a single whole number of at least 4" = is.numeric(n) &&
      length(n) == 1 &&
      n >= 4 &&
      n == round(n),
    "`cens_prop` must be a single number strictly between 0 and 1" = is.numeric(
      cens_prop
    ) &&
      length(cens_prop) == 1 &&
      cens_prop > 0 &&
      cens_prop < 1,
    "`effect_mean` must be a single number" = is.numeric(effect_mean) &&
      length(effect_mean) == 1,
    "`effect_sd` must be a single non-negative number" = is.numeric(
      effect_sd
    ) &&
      length(effect_sd) == 1 &&
      effect_sd >= 0,
    "`seed` must be a single number" = is.numeric(seed) && length(seed) == 1,
    "`shape` must be a single positive number" = is.numeric(shape) &&
      length(shape) == 1 &&
      shape > 0
  )

  set.seed(seed)

  n_control <- ceiling(n / 2)
  n_treated <- n - n_control
  group_num <- rep(0:1, c(n_control, n_treated))

  log_hr <- rnorm(1, mean = effect_mean, sd = effect_sd)
  hr <- exp(log_hr)

  lambda <- log(2) * hr^group_num
  event_time <- (-log(runif(n)) / lambda)^(1 / shape)

  theta <- find_cens_rate(cens_prop, hr, shape, n_control, n_treated)
  cens_time <- rexp(n, rate = theta)

  data.frame(
    time = pmin(event_time, cens_time),
    event = as.integer(event_time <= cens_time),
    group = factor(
      group_num,
      levels = 0:1,
      labels = c("control", "treatment")
    ),
    median_control = 1,
    median_treated = hr^(-1 / shape),
    seed = seed
  )
}
