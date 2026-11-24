# SAS rounding compared with R

This comparison supports `sas_round()` and `sas_format()` in segue (PR branch `sas-round`). It runs SAS rounding functions and formats on about 23k test values, then compares them bit-for-bit with R, with `segue::sas_round()` / `sas_format()`, and with exact rational arithmetic.

## Files

| file | what it does |
|---|---|
| `code/rounding_sas.sas` | SAS program; writes the six `results/rounding_*_sas.sas7bdat` data sets |
| `results/rounding_sas.log` | SAS log of the run used here |
| `code/rounding_segue_sas.sas` | SAS `ROUND()`, `ROUNDE()`, `ROUNDZ()` on the 540 cases of segue's `tests/testthat/fixtures/sas-round/cases.csv` (embedded as hex datalines, from segue commit `88db420`); writes `results/rounding_segue_sas.sas7bdat`. segue's `make-sas-observed.R` turns its `ROUND()` rows into the fixture `sas-results.csv`. Log in `results/rounding_segue_sas.log`. |
| `code/rounding_helpers.R` | shared helpers: hex/double conversion, exact decimal and rational rounding with gmp |
| `code/rounding_r.R` | R results on the same doubles → `results/rounding_r.rds` |
| `code/rounding_compare.R` | joins SAS and R, summarises → `results/rounding_compare.rds` and `results/rounding_compare.Rout` |

To rerun everything, from the repo root: `make rounding`. This runs both SAS programs on SAS Viya through vsub (see the top of the `Makefile`), then `rounding_r.R` and `rounding_compare.R`, writing logs and `.Rout` files to `results/`. `rounding_r.R` loads segue with `pkgload::load_all("~/github/segue")`, so it uses whatever is checked out there.

## Versions

### SAS

| item | value |
|---|---|
| program version | `2026-11-10.3` (the file is now `2026-11-10.4`; only a comment changed) |
| SAS | `V.04.00M0P060826` (SAS Viya), run from SAS Studio 2026.06 |
| platform | Linux X64 (`LIN X64`) |
| encoding | utf-8 |
| `DECIMALCONV=` | session default `COMPATIBLE`; formats and conversions run under `COMPATIBLE` and `STDIEEE` |
| `MISSING=` | `.` |
| run | 2026-11-10 16:07:54 |

### R

| item | value |
|---|---|
| R | 4.6.1 (2026-06-24) |
| platform | `aarch64-apple-darwin23` (Apple Silicon) |
| `long double` | 8 bytes, the same as `double` (`capabilities("long.double")` is `FALSE`) |
| segue | 0.0.0.9000, branch `sas-round`, commit `88db420` plus the uncommitted changes below, loaded with `pkgload::load_all()` |
| janitor | 2.2.1 |
| gmp | 0.7.5.1 |
| haven | 2.5.5 |
| run | 2026-11-10 16:23 |

### SAS program revisions

| version | outcome |
|---|---|
| `.1` | Failed: SAS rejects subnormal literals (`1e-310`, `4.9e-324`) at compile time, which put the session in syntax-check mode, so no data was written. |
| `.2` | Failed: `PUTN()` on the IEEE +Inf bit pattern under `DECIMALCONV=STDIEEE` gives "ERROR: An unknown, abnormal error has occurred". Non-finite values are now skipped in that mode (`skipped = 1`). |
| `.3` | Ran cleanly. These results. |
| `.4` | Comment fix only (what `HEX16.` shows for missing values). |

## Test data

| set | values | what |
|---|---|---|
| `special` | 98 | hand-picked edge cases: halfway decimals, signed zero, values near 2^52 and 2^53, the largest double, subnormals, IEEE Inf/NaN bit patterns, special missing values |
| `grid_1dp` | 2,001 | every 1-decimal value in [-100, 100] |
| `grid_3dp` | 6,001 | every 3-decimal value in [-3, 3] |
| `grid_4dp` | 10,001 | every 4-decimal value in [0, 1] |
| `probe_half` | 27 bases + 3,456 probes | halfway points (2.675 with unit 0.01, ...) moved by ±1–16 ulps or by 1e-16 to 1e-6 (absolute in units, or relative) |
| `probe_int` | 9 bases + 1,152 probes | the same probes around integers |

