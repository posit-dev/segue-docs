# Helpers shared by rounding_r.R and rounding_compare.R.
#
# Exact arithmetic uses gmp rationals (bigq), so reference answers do not
# depend on floating point at all.

library(gmp)

# ------------------------------------------------------------------------------
# Bit patterns. SAS HEX16. writes the IEEE 754 double big-endian.

hex_to_dbl <- function(h) {
  vapply(
    h,
    function(s) {
      starts <- seq(1, 15, by = 2)
      bytes <- as.raw(strtoi(substring(s, starts, starts + 1), 16L))
      readBin(bytes, "double", endian = "big")
    },
    numeric(1),
    USE.NAMES = FALSE
  )
}

dbl_to_hex <- function(x) {
  vapply(
    x,
    function(v) {
      bytes <- writeBin(v, raw(), size = 8, endian = "big")
      toupper(paste(as.character(bytes), collapse = ""))
    },
    character(1),
    USE.NAMES = FALSE
  )
}

# SAS TRUNC(x, len): keep the first `len` bytes of the big-endian double and
# zero the rest (this truncates the mantissa; it does not round it).
trunc_bytes <- function(x, len) {
  vapply(
    seq_along(x),
    function(i) {
      bytes <- writeBin(x[i], raw(), size = 8, endian = "big")
      keep <- seq_len(8) <= len[i]
      bytes[!keep] <- as.raw(0)
      readBin(bytes, "double", endian = "big")
    },
    numeric(1)
  )
}

# ------------------------------------------------------------------------------
# Decimal text -> exact rational

plain_decimal_re <- "^([-+]?)([0-9]*)(\\.([0-9]*))?([eE]([-+]?[0-9]+))?$"

is_plain_decimal <- function(s) {
  ok <- grepl(plain_decimal_re, s)
  has_digit <- grepl("[0-9]", sub("[eE].*$", "", s))
  ok & has_digit
}

dec_to_bigq <- function(s) {
  stopifnot(all(is_plain_decimal(s)))
  parts <- regmatches(s, regexec(plain_decimal_re, s))
  sgn <- vapply(parts, `[`, "", 2)
  int <- vapply(parts, `[`, "", 3)
  frac <- vapply(parts, `[`, "", 5)
  expo <- vapply(parts, `[`, "", 7)
  expo[expo == ""] <- "0"
  digits <- paste0(int, frac)
  # as.bigz() reads a leading 0 as octal ("0499" is NA), so drop them
  digits <- sub("^0+", "", digits)
  digits[digits == ""] <- "0"
  scale <- as.integer(expo) - nchar(frac)

  mant <- as.bigz(digits)
  neg <- sgn == "-"
  mant[neg] <- -mant[neg]

  num <- mant
  den <- as.bigz(rep(1, length(s)))
  pos_scale <- scale >= 0
  num[pos_scale] <- mant[pos_scale] * as.bigz(10)^scale[pos_scale]
  den[!pos_scale] <- as.bigz(10)^(-scale[!pos_scale])
  as.bigq(num, den)
}

# The rational number a rounding unit is meant to be: plain decimals, 10**(-d)
# and 1/n. Anything else returns NA (no reference is computed).
unit_intent_ok <- function(expr) {
  is_plain_decimal(expr) |
    grepl("^10\\*\\*\\(-[0-9]+\\)$", expr) |
    grepl("^1/[0-9]+$", expr)
}

unit_to_bigq <- function(expr) {
  stopifnot(all(unit_intent_ok(expr)))
  res <- as.bigq(rep(1, length(expr)))
  plain <- is_plain_decimal(expr)
  pow <- grepl("^10\\*\\*", expr)
  recip <- grepl("^1/", expr)
  res[plain] <- dec_to_bigq(expr[plain])
  pow_d <- as.integer(gsub("[^0-9]", "", sub("^10", "", expr[pow])))
  res[pow] <- as.bigq(1, as.bigz(10)^pow_d)
  res[recip] <- as.bigq(1, as.bigz(sub("^1/", "", expr[recip])))
  res
}

# ------------------------------------------------------------------------------
# Exact rational -> nearest double (ties to even), i.e. correctly rounded.
# gmp's as.double() truncates, so the neighbours are checked explicitly.

