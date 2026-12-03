# segue-web

A Quarto website that shows SAS users how to write their analyses in R with the [segue](https://github.com/posit-dev/segue) package. Each page in `comparisons/` puts SAS code next to the R code, and reports how closely the results agree.

## Build

The R code runs when the site is built, so you need R with segue installed:

```r
pak::pak("posit-dev/segue")
install.packages(c("tidyverse", "gt", "scales", "cli", "knitr", "rmarkdown", "modeldata", "haven", "downlit", "xml2"))
```

Then, from this folder:

```bash
quarto render
```

Or preview with live reload:

```bash
quarto preview
```

Locally, results are cached in `_freeze/` (`freeze: auto`), so a page re-runs only when its source changes. `_freeze/` is not committed: the GitHub Actions workflow in `.github/workflows/quarto-site.yaml` runs all the code on each push to `main` and publishes the site to the `gh-pages` branch.

## Data

`data/` holds the SAS results that each page compares against. They come from the private `r-to-sas-comparisons` repository. To refresh them, clone that repository next to this one and run:

```bash
Rscript data-raw/prepare-data.R ../r-to-sas-comparisons
```

## Reference pages

The pages in `reference/` are written by [pkgsite](https://edgararuiz.github.io/pkgsite/) from segue's `.Rd` help files. Don't edit them by hand. The GitHub Actions workflow rebuilds them from the latest segue on every publish, so you only need to rebuild them locally to preview changes.

```r
install.packages("pkgsite")
```

Then, from this folder:

```bash
Rscript _pkgsite/build.R
```

The script clones `posit-dev/segue` into `_packages/segue` (or pulls it if it is already there), deletes `reference/`, and writes a fresh `.qmd` file for each exported function plus `reference/index.qmd`. To build from a local checkout of segue instead, pass its path:

```bash
Rscript _pkgsite/build.R ../segue
```

Then render the site. The examples in each page run during the render, so segue must be installed.

To do the same thing by hand in R, from this folder:

```r
pkgsite::write_reference(
  pkg = "../segue",        # path to the segue package source
  quarto_file_path = ".",  # read the pkgsite settings from this _quarto.yml
  examples = TRUE          # run the examples when the page renders
)
```

`build.R` also tidies the descriptions in `reference/index.qmd` so they can be styled; without that step the index still works but looks plainer.

What controls the output:

| Setting | Where |
|---|---|
| Page layout, source link, and the hidden `library(segue)` that the examples need | `_pkgsite/_reference.qmd` |
| Index page title and layout | `_pkgsite/_index.qmd` |
| Sections and order in the index | `pkgsite > reference > index > contents` in `_quarto.yml` |
| Sidebar on the reference pages | `website > sidebar` (`id: reference`) in `_quarto.yml` |

When segue gains a new exported function, add its `.qmd` file to a section under `contents` and to the reference sidebar. Functions marked `@keywords internal` are skipped.

## Links to function documentation

After each render, `_post-render.R` runs [downlit](https://downlit.r-lib.org/) on the new HTML files. It turns R function names in code blocks and inline code, such as `sas_round()`, into links:

- segue functions link to this site's `reference/` pages, with paths relative to each page, so the links work on Posit Connect and in a local preview.
- Functions from other packages link to their published documentation, for example `round()` to rdrr.io and `haven::read_sas()` to the haven site. Finding those links needs an internet connection during the render.
- SAS code is not changed.
- Links to segue functions that have no reference page, such as `exact_binom_test_sas()` (marked `@keywords internal`), are removed and the text is kept.

Quarto runs the script for you because of `post-render` in `_quarto.yml`. It needs downlit (`install.packages("downlit")`); without it, the script prints a message and the site is left without links. To add the links to an existing `_site` folder by hand, from this folder:

```bash
Rscript _post-render.R
```

When Quarto lists no new files, the script processes every HTML file in `_site`.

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
| `_post-render.R` | Adds downlit links to the rendered pages |
| `_pkgsite/` | Templates and build script for the reference pages |
| `R/setup.R` | Plot theme and table helpers used by every page |
| `styles.scss` | Site theme |
