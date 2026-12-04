# Interactive plotly charts for dashboard.qmd.
#
# Uses the data, colors and labels in R/charts.R. The dashboard is one static
# HTML file with no server, so every selector is a plotly button or dropdown
# that shows or hides traces that are already in the chart.

suppressPackageStartupMessages({
  library(plotly)
})
source(here::here("R", "charts.R"))

plotly_symbols <- c("Target met" = "circle", "Target met, moving away" = "square", "On track" = "triangle-up",
                    "Improving too slowly" = "diamond", "Off track" = "x",
                    "Too few years for a trend" = "circle-open", "No data" = "square-open")
# Trend charts and the flags table: color shows the 2030 status, in the
# status chart's colors.
status_line_colors <- c("Off track" = okabe[["vermillion"]], "Improving too slowly" = okabe[["orange"]],
                        "Target met, moving away" = okabe[["purple"]])

# Source note under the plot area, placed `shift` pixels below the x axis so
# that it stays in place whatever the card height. Long text wraps.
source_note <- function(text, shift = 45, width = 120) {
  list(text = str_replace_all(str_wrap(text, width), "\n", "<br>"),
       xref = "paper", yref = "paper", x = 0, y = 0, yshift = -shift,
       xanchor = "left", yanchor = "top", align = "left", showarrow = FALSE,
       font = list(size = 10, color = "#555555"))
}
# Keep a chart at least `px` pixels wide. In a narrower card, the chart
# scrolls sideways, so the labels do not get squeezed together.
# On a small screen, the chart is `mobile_px` pixels tall (see dashboard.css),
# and `hint` adds a note that the chart scrolls sideways.
min_width <- function(widget, px, mobile_px = NULL, hint = FALSE) {
  inner <- htmltools::div(style = str_glue("min-width: {px}px; height: 100%;"), widget) |>
    htmltools::bindFillRole(container = TRUE, item = TRUE)
  outer <- htmltools::div(
    class = if (!is.null(mobile_px)) "mobile-h",
    style = str_glue("overflow-x: auto; overflow-y: hidden; height: 100%;",
                     if (is.null(mobile_px)) "" else " --mobile-h: {mobile_px}px;"),
    inner) |>
    htmltools::bindFillRole(container = TRUE, item = TRUE)
  if (!hint) return(outer)
  htmltools::tagList(
    htmltools::p(class = "mobile-only", "Swipe sideways to see the whole chart."),
    outer)
}


# Every chart shows the closest point on hover, so the buttons that switch
# between "compare data" and "closest data" are removed.
finish <- function(p) {
  p |> config(displaylogo = FALSE,
              modeBarButtonsToRemove = c("lasso2d", "select2d", "autoScale2d",
                                         "hoverCompareCartesian", "hoverClosestCartesian"))
}

# Buttons that switch between the two trend versions. `version_of` gives the
# version of each trace, or NA for a trace that is always shown.
version_buttons <- function(version_of, y = 1.12) {
  list(list(
    type = "buttons", direction = "right", x = 0, y = y,
    xanchor = "left", yanchor = "bottom", showactive = TRUE,
    buttons = map(version_levels, \(v) list(
      method = "restyle", label = str_glue("Trend: {str_to_lower(v)}"),
      args = list("visible", as.list(is.na(version_of) | version_of == v))
    ))
  ))
}

