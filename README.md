# segue-web

A Quarto website that shows SAS users how to write their analyses in R with the [segue](https://github.com/posit-dev/segue) package. Each page in `comparisons/` puts SAS code next to the R code, and reports how closely the results agree.

## Build

The R code runs when the site is built, so you need R with segue installed:

```r
pak::pak("posit-dev/segue")
install.packages(c("dplyr", "tidyr", "ggplot2", "knitr", "haven"))
```

Then, from this folder:

```bash
quarto render
```

Or preview with live reload:

```bash
quarto preview
```

Results are frozen in `_freeze/` (`freeze: auto`), so a page re-runs only when its source changes.

## Data

`data/` holds the SAS results that each page compares against. They come from the private `r-to-sas-comparisons` repository. To refresh them, clone that repository next to this one and run:

```bash
Rscript data-raw/prepare-data.R ../r-to-sas-comparisons
```

## Add a comparison

1. Add the SAS results to `data-raw/prepare-data.R` and run it.
2. Copy one of the pages in `comparisons/`. Fill in the front matter: `sas`, `r`, `agreement`, `agreement-label` and `order` feed the comparison lists.
3. Add the page to the sidebar in `_quarto.yml`.

Put SAS and R code side by side with:

````markdown
::: {.translation}
::: {.pane .sas what="PROC FREQ"}
```sas
proc freq data=trial; ... run;
```
:::

::: {.pane .r what="segue"}
```{r}
bin_prop_test(...)
```
:::
:::
````

## Files

| Path | What it does |
|---|---|
| `_syntax/sas.xml` | SAS syntax highlighting, from [PSIAIMS/CAMIS](https://github.com/PSIAIMS/CAMIS/blob/main/sas_syntax_highlighting.xml) (MIT, Michael Walshe) |
| `segue.theme` | Code colors |
| `_filters/translation.lua` | Builds the side-by-side SAS and R panes |
| `comparisons/_rows.ejs` | Template for the comparison lists |
| `R/setup.R` | Plot theme and table helpers used by every page |
| `styles.scss` | Site theme |
