# Shared setup for the comparison pages.

library(ggplot2)

segue_colors <- c(
  ink = "#18222F",
  soft = "#4A5563",
  faint = "#6B7785",
  rule = "#DDE3E9",
  sas = "#2F3E9E",
  r = "#127A68"
)

theme_segue <- function(base_size = 12) {
  theme_minimal(base_size = base_size, base_family = "") +
    theme(
      text = element_text(color = segue_colors[["ink"]]),
      axis.text = element_text(color = segue_colors[["soft"]]),
      axis.title = element_text(color = segue_colors[["soft"]], size = rel(0.9)),
      panel.grid.minor = element_blank(),
      panel.grid.major = element_line(color = "#EDF0F3", linewidth = 0.4),
      strip.text = element_text(face = "bold", hjust = 0, size = rel(0.95)),
      panel.spacing.x = unit(1.6, "lines"),
      legend.position = "top",
      legend.justification = "left",
      legend.title = element_blank(),
      plot.title.position = "plot",
      plot.margin = margin(8, 12, 8, 8)
    )
}

theme_set(theme_segue())

# An HTML table with right-aligned numbers.
show_table <- function(x, align = NULL, ...) {
  knitr::kable(
    x,
    format = "html",
    align = align,
    table.attr = 'class="table"',
    escape = FALSE,
    ...
  )
}

pct <- function(x, digits = 2) {
  paste0(formatC(x, format = "f", digits = digits), "%")
}

comma <- function(x) {
  formatC(x, format = "d", big.mark = ",")
}