# ---- tab 1: heatmap of positions -------------------------------------------
widget_heatmap <- function(d) {
  # Column labels are tilted, so they do not overlap when the card is narrow.
  wrap_lab <- \(x) x
  x_lab <- wrap_lab(levels(d$indicators$short))
  y_lab <- rev(d$countries$country)
  cells <- d$latest |>
    mutate(short = factor(wrap_lab(as.character(short)), levels = x_lab),
           country = factor(country, levels = y_lab),
           hover = str_glue("{country}<br>{str_replace_all(short, '<br>', ' ')}: {replace_na(label, 'no data')}",
                            "{if_else(is.na(latest_year), '', str_glue(' ({latest_year})'))}"))
  z <- cells |> select(country, short, position) |>
    pivot_wider(names_from = short, values_from = position) |>
    arrange(country)
  txt <- cells |> transmute(country, short, label = replace_na(label, "")) |>
    pivot_wider(names_from = short, values_from = label) |> arrange(country)
  hov <- cells |> select(country, short, hover) |>
    pivot_wider(names_from = short, values_from = hover) |> arrange(country)
  plot_ly() |>
    add_trace(
      type = "heatmap", x = x_lab, y = as.character(z$country),
      z = as.matrix(z[x_lab]), text = as.matrix(txt[x_lab]),
      hovertext = as.matrix(hov[x_lab]), hoverinfo = "text",
      texttemplate = "%{text}", textfont = list(size = 10),
      colorscale = "Viridis", zmin = 0, zmax = 1, xgap = 2, ygap = 2,
      colorbar = list(title = list(text = "Position", side = "left"), tickvals = c(0, 0.5, 1),
                      ticktext = c("Worst", "Middle", "Best"), orientation = "h",
                      x = 0.5, xanchor = "center", y = -0.01, yanchor = "top",
                      len = 0.6, thickness = 12)
    ) |>
    layout(
      xaxis = list(side = "top", tickangle = 40, title = "", fixedrange = TRUE,
                   tickfont = list(size = 10), categoryorder = "array", categoryarray = x_lab),
      yaxis = list(title = "", fixedrange = TRUE, categoryorder = "array", categoryarray = y_lab),
      plot_bgcolor = "#EBEBEB",
      margin = list(t = 110, b = 100, r = 20),
      annotations = list(source_note(str_glue(
        "{d$source_text} Color: position between the worst (0) and best (1) latest value in the region. Grey cells have no data. ",
        "The latest year differs by country and indicator. ", rules_note(d, cap_for = " for the color")), shift = 45))
    ) |>
    finish()
}

# ---- tab 1: status against the 2030 targets --------------------------------
widget_status <- function(d) {
  wrap_lab <- \(x) str_replace_all(str_wrap(x, 11), "\n", "<br>")
  x_lab <- d$indicators |> filter(!is.na(target)) |> pull(short) |> as.character() |> wrap_lab()
  y_lab <- rev(d$countries$country)
  pts <- d$analysis |>
    filter(!is.na(target)) |>
    left_join(select(d$indicators, indicator_code, short), by = "indicator_code") |>
    mutate(short = wrap_lab(as.character(short)),
           status = factor(status, levels = status_levels),
           # Leave out a line that has no value, e.g., no projection when
           # there are too few years for a trend.
           latest_txt = if_else(is.na(latest_value), "",
                                str_glue("<br>Latest: {fmt_value(latest_value, unit)} ({latest_year})")),
           proj_txt = if_else(is.na(projected_2030), "",
                              str_glue("<br>Projected {d$cfg$analysis$projection_year}: ",
                                       "{fmt_value(projected_2030, unit, precise = TRUE)}")),
           hover = str_glue("{country}<br>{short}: {status}{latest_txt}{proj_txt}"))
  groups <- pts |> distinct(trend_version, status) |> arrange(trend_version, status)

  p <- plot_ly()
  for (i in seq_len(nrow(groups))) {
    g <- groups[i, ]
    s <- filter(pts, trend_version == g$trend_version, status == g$status)
    p <- p |> add_trace(
      type = "scatter", mode = "markers", x = as.character(s$short), y = s$country,
      name = as.character(g$status), legendgroup = as.character(g$status),
      visible = g$trend_version == default_version,
      text = s$hover, hoverinfo = "text",
      marker = list(size = 13, color = status_colors[[as.character(g$status)]],
                    symbol = plotly_symbols[[as.character(g$status)]],
                    line = list(width = 2, color = status_colors[[as.character(g$status)]]))
    )
  }
  p |>
    layout(
      xaxis = list(title = "", side = "top", tickangle = 0, tickfont = list(size = 10),
                   categoryorder = "array", categoryarray = x_lab, fixedrange = TRUE),
      yaxis = list(title = "", categoryorder = "array", categoryarray = y_lab, fixedrange = TRUE),
      legend = list(orientation = "h", x = 0, xanchor = "left", yref = "container",
                    y = 0.01, yanchor = "bottom"),
      updatemenus = version_buttons(as.character(groups$trend_version), y = 1.13),
      margin = list(t = 90, b = 130),
      annotations = list(source_note(str_glue(
        "{d$source_text} On track: the straight line trend reaches the target by 2030. ",
        "Improving too slowly: improving, but the line misses the target. Off track: not improving."), shift = 10, width = 70))
    ) |>
    finish() |>
    # In a narrow chart the legend wraps to more rows, so it needs more room.
    on_narrow(520, narrow = list(margin.b = 290), wide = list(margin.b = 130))
}