There are 59 rounding units (including `0.01`, `10**(-2)` and `1/100`, which all give the same double; non-decimal units such as 0.7, 1/3 and 1/7; and invalid ones) and `TRUNC` lengths 2–9. In total that's 351,534 SAS function results and 276,724 SAS format results.

All 431,851 non-missing doubles that R read from the SAS data sets match SAS's own `HEX16.` bit patterns. haven reads `.A`, `.Z`, and `._` as tagged NAs.

## Changes made in segue

Based on these findings, `sas_round()`, `sas_format()`, and their tests were updated on segue's `sas-round` branch (not committed yet; see `plans/2026-11-10-1629-sas-round-sas-validation.md` there). Against this SAS run:

| function | `88db420` | updated |
|---|---|---|
| `sas_round()` vs `ROUND()` (70,688 results) | 124 differ | 27 differ, all with `abs(x)` or `abs(x / unit)` of 1e15 or more |
| `sas_format()` vs `32.d` under `COMPATIBLE` (100,516 results) | 3,207 differ (96.81% agree) | 599 differ (99.40% agree; 99.95% when fewer than 15 digits are shown) |

- `sas_round()` decides on `x / unit` in every branch (fixes the 5 values exactly 1e-12 from halfway) and rejects units at or below `.Machine$double.xmin`, as SAS does.
- `sas_format()` no longer uses `sas_round()`. It rounds `x * 10^digits` half away from zero with a relative 1e-16 tolerance, shows at most 15 significant digits (then zeros), keeps the sign of negative values that round to zero, and treats subnormals as zero.
- New fixtures in `tests/testthat/fixtures/sas-round/` hold 14,518 observed `ROUND()` results and 8,904 observed format results from this run (built by `make-sas-observed.R`, which reads this repo's `results/`).

The findings below describe segue at `88db420`, before these changes.

## Findings for segue

### `sas_round()` against SAS `ROUND()`

`sas_round()` matches SAS exactly on all 48,008 grid results and all 12,744 one-argument results (`ROUND(x)`). Over all 70,688 `ROUND` comparisons it disagrees in 124:

| difference | n | details |
|---|---|---|
| SAS rejects the unit | 91 | SAS treats `constant('small')` (2.2e-308) as an invalid argument and returns missing; `sas_round()` returns a number. SAS accepts `1e-300`. |
| halfway fuzz boundary | 5 | Values exactly 1e-12 relative from halfway, such as `0.14999999999985` with unit 0.1: SAS gives 0.1, `sas_round()` 0.2. |
| large `x / unit` | 28 | The unit is tiny (`1e-15`, `1e-16`) or `|x|` is around 1e15 or more; results differ by a few ulps. |

Both put the halfway fuzz in the same place: a value counts as halfway when `x / unit` is within 1e-12 relative of the halfway point. The 5 boundary cases sit exactly at 1e-12. `sas_round()` decides using `x * divisor` when the unit is the reciprocal of an integer, and SAS appears to use `x / unit`. A prototype that decides on `x / unit` in every branch, while still building the result as in `sas_round()`, cut the disagreements from 33 to 27. It fixes all 5 boundary cases and one large-ratio case.

The `|x / unit| >= 2^52` shortcut (return `x` unchanged) is close to what SAS does, and removing it makes things much worse (283 disagreements). Moving it to 2^53 is also worse. SAS doesn't follow a clean rule here: it returns 0.5 for `ROUND(0.49999999999999994, 1e-16)` and `1000000000000001` for `ROUND(1000000000000000.5, 0.5)`, although that value is already a multiple of 0.5. These are beyond 15 significant digits. I'd document them rather than copy them.

Answers to segue's skipped tests:

- `ROUND(1e300, 1e-15)` is `1e300`, unchanged, with SAS's own bits for `1e300`.
- `ROUND(1, 1e-300)` is 1, and a unit of `1e-300` is valid. A unit of 2.2e-308 is invalid: SAS returns missing and sets `_ERROR_`. Units `1e-320` and `5e-324` weren't tested, but they're smaller still, so SAS almost certainly rejects them rather than returning 1.
- `ROUND(constant('big'), 1e300)` agrees with `sas_round()`.
- Cases 528–540 (0.00015-style units, `0.1111` and `0.11111` units on 1.7e308) and `put x 20.10` for 123456789.123456 weren't in this run. `code/rounding_segue_sas.sas` (version `2026-11-12.1`) runs every case of `cases.csv` and will settle them.

### `sas_format()` against SAS `w.d` formats

SAS `w.d` formats do **not** use `ROUND()`. Under the default `DECIMALCONV=COMPATIBLE`, a format behaves like this: convert the double to 15 significant decimal digits, then round that decimal half away from zero. That model matches all grid results and leaves 970 of 100,516 `32.d` results unexplained, against 3,207 for the current `sas_format()`. All 970 are values with 15 or more significant digits, where SAS's digit generation is irregular: `e` in `32.15` gives `2.718281828459040`, which looks truncated, and 1/3 gives `0.333333333333330`.

Where `sas_format()` differs from SAS (`COMPATIBLE` / `STDIEEE`):

| cause | `COMPATIBLE` | `STDIEEE` |
|---|---|---|
| negative zero | 686 | 689 |
| more than 15 significant digits | 1,564 | 1,371 |
| other (mostly fuzz) | 957 | 2,321 |

- **Negative zero.** SAS prints `-0`, `-0.0`, `-0.00` for negative values that round to zero, under both settings. For example, -0.4 in `32.0` is `-0`, and -0.001 in `32.2` is `-0.00`. segue's test `expect_identical(sas_format(-0.4), "0")` expects the opposite.
- **Fuzz.** A format's fuzz is far narrower than `ROUND()`'s. In `32.0`, `0.4999999999999982` prints `0` and `1.4999999999999964` prints `1`, but `sas_round()` turns them into 1 and 2. `0.49999999999999994` prints `1` because it is `0.500000000000000` at 15 digits. So `sas_format()` shouldn't be built on `sas_round()`.
- **Digit limit.** With 15 or more significant digits, `COMPATIBLE` pads with zeros: `1/3` in `32.15` is `0.333333333333330`, and `1000000000000000.5` in `32.1` is `1000000000000000.0`. This supports the skipped "pads with zeros beyond 15 significant digits" test.
- **`DECIMALCONV` changes format results.** Under `STDIEEE`, `w.d` formats round the exact binary value. 2.675 in `32.2` is `2.67` under `STDIEEE` and `2.68` under `COMPATIBLE`; `DOLLAR`, `COMMA`, `NUMX` and `BESTw.` (e.g. `BEST4.`) behave the same way. `STDIEEE` is closest to `sprintf()` (98.59% identical). `sas_format()` should say that it reproduces `COMPATIBLE`.

### Values written as literals in R tests

R turns decimal text into doubles less accurately than SAS. SAS gives the correctly rounded double for all 18,157 test expressions, as literals and with `INPUT()`, under both settings. R's parser and `as.numeric()` get 13 wrong on this machine, by up to a few ulps:

| text | R | correct (and SAS) |
|---|---|---|
| `1e300` | 1.0000000000000006e300 | 1.0000000000000001e300 |
| `1e100` | 1.0000000000000002e100 | 1e100 |
| `1e-300` | 9.9999999999999936e-301 | 1e-300 |
| `1.7976931348623157e308` | `Inf` | 1.7976931348623157e308 |
| `2.2250738585072014e-308` | 2.2250738585071994e-308 | 2.2250738585072014e-308 |
| `1000000000000000.5` | 1000000000000000.4 | 1000000000000000.5 |
| `4503599627370495.5` | 4503599627370495 | 4503599627370495.5 |
| `123456789012345678` | 1.234567890123457e17 | 1.2345678901234568e17 |

In a random sample of 3,005 decimals (mostly 1–17 decimal places), R got 257 wrong; Python's `float()` and the exact gmp conversion agreed on every one. This is R's `R_strtod()` on a platform without an extended `long double`. For segue, a literal such as `1e300` or `1.7e308` in an R test may not be the double SAS gets from the same text. The hex values in `cases.csv` avoid this, but literal-based tests like `sas_round(1e300, digits = 15)` do not.

## Other findings

### Other SAS functions

| SAS | R | agree | notes |
|---|---|---|---|
| `ROUNDE(x, unit)` | exact decimal, ties to even | 99.90% | fuzzed like `ROUND` but ties go to even: `ROUNDE(1.005, 0.01)` is 1.00 |
| `ROUNDE(x)` | `round(x)` | 97.61% | identical on the grids; fuzzed near halfway, so `ROUNDE(1.4999999999999998)` is 2 and `ROUNDE(0.5000000000000001)` is 0 |
| `ROUNDZ(x, unit)` | exact binary, ties away | 96.85% | no fuzz, but `x / unit` is computed in floating point, so `ROUNDZ(2.675, 0.01)` is 2.68 (2.675 / 0.01 is 267.5 in doubles) |
| `INT`, `FLOOR`, `CEIL` | `trunc()`, `floor()`, `ceiling()` | ~97.1% | fuzz is an **absolute** 1e-12: `FLOOR(1 - 1e-12)` is 1; once the spacing between doubles exceeds 1e-12 (around 1e4) nothing is fuzzed |
| `INTZ`, `FLOORZ`, `CEILZ` | `trunc()`, `floor()`, `ceiling()` | 99.98–100% | the 3 differences are subnormals, which SAS treats as 0: `CEILZ(4.9e-324)` is 0 |
| `FUZZ(x)` | none | | returns the nearest integer when within an absolute 1e-12 |
| `TRUNC(x, len)` | keep the first `len` bytes | 100% of non-missing values | truncates the mantissa (2.675 at length 3 is 2.6748046875); lengths 2 and 9 are invalid on Linux |

For the R options a SAS user might reach for (`ROUND` with unit 0.01 and friends):

| R | agrees with SAS `ROUND` |
|---|---|
| `segue::sas_round()` | 99.79% |
| `janitor::round_half_up()` | 99.08% (fuzzes up to 1.25e-8 units away from halfway, much wider than SAS) |
| `round(x, digits)` | 94.53% |
| `sign(x) * floor(abs(x) / u + 0.5) * u` | 84.56% (also off by ulps on 3,580 grid values) |

### Invalid arguments

SAS sets `_ERROR_` and returns missing for rounding units of 0, -0, negative values, and `constant('small')`. A missing unit returns missing without `_ERROR_`. `ROUNDE(x)`, `ROUNDZ(x)` and `FUZZ(x)` reject ±Inf, while `ROUND(x)` returns them.

### Inputs SAS cannot handle

- **Subnormals from text.** A literal like `1e-310` is a compile error, and `INPUT('1e-310', 32.)` returns missing ("Invalid argument"). SAS can hold subnormals, but only from bit patterns.
- **±Inf.** SAS keeps the IEEE bit patterns; R reads them as `Inf`/`-Inf`. Under `COMPATIBLE` they format as `0.000000E309`; under `STDIEEE` `PUTN()` crashes, so those rows are skipped.
- **NaN.** The IEEE NaN bit pattern becomes an ordinary missing value, and `HEX16.` writes it as blank.
- **Missing values.** `HEX16.` writes the missing symbol (`.`, `A`, `_`), not the bits.