q_to_dbl <- function(q) {
  n <- length(q)
  res <- numeric(n)
  if (n == 0) {
    return(res)
  }
  neg <- q < 0
  a <- abs(q)
  is_zero <- a == 0

  d0 <- abs(as.double(a))
  e <- floor(log2(d0))
  # repair log2() at the edges of a binade
  too_big <- is.finite(e) & 2^e > d0
  e[too_big] <- e[too_big] - 1
  too_small <- is.finite(e) & 2^(e + 1) <= d0
  e[too_small] <- e[too_small] + 1
  e <- pmax(e, -1022)
  step_up <- 2^(e - 52)
  step_down <- step_up
  at_power <- d0 == 2^e & e > -1022
  step_down[at_power] <- step_up[at_power] / 2

  cand <- cbind(d0 - step_down, d0, d0 + step_up)
  best <- d0
  best_dist <- abs(as.bigq(d0) - a)
  for (j in c(1, 3)) {
    cj <- cand[, j]
    ok <- cj >= 0 & is.finite(cj)
    dist <- abs(as.bigq(cj) - a)
    better <- ok & dist < best_dist
    tie <- ok & dist == best_dist
    # ties to even: the candidate whose last mantissa bit is 0
    cj_even <- strtoi(substring(dbl_to_hex(cj), 16, 16), 16L) %% 2 == 0
    tie_win <- tie & cj_even
    swap <- better | tie_win
    best[swap] <- cj[swap]
    best_dist[swap] <- dist[swap]
  }
  res <- best
  res[neg] <- -res[neg]
  res[is_zero] <- 0
  res
}

# ------------------------------------------------------------------------------
# Round a rational to an integer: ties away from zero or to even. Returns bigz.

q_round <- function(r, ties = c("away", "even")) {
  ties <- match.arg(ties)
  neg <- r < 0
  a <- abs(r)
  f <- as.bigz(a)
  # as.bigz() truncates; make sure f = floor(a) for a >= 0
  over <- as.bigq(f) > a
  f[over] <- f[over] - 1
  frac <- a - as.bigq(f)
  half <- as.bigq(1, 2)
  n <- f
  up <- frac > half
  tie <- frac == half
  n[up] <- f[up] + 1
  odd <- as.bigz(f %% 2) == 1
  tie_up <- tie
  if (ties == "even") {
    tie_up <- tie & odd
  }
  n[tie_up] <- f[tie_up] + 1
  n[neg] <- -n[neg]
  n
}

# Integer n and d decimals -> fixed-point text, e.g. (2675, 3) -> "2.675"
bigz_to_fixed <- function(n, d) {
  neg <- n < 0
  digits <- as.character(abs(n))
  pad <- pmax(d + 1 - nchar(digits), 0)
  digits <- paste0(strrep("0", pad), digits)
  len <- nchar(digits)
  int_part <- substr(digits, 1, len - d)
  frac_part <- substr(digits, len - d + 1, len)
  txt <- paste0(int_part, ".", frac_part)
  no_dec <- d == 0
  txt[no_dec] <- int_part[no_dec]
  sgn <- character(length(n))
  sgn[neg] <- "-"
  paste0(sgn, txt)
}

# ------------------------------------------------------------------------------
# Translate the SAS test expressions into R code, so R "types the same thing".

sas_expr_to_r <- function(expr) {
  out <- expr
  out <- gsub("\\*\\*", "^", out)
  out <- gsub("constant\\('pi'\\)", "pi", out)
  out <- gsub("constant\\('e'\\)", "exp(1)", out)
  out <- gsub("constant\\('big'\\)", ".Machine$double.xmax", out)
  out <- gsub("constant\\('small'\\)", ".Machine$double.xmin", out)
  out <- gsub("constant\\('maceps'\\)", ".Machine$double.eps", out)
  out <- gsub("constant\\('sqrtmaceps'\\)", "sqrt(.Machine$double.eps)", out)
  out <- gsub("constant\\('exactint'\\)", "2^53", out)
  out <- gsub(
    "input\\('([0-9A-Fa-f]{16})', hex16\\.\\)",
    "hex_to_dbl(\"\\1\")",
    out
  )
  out <- gsub("input\\('([^']*)', 32\\.\\)", "as.numeric(\"\\1\")", out)
  is_missing <- grepl("^\\.[A-Z_]?$", expr)
  out[is_missing] <- "NA_real_"
  out
}

eval_r_code <- function(code) {
  vapply(code, function(z) eval(parse(text = z)), numeric(1), USE.NAMES = FALSE)
}
