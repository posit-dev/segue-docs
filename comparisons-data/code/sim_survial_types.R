# Simulate one-population event time data with different censoring types.
#
# Event times are Weibull(shape, scale). Censoring is generated so that the
# expected proportion of censored observations is about `cens_rate`.
#
# Arguments:
#   seed      : integer seed, used via withr::with_seed().
#   n         : sample size.
#   type      : "right", "left", "interval", or "interval2". The two
#               interval types simulate the same data (same seed, same
#               values) and differ only in how it is coded; see "Value".
#   cens_rate : target censoring proportion (default 0.20). See "Censoring
#               mechanisms" below for what this means for each type.
#   shape,
#   scale     : Weibull parameters of the true event time distribution.
#   visit_gap : spacing between inspection visits (interval type only).
#               Defaults to scale / 5.
#   keep_true : if TRUE, include the true (latent) event time as `true_time`.
#   decimals  : number of decimal places used to round all returned times
#               (via round()). Default 10. Rounding also removes floating
#               point noise, so visit times such as 3 * 0.6 tie exactly.
#
# Censoring mechanisms:
#   right    : C ~ Exponential(lambda), with lambda chosen so that
#              P(C < T) = cens_rate. Observe min(T, C).
#   left     : L ~ Exponential(mu), with mu chosen so that
#              P(T < L) = cens_rate. If T < L, we only know T <= L
#              (left censored at L). Otherwise T is observed exactly.
#   interval,
#   interval2: visits at visit_gap, 2 * visit_gap, ...; dropout at
#              C ~ Exponential(lambda) as in the right type, so about
#              `cens_rate` are right censored at C. Events before dropout are
#              known only to lie between the last visit before T and the
#              first visit (or dropout) after T. An event before the first
#              visit is left censored. All other events are interval
#              censored, so for this type `cens_rate` is the right-censoring
#              rate only.
#
# Value: a tibble with columns
#   time  : observed time (lower bound for interval-censored rows).
#           For interval2: the lower bound, NA when left censored.
#   time2 : upper bound for interval-censored rows, NA otherwise.
#           For interval2: the upper bound, NA when right censored, and
#           equal to `time` for exact events.
#   event : status coded with the survival::Surv() defaults:
#             right    : 0 = censored, 1 = event
#             left     : 0 = left censored, 1 = event
#             interval : 0 = right, 1 = event, 2 = left, 3 = interval censored
#           For interval2, Surv() does not use `event`; it keeps the
#           interval codes for reference.
#   type  : the censoring type, which also works as the `type` argument of
#           Surv().
#
# Use with survival:
#   right    : Surv(time, event)
#   left     : Surv(time, event, type = "left")
#   interval : Surv(time, time2, event, type = "interval")
#   interval2: Surv(time, time2, type = "interval2")
#
# The interval2 layout matches SAS PROC ICLIFETEST input,
# TIME (time, time2);, where a missing bound marks an open end.

sim_survial_types <- function(
  seed,
  n,
  type = c("right", "left", "interval", "interval2"),
  cens_rate = 0.2,
  shape = 1.5,
  scale = 10,
  visit_gap = NULL,
  keep_true = FALSE,
  decimals = 10
) {
  type <- match.arg(type)
  check_scalar_num(seed, "seed")
  check_scalar_num(n, "n")
  if (n < 1 || n != round(n)) {
    stop("`n` must be a positive integer.", call. = FALSE)
  }
  check_scalar_num(cens_rate, "cens_rate")
  if (cens_rate < 0 || cens_rate >= 1) {
    stop("`cens_rate` must be in [0, 1).", call. = FALSE)
  }
  check_scalar_num(shape, "shape", positive = TRUE)
  check_scalar_num(scale, "scale", positive = TRUE)
  if (is.null(visit_gap)) {
    visit_gap <- scale / 5
  }
  check_scalar_num(visit_gap, "visit_gap", positive = TRUE)
  check_scalar_num(decimals, "decimals")
  if (decimals != round(decimals)) {
    stop("`decimals` must be a whole number.", call. = FALSE)
  }

  res <- withr::with_seed(seed, {
    true_time <- stats::rweibull(n, shape = shape, scale = scale)
    obs <- switch(
      type,
      right = sim_right(true_time, cens_rate, shape, scale),
      left = sim_left(true_time, cens_rate, shape, scale),
      interval = sim_interval(true_time, cens_rate, shape, scale, visit_gap),
      interval2 = sim_interval(true_time, cens_rate, shape, scale, visit_gap)
    )
    if (type == "interval2") {
      obs <- to_interval2(obs)
    }
    obs$true_time <- true_time
    obs
  })

  out <- tibble::tibble(
    time = round(res$time, decimals),
    time2 = round(res$time2, decimals),
    event = as.integer(res$event),
    type = type
  )
  if (keep_true) {
    out$true_time <- round(res$true_time, decimals)
  }
  out
}