# Change the layout when the chart is narrower than `px`, e.g., on a phone,
# and change it back when it is wider. A chart in a hidden tab has width 0,
# so it waits until it is shown.
on_narrow <- function(p, px, narrow, wide) {
  htmlwidgets::onRender(p, str_glue("
    function(el) {{
      var narrow = {jsonlite::toJSON(narrow, auto_unbox = TRUE)};
      var wide = {jsonlite::toJSON(wide, auto_unbox = TRUE)};
      var state = null;
      function adjust() {{
        var w = el.clientWidth;
        if (!w) return;
        var isNarrow = w < {px};
        if (isNarrow === state) return;
        state = isNarrow;
        Plotly.relayout(el, isNarrow ? narrow : wide);
      }}
      new ResizeObserver(adjust).observe(el);
      adjust();
    }}"))
}

# ---- tab 3: trend and projection for one indicator -------------------------
widget_trend <- function(d, code) {
  ind <- d$indicators |> filter(indicator_code == code)
  obs <- d$clean |> filter(indicator_code == code, !is.na(value))
  seg <- projection_segments(d) |> filter(indicator_code == code)
  flags <- d$risk_flags |> filter(indicator_code == code) |>
    select(trend_version, country, flag)
  acc <- if_else(ind$unit == "ratio", ".2f", ".1f")
  py <- d$cfg$analysis$projection_year
  # Hover text for a country's projected value, in one or both trend versions.
  proj_hover <- \(cn, versions = version_levels) {
    pv <- seg |> filter(country == cn, trend_version %in% versions) |>
      arrange(match(trend_version, versions))
    if (!ind$analyze_trend || nrow(pv) == 0) return("")
    parts <- if (length(versions) == 1) fmt_value(pv$yend, ind$unit, precise = TRUE) else
      str_glue("{fmt_value(pv$yend, ind$unit, precise = TRUE)} ({str_to_lower(pv$trend_version)})")
    str_glue("<br>Projection for {py}: {str_flatten(parts, ', ')}")
  }

  covid_text <- str_flatten(covid_years, " and ")
  p <- plot_ly()
  version_of <- character(0)

  # Every country in grey. With a trend, one copy per trend version, so that
  # the hover shows the projection of the version on screen.
  grey_versions <- if (ind$analyze_trend) version_levels else NA_character_
  for (v in grey_versions) {
    for (cn in d$countries$country) {
      o <- filter(obs, country == cn)
      if (nrow(o) == 0) next
      p <- p |> add_trace(
        type = "scatter", mode = "lines", x = o$year, y = o$value, name = cn, meta = cn,
        line = list(color = "#BDBDBD", width = 1.2), showlegend = FALSE,
        visible = is.na(v) || v == default_version,
        hovertemplate = str_glue("{cn}<br>%{{x}}: %{{y:{acc}}}",
                                 "{if (is.na(v)) '' else proj_hover(cn, v)}<extra></extra>")
      )
      version_of <- c(version_of, v)
    }
  }

  # Per trend version: line color shows the 2030 status.
  if (ind$analyze_trend) {
    an <- d$analysis |> filter(indicator_code == code)
    for (v in version_levels) {
      av <- filter(an, trend_version == v)
      shown <- character(0)
      add_once <- \(key) { first <- !(key %in% shown); shown <<- c(shown, key); first }

      # 2030 status as line color. In the version without the COVID years,
      # the line is grey from the last year before them to the first year
      # after them, because the trend does not use those years.
      skip_covid <- v != "All years"
      for (i in which(av$status %in% names(status_line_colors))) {
        a <- av[i, ]
        o <- filter(obs, country == a$country)
        y_used <- if (skip_covid) if_else(o$year %in% covid_years, NA_real_, o$value) else o$value
        p <- p |> add_trace(
          type = "scatter", mode = "lines", x = o$year, y = y_used,
          name = str_glue("2030: {str_to_lower(a$status)}"), meta = a$country,
          legendgroup = str_glue("{v}-{a$status}"), showlegend = add_once(a$status),
          visible = v == default_version,
          line = list(color = status_line_colors[[a$status]], width = 2.5),
          hovertemplate = str_glue("{a$country} ({str_to_lower(a$status)})<br>%{{x}}: %{{y:{acc}}}",
                                   "{proj_hover(a$country, v)}<extra></extra>")
        )
        version_of <- c(version_of, v)
        if (!skip_covid) next
        before <- o$year[o$year < min(covid_years)]
        after <- o$year[o$year > max(covid_years)]
        window <- c(if (length(before)) max(before), covid_years,
                    if (length(after)) min(after))
        g <- filter(o, year %in% window)
        if (!any(g$year %in% covid_years)) next
        p <- p |> add_trace(
          type = "scatter", mode = "lines", x = g$year, y = g$value,
          name = str_glue("{covid_text}: not used in this trend"), meta = a$country,
          legendgroup = str_glue("{v}-covid"), showlegend = add_once("covid"),
          visible = v == default_version,
          line = list(color = "#BDBDBD", width = 2.5),
          hovertemplate = str_glue("{a$country}<br>%{{x}}: %{{y:{acc}}}<br>",
                                   "{covid_text} are not used in this trend<extra></extra>")
        )
        version_of <- c(version_of, v)
      }

      # Projections, in the status color where there is one.
      sv <- filter(seg, trend_version == v) |>
        left_join(select(av, country, status), by = "country")
      legend_row <- coalesce(which(!sv$status %in% names(status_line_colors))[1], 1L)
      for (i in seq_len(nrow(sv))) {
        s <- sv[i, ]
        p <- p |> add_trace(
          type = "scatter", mode = "lines", x = c(s$x, s$xend), y = c(s$y, s$yend),
          name = "Linear projection", meta = s$country, legendgroup = str_glue("{v}-proj"),
          showlegend = i == legend_row, visible = v == default_version,
          line = list(dash = "dash", width = 1.3,
                      color = if (s$status %in% names(status_line_colors)) status_line_colors[[s$status]] else "#7F7F7F"),
          # The country's line already shows the projection on hover. The start
          # of a projection can sit on another country's marker, so skip it.
          hoverinfo = "skip"
        )
        version_of <- c(version_of, v)
      }
    }
  }

  shapes <- list(list(type = "rect", xref = "x", yref = "paper",
                      x0 = min(covid_years) - 0.5, x1 = max(covid_years) + 0.5,
                      y0 = 0, y1 = 1, fillcolor = "#EEEEEE", line = list(width = 0), layer = "below"))
  if (!is.na(ind$band_low)) {
    shapes <- c(shapes, list(list(type = "rect", xref = "paper", yref = "y", x0 = 0, x1 = 1,
                                  y0 = ind$band_low, y1 = ind$band_high,
                                  fillcolor = okabe[["green"]], opacity = 0.15,
                                  line = list(width = 0), layer = "below")))
  }
  if (!is.na(ind$target) && is.na(ind$band_low)) {
    # Values on this side of the target meet it.
    vals <- c(obs$value, seg$y, seg$yend, ind$target)
    shapes <- c(shapes, list(list(type = "rect", xref = "paper", yref = "y", x0 = 0, x1 = 1,
                                  y0 = if (ind$better == "higher") ind$target else min(0, vals),
                                  y1 = if (ind$better == "higher") max(vals) * 1.02 else ind$target,
                                  fillcolor = okabe[["green"]], opacity = 0.12,
                                  line = list(width = 0), layer = "below")))
  }
  if (!is.na(ind$target)) {
    shapes <- c(shapes, list(list(type = "line", xref = "paper", yref = "y", x0 = 0, x1 = 1,
                                  y0 = ind$target, y1 = ind$target,
                                  line = list(color = okabe[["green"]], width = 2))))
  }
  if (!ind$analyze_trend) {
    shapes <- c(shapes, list(list(type = "line", xref = "paper", yref = "y", x0 = 0, x1 = 1,
                                  y0 = 0, y1 = 0, line = list(color = "#888888", width = 1))))
  }

  note <- if (ind$analyze_trend) {
    str_glue("{d$source_text} Grey band: {str_flatten(covid_years, ' and ')}. ",
             if (!is.na(ind$target)) "Green line: 2030 target of {ind$target}. Green area: values that meet the target. " else "",
             if (!is.na(ind$target)) "Purple: the latest value meets the target, but the dashed line does not in {d$cfg$analysis$projection_year}. " else "",
             "Dashed lines: straight line projection to {d$cfg$analysis$projection_year}, from the last value, ",
             "with recent years weighted more. It assumes the recent trend continues and is not a forecast.")
  } else {
    str_glue("{d$source_text} A growth rate already measures change, so there is no trend, projection or risk flag.")
  }

  p <- p |>
    layout(
      # A tick for every year. Plotly tilts the labels when the chart is narrow.
      xaxis = list(title = "", range = c(d$cfg$period$start_year - 0.5, d$cfg$analysis$projection_year + 0.5),
                   dtick = 1),
      yaxis = list(title = ind$unit),
      shapes = shapes,
      # Legend under the plot, so that it does not run under the version buttons.
      legend = list(orientation = "h", x = 0, xanchor = "left", y = -0.08, yanchor = "top"),
      margin = list(t = 50, b = 150),
      hovermode = "closest"
    )
  # The target, or that there is none, at the top right of every chart.
  target_label <- if (is.na(ind$target)) {
    if (ind$analyze_trend) "<b>No 2030 target</b>, so no status or risk flag" else "<b>No 2030 target</b> and no trend"
  } else {
    str_glue("<b>2030 target:</b> {target_text(ind$target, ind$better, ind$unit, ind$band_low, ind$band_high)}")
  }
  p <- p |> layout(annotations = list(
    source_note(note, shift = 75),
    list(text = target_label, xref = "paper", yref = "paper", x = 1, y = 1.02,
         xanchor = "right", yanchor = "bottom", showarrow = FALSE,
         font = list(size = 13, color = if (is.na(ind$target)) "#555555" else okabe[["green"]]))
  ))
  if (ind$analyze_trend) {
    p <- p |> layout(updatemenus = version_buttons(version_of, y = 1.02))
  }
  finish(p) |> highlight_on_hover() |> narrow_trend_layout()
}

# On a narrow chart, e.g., on a phone: a tick every 5 years, shorter version
# buttons, the target label above the buttons instead of beside them, and a
# source note in shorter lines.
# A chart in a hidden tab has width 0, so it waits until it is shown.
narrow_trend_layout <- function(p) {
  htmlwidgets::onRender(p, "
    function(el) {
      var wide = null;
      var menus = el.layout.updatemenus;
      var labels = menus && menus.length ? menus[0].buttons.map(function(b) { return b.label; }) : [];
      var note = el.layout.annotations[0].text;
      // Break the note into lines of at most n characters.
      function wrap(text, n) {
        var words = text.replace(/<br>/g, ' ').split(' '), lines = [''];
        words.forEach(function(w) {
          var last = lines[lines.length - 1];
          if (last && (last + ' ' + w).length > n) lines.push(w);
          else lines[lines.length - 1] = last ? last + ' ' + w : w;
        });
        return lines.join('<br>');
      }
      function adjust() {
        var w = el.clientWidth;
        if (!w) return;
        var isWide = w >= 600;
        if (isWide === wide) return;
        wide = isWide;
        var upd = {
          'xaxis.dtick': isWide ? 1 : 5,
          'margin.t': isWide ? 50 : 90,
          'margin.b': isWide ? 150 : 300,
          'annotations[0].text': isWide ? note : wrap(note, 48),
          'annotations[0].yshift': isWide ? -75 : -115,
          'annotations[1].yshift': isWide ? 0 : 34,
          'annotations[1].font.size': isWide ? 13 : 11
        };
        labels.forEach(function(lab, i) {
          upd['updatemenus[0].buttons[' + i + '].label'] = isWide ? lab : lab.replace(/^Trend: /, '');
        });
        if (labels.length) upd['updatemenus[0].font.size'] = isWide ? 12 : 10;
        Plotly.relayout(el, upd);
      }
      new ResizeObserver(adjust).observe(el);
      adjust();
    }")
}

# While the cursor is on a line, show that country's lines at full strength
# and fade every other country. Each trace names its country in `meta`.
highlight_on_hover <- function(p) {
  htmlwidgets::onRender(p, "
    function(el) {
      var base = null;
      // plotly can repeat `meta` for every point, so take the first value.
      var who = function(m) { return Array.isArray(m) ? m[0] : m; };
      el.on('plotly_hover', function(ev) {
        var cn = who(ev.points[0].data.meta);
        if (!cn) return;
        if (!base) base = el.data.map(function(t) {
          return {c: t.line ? t.line.color : null, w: t.line ? t.line.width : null};
        });
        var op = [], col = [], wid = [];
        el.data.forEach(function(t, i) {
          // Grey lines and grey projections of the hovered country turn dark.
          var hit = who(t.meta) === cn, grey = base[i].c === '#BDBDBD' || base[i].c === '#7F7F7F';
          var proj = t.line && t.line.dash === 'dash';
          op.push(hit ? 1 : 0.15);
          col.push(hit && grey ? '#333333' : base[i].c);
          wid.push(hit ? (proj ? 2.2 : (grey ? 2.2 : base[i].w)) : base[i].w);
        });
        Plotly.restyle(el, {'opacity': op, 'line.color': col, 'line.width': wid});
      });
      el.on('plotly_unhover', function() {
        if (!base) return;
        Plotly.restyle(el, {
          'opacity': el.data.map(function() { return 1; }),
          'line.color': base.map(function(b) { return b.c; }),
          'line.width': base.map(function(b) { return b.w; })
        });
      });
    }")
}

# ---- tab 2: country profile with a dropdown --------------------------------
widget_profile <- function(d) {
  med <- regional_median_by_year(d)
  ind <- d$indicators
  countries <- d$countries$country
  first_country <- countries[1]
  # Each country's legend entry comes from the first panel where it has data.
  legend_panel <- d$clean |>
    filter(!is.na(value)) |>
    mutate(panel = match(indicator_code, ind$indicator_code)) |>
    summarise(panel = min(panel), .by = country)

  # Every panel gets its own pair of axes, placed by hand. Nesting plotly
  # subplots renumbers the axes in text order (y, y10, y2, ...), which put
  # each indicator's data under another indicator's title.
  n_cols <- 5
  gap_x <- 0.04
  col_w <- (1 - gap_x * (n_cols - 1)) / n_cols
  row_dom <- list(c(0.75, 0.95), c(0.46, 0.66))
  ax_id <- \(i) if (i == 1) "" else as.character(i)

  p <- plot_ly()
  axes <- list()
  titles <- list()
  for (i in seq_len(nrow(ind))) {
    code <- ind$indicator_code[i]
    acc <- if_else(ind$unit[i] == "ratio", ".2f", ".1f")
    xa <- paste0("x", ax_id(i))
    ya <- paste0("y", ax_id(i))
    col <- (i - 1) %% n_cols
    x_dom <- col * (col_w + gap_x) + c(0, col_w)
    y_dom <- row_dom[[(i - 1) %/% n_cols + 1]]
    m <- filter(med, indicator_code == code)
    p <- p |>
      add_trace(type = "scatter", mode = "lines", x = m$year, y = m$median,
                xaxis = xa, yaxis = ya,
                name = "Regional median", legendgroup = "median", showlegend = i == 1,
                line = list(color = "#7F7F7F", dash = "dash", width = 1.5),
                hovertemplate = str_glue("Regional median<br>{ind$short[i]}, %{{x}}: %{{y:{acc}}}<extra></extra>"))
    for (cn in countries) {
      o <- d$clean |> filter(indicator_code == code, country == cn, !is.na(value))
      p <- p |> add_trace(
        type = "scatter", mode = "lines+markers", x = o$year, y = o$value,
        xaxis = xa, yaxis = ya,
        name = cn, legendgroup = cn, visible = cn == first_country,
        showlegend = i == legend_panel$panel[legend_panel$country == cn],
        line = list(color = okabe[["blue"]], width = 2.2),
        marker = list(color = okabe[["blue"]], size = 4),
        hovertemplate = str_glue("{cn}<br>{ind$short[i]}, %{{x}}: %{{y:{acc}}}<extra></extra>")
      )
    }
    axes[[paste0("xaxis", ax_id(i))]] <- list(
      domain = x_dom, anchor = ya, tickfont = list(size = 9),
      tickvals = year_breaks(d$cfg$period$start_year, d$cfg$period$end_year),
      range = c(d$cfg$period$start_year - 0.5, d$cfg$period$end_year + 0.5))
    axes[[paste0("yaxis", ax_id(i))]] <- list(domain = y_dom, anchor = xa, tickfont = list(size = 9))
    titles <- c(titles, list(list(
      text = str_glue("<b>{ind$short[i]}</b><br>{ind$unit[i]}"),
      x = x_dom[1], y = y_dom[2], xref = "paper", yref = "paper", yshift = 4,
      xanchor = "left", yanchor = "bottom", showarrow = FALSE,
      align = "left", font = list(size = 10))))
  }

  # Dot plot below the small charts, on the next pair of axes. Both the
  # country and the regional average show the value and the position on hover.
  k <- ax_id(nrow(ind) + 1)
  xa <- paste0("x", k)
  ya <- paste0("y", k)
  y_lab <- rev(levels(ind$short))
  pos <- d$latest |> mutate(short = as.character(short))
  avg <- pos |>
    summarise(position = mean(position, na.rm = TRUE),
              value = mean(latest_value, na.rm = TRUE),
              n = sum(!is.na(latest_value)), unit = first(unit), .by = short) |>
    mutate(hover = str_glue("Regional average, {short}<br>",
                            "Average of the latest values: {fmt_value(value, unit)} ({n} countries)<br>",
                            "Average position: {sprintf('%.2f', position)} (0 = worst, 1 = best)"))
  p <- p |>
    add_trace(type = "scatter", mode = "markers", x = avg$position, y = avg$short,
              xaxis = xa, yaxis = ya,
              name = "Regional average", legendgroup = "avg",
              marker = list(color = "#7F7F7F", symbol = "diamond", size = 11),
              text = avg$hover, hoverinfo = "text")
  for (cn in countries) {
    o <- filter(pos, country == cn, !is.na(position))
    p <- p |> add_trace(
      type = "scatter", mode = "markers", x = o$position, y = o$short,
      xaxis = xa, yaxis = ya,
      name = cn, legendgroup = cn, showlegend = FALSE, visible = cn == first_country,
      text = str_glue("{cn}, {o$short}<br>Latest value: {o$label} ({o$latest_year})<br>",
                      "Position: {sprintf('%.2f', o$position)} (0 = worst, 1 = best)"),
      hoverinfo = "text",
      marker = list(color = okabe[["blue"]], symbol = "circle", size = 12)
    )
  }
  axes[[paste0("xaxis", k)]] <- list(
    domain = c(0, 1), anchor = ya, range = c(-0.05, 1.05), tickvals = c(0, 0.5, 1),
    ticktext = c("Worst in region", "Middle", "Best in region"),
    title = list(text = "Position of the latest value in the region", font = list(size = 11)))
  axes[[paste0("yaxis", k)]] <- list(
    domain = c(0, 0.33), anchor = xa, categoryorder = "array", categoryarray = y_lab,
    tickfont = list(size = 10))

  fig <- do.call(layout, c(list(p), axes)) |>
    plotly_build()

  # Dropdown: show one country's traces at a time.
  trace_names <- map_chr(fig$x$data, \(t) t$name %||% "")
  missing_by_country <- d$latest |>
    filter(is.na(position)) |>
    count(country, name = "n_missing")
  label_for <- \(cn) {
    n <- missing_by_country$n_missing[missing_by_country$country == cn]
    if (length(n) == 0) cn else str_glue("{cn} (no data for {n} {if (n == 1) 'indicator' else 'indicators'})")
  }
  buttons <- map(countries, \(cn) list(
    method = "restyle", label = label_for(cn),
    args = list("visible", as.list(trace_names %in% c(cn, "Regional median", "Regional average")))
  ))

  fig |>
    layout(
      updatemenus = list(list(type = "dropdown", x = 0, y = 1.07, xanchor = "left",
                              yanchor = "bottom", buttons = buttons, active = 0)),
      legend = list(orientation = "h", x = 1, xanchor = "right", y = 1.07, yanchor = "bottom"),
      margin = list(t = 80, b = 110, l = 140),
      annotations = c(titles, list(source_note(str_glue(
        "{d$source_text} Top: reported values and the regional median of the countries with a value in each year. ",
        "Bottom: position between the worst (0) and best (1) latest value. ", rules_note(d, cap_for = " for the position")),
        shift = 55, width = 160)))
    ) |>
    finish()
}

# ---- tab 3: risk flags table ------------------------------------------------
# One row per country and indicator that is off track, improving too slowly
# or moving away from a met target in either trend version. Each version has
# one column with the 2030 status, in the colors of the trend charts. Hovering
# a cell shows why. A check box limits the rows to the indicator in the
# selected trend tab.
flag_table <- function(d) {
  why <- d$risk_flags |> select(trend_version, country, indicator_code, flag, detail)
  why_of <- \(v, cn, code, f) {
    w <- why$detail[why$trend_version == v & why$country == cn & why$indicator_code == code & why$flag == f]
    if (length(w) == 0) NA_character_ else w[1]
  }
  an <- d$analysis |>
    filter(as.character(indicator_code) %in% d$indicators$indicator_code[d$indicators$analyze_trend]) |>
    left_join(select(d$indicators, indicator_code, short), by = "indicator_code") |>
    mutate(short = as.character(short), trend_version = as.character(trend_version))
  keep <- an |>
    filter(status %in% names(status_line_colors)) |>
    distinct(country, indicator_code)
  rows <- an |> semi_join(keep, by = c("country", "indicator_code")) |>
    arrange(match(short, levels(d$indicators$short)), country)

  status_cell <- \(a) {
    st <- coalesce(a$status, "No target")
    style <- if (st %in% names(status_line_colors)) {
      str_glue("background-color: {status_line_colors[[st]]}2E; border-left: 4px solid {status_line_colors[[st]]};")
    } else "color: #777777;"
    moving <- if (st == "Target met, moving away") str_glue(
      "The latest value meets the target, but the straight line is at ",
      "{fmt_value(a$projected_2030, a$unit, precise = TRUE)} in {d$cfg$analysis$projection_year}.") else NA_character_
    htmltools::tags$td(st, style = style,
                       title = coalesce(why_of(a$trend_version, a$country, a$indicator_code, st), moving, st))
  }
  body <- rows |>
    group_by(country, indicator_code) |>
    group_map(\(g, k) {
      cells <- map(version_levels, \(v) {
        a <- g |> filter(trend_version == v) |> mutate(country = k$country, indicator_code = k$indicator_code)
        status_cell(a)
      })
      htmltools::tags$tr(`data-indicator` = g$short[1],
                         htmltools::tags$td(k$country), htmltools::tags$td(g$short[1]), !!!cells)
    })
  order_idx <- rows |> distinct(country, indicator_code) |> group_by(country, indicator_code) |>
    group_keys() |> mutate(i = row_number()) |>
    left_join(distinct(rows, country, indicator_code, short), by = c("country", "indicator_code")) |>
    arrange(match(short, levels(d$indicators$short)), country) |> pull(i)
  body <- body[order_idx]

  names_js <- jsonlite::toJSON(levels(d$indicators$short))
  htmltools::tagList(
    htmltools::tags$label(
      style = "font-size: 0.9rem; margin-bottom: 0.5rem; display: block;",
      htmltools::tags$input(type = "checkbox", id = "flags-only-tab", checked = NA),
      " Show only the indicator in the selected tab above"),
    htmltools::tags$table(
      id = "flag-table", class = "table table-sm",
      htmltools::tags$thead(
        htmltools::tags$tr(
          htmltools::tags$th("Country", rowspan = 2), htmltools::tags$th("Indicator", rowspan = 2),
          htmltools::tags$th("2030 status", colspan = length(version_levels),
                             style = "text-align: center;")),
        htmltools::tags$tr(!!!map(version_levels, \(v) htmltools::tags$th(str_glue("Trend: {str_to_lower(v)}"))))),
      htmltools::tags$tbody(!!!body)),
    htmltools::tags$p(id = "flags-none", style = "display: none; color: #555555;",
                      "No country is off track, improving too slowly or moving away from the target on this indicator."),
    htmltools::tags$script(htmltools::HTML(str_glue("
      (function() {{
        var names = {names_js};
        var current = null;
        function apply() {{
          var only = document.getElementById('flags-only-tab').checked, shown = 0;
          document.querySelectorAll('#flag-table tbody tr').forEach(function(r) {{
            var show = !only || !current || r.dataset.indicator === current;
            r.style.display = show ? '' : 'none';
            if (show) shown++;
          }});
          document.getElementById('flags-none').style.display = shown ? 'none' : '';
          document.getElementById('flag-table').style.display = shown ? '' : 'none';
        }}
        function fromTab(link) {{
          var t = link.textContent.trim();
          if (names.indexOf(t) >= 0) {{ current = t; apply(); }}
        }}
        document.addEventListener('shown.bs.tab', function(e) {{ fromTab(e.target); }});
        document.addEventListener('DOMContentLoaded', function() {{
          document.getElementById('flags-only-tab').addEventListener('change', apply);
          document.querySelectorAll('.nav-link.active').forEach(fromTab);
          apply();
        }});
      }})();")))
  )
}