# ------------------------------------------------------------------------------
# Generators for each censoring type

sim_right <- function(true_time, cens_rate, shape, scale) {
  n <- length(true_time)
  cens_time <- draw_dropout(n, cens_rate, shape, scale)
  list(
    time = pmin(true_time, cens_time),
    time2 = rep(NA_real_, n),
    event = true_time <= cens_time
  )
}

sim_left <- function(true_time, cens_rate, shape, scale) {
  n <- length(true_time)
  if (cens_rate == 0) {
    return(list(time = true_time, time2 = rep(NA_real_, n), event = rep(1L, n)))
  }
  rate <- calibrate_rate(cens_rate, shape, scale)
  detect_time <- stats::rexp(n, rate = rate)
  is_cens <- true_time < detect_time
  time <- true_time
  time[is_cens] <- detect_time[is_cens]
  list(time = time, time2 = rep(NA_real_, n), event = !is_cens)
}

sim_interval <- function(true_time, cens_rate, shape, scale, visit_gap) {
  n <- length(true_time)
  drop_time <- draw_dropout(n, cens_rate, shape, scale)

  # Last visit strictly before the event, and the first visit at or after it.
  lower <- visit_gap * (ceiling(true_time / visit_gap) - 1)
  upper <- pmin(lower + visit_gap, drop_time)

  time <- lower
  time2 <- upper
  event <- rep(3L, n)

  # Event before the first visit: left censored at the first assessment.
  is_left <- lower == 0
  time[is_left] <- upper[is_left]
  time2[is_left] <- NA_real_
  event[is_left] <- 2L

  # Dropout before the event: right censored at the dropout time.
  is_right <- true_time > drop_time
  time[is_right] <- drop_time[is_right]
  time2[is_right] <- NA_real_
  event[is_right] <- 0L

  list(time = time, time2 = time2, event = event)
}

# Recode interval status data (0-3) as lower/upper bounds with NA for an
# open end, as used by Surv(type = "interval2") and SAS PROC ICLIFETEST.
to_interval2 <- function(obs) {
  lower <- obs$time
  upper <- obs$time2

  is_exact <- obs$event == 1L
  upper[is_exact] <- obs$time[is_exact]

  is_right <- obs$event == 0L
  upper[is_right] <- NA_real_

  is_left <- obs$event == 2L
  lower[is_left] <- NA_real_
  upper[is_left] <- obs$time[is_left]

  obs$time <- lower
  obs$time2 <- upper
  obs
}

# ------------------------------------------------------------------------------
# Helpers

# Exponential dropout times with P(C < T) = cens_rate (no dropout when 0).
draw_dropout <- function(n, cens_rate, shape, scale) {
  if (cens_rate == 0) {
    return(rep(Inf, n))
  }
  rate <- calibrate_rate(1 - cens_rate, shape, scale)
  stats::rexp(n, rate = rate)
}

# Laplace transform of the Weibull distribution: E[exp(-s * T)].
weibull_laplace <- function(s, shape, scale) {
  integrand <- function(t) {
    exp(-s * t) * stats::dweibull(t, shape = shape, scale = scale)
  }
  stats::integrate(integrand, lower = 0, upper = Inf)$value
}

# Find the exponential rate s where E[exp(-s * T)] = target.
#   right censoring: P(C >= T) = E[exp(-s T)] = 1 - cens_rate
#   left censoring:  P(L > T)  = E[exp(-s T)] = cens_rate
# Searching on log(s) keeps the root finding stable across scales.
calibrate_rate <- function(target, shape, scale) {
  obj <- function(log_s) {
    weibull_laplace(exp(log_s), shape, scale) - target
  }
  root <- stats::uniroot(
    obj,
    interval = log(c(1e-3, 1e3) / scale),
    extendInt = "downX",
    tol = 1e-10
  )
  exp(root$root)
}

check_scalar_num <- function(x, name, positive = FALSE) {
  ok <- is.numeric(x) && length(x) == 1 && is.finite(x)
  if (!ok) {
    stop("`", name, "` must be a single finite number.", call. = FALSE)
  }
  if (positive && x <= 0) {
    stop("`", name, "` must be positive.", call. = FALSE)
  }
  invisible(x)
}
