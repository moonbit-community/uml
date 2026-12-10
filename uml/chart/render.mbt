///|
const CHART_FONT : String = "sans-serif"

///|
const CHART_FONT_SIZE : Int32 = 14

///|
const FRAME_MARGIN : Double = 10.0

///|
const MARGIN : Double = 20.0

///|
const AXIS_SPACE : Double = 40.0

///|
const TITLE_SPACE : Double = 30.0

///|
const TICK_SIZE : Double = 5.0

///|
const AXIS_INTERVALS : Int32 = 5

///|
const PLOT_HEIGHT : Double = 300.0

///|
const PLOT_MIN_WIDTH : Double = 400.0

///|
const CATEGORY_WIDTH : Double = 60.0

///|
const LEGEND_MARGIN : Double = 10.0

///|
const LEGEND_SYMBOL : Double = 12.0

///|
const LEGEND_LABEL_SPACE : Double = 5.0

///|
const LEGEND_ITEM_SPACE : Double = 15.0

///|
const AXIS_STROKE : String = "0.5"

///|
const LINE_STROKE : String = "2"

///|
priv struct Plot {
  left : Double
  top : Double
  width : Double
  band : Double
  range : AxisRange
  secondary_range : AxisRange?
  x_range : AxisRange?
  categories : Array[String]
}

///|
fn Plot::y(self : Plot, value : Double, secondary~ : Bool = false) -> Double {
  let range = if secondary {
    self.secondary_range.unwrap_or(self.range)
  } else {
    self.range
  }
  self.top + PLOT_HEIGHT * (1.0 - range.fraction(value))
}

///|
fn Plot::center(self : Plot, index : Int32) -> Double {
  self.left + (index.to_double() + 0.5) * self.band
}

///|
fn Plot::sample_x(self : Plot, series : Series, index : Int32) -> Double {
  if self.x_range is Some(range) {
    let fraction = if series.x_values is Some(xs) {
      range.fraction(xs[index])
    } else if self.categories.length() <= 1 {
      0.5
    } else {
      index.to_double() / (self.categories.length() - 1).to_double()
    }
    self.left + fraction * self.width
  } else {
    self.center(index)
  }
}

///|
fn Plot::sample_label(self : Plot, series : Series, index : Int32) -> String {
  if series.x_values is Some(xs) {
    xs[index].to_string()
  } else if self.x_range is Some(range) {
    let fraction = if self.categories.length() <= 1 {
      0.5
    } else {
      index.to_double() / (self.categories.length() - 1).to_double()
    }
    range.at(fraction).to_string()
  } else {
    self.categories[index]
  }
}

///|
fn stroke(
  writer : @svg.XmlWriter,
  class_name : String,
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  ink : String,
  width : String,
) -> Unit {
  writer.empty("line", attributes=[
    ("class", class_name),
    ("x1", x1.to_string()),
    ("x2", x2.to_string()),
    ("y1", y1.to_string()),
    ("y2", y2.to_string()),
    ("stroke", ink),
    ("stroke-width", width),
  ])
}

///|
fn text(
  writer : @svg.XmlWriter,
  value : String,
  x : Double,
  y : Double,
  anchor : String,
  ink : String,
) -> Unit {
  writer.text("text", value, attributes=[
    ("x", x.to_string()),
    ("y", y.to_string()),
    ("text-anchor", anchor),
    ("fill", ink),
    ("xml:space", "preserve"),
  ])
}

///|
fn tick_label(value : Double) -> String {
  let abs = value.abs()
  if abs >= 1_000_000_000.0 || (abs > 0.0 && abs < 0.01) {
    return value.to_string()
  }
  let scaled = (abs * 100.0).round().to_int64()
  let whole = scaled / 100L
  let fraction = scaled % 100L
  let sign = if value < 0.0 && scaled > 0L { "-" } else { "" }
  if fraction == 0L {
    "\{sign}\{whole}"
  } else if fraction < 10L {
    "\{sign}\{whole}.0\{fraction}"
  } else {
    "\{sign}\{whole}.\{fraction}"
  }
}

///|
fn draw_y_axis(
  writer : @svg.XmlWriter,
  plot : Plot,
  axis : ValueAxis,
  range : AxisRange,
  x : Double,
  font : @metrics.FontMetrics,
  scheme : @style.ColorScheme,
  secondary~ : Bool,
) -> Unit {
  let bottom = plot.top + PLOT_HEIGHT
  let direction = if secondary { 1.0 } else { -1.0 }
  let ascent = font.ascent.to_double()
  writer.open("g", attributes=[
    (
      "class",
      if secondary {
        "chart-secondary-axis"
      } else {
        "chart-primary-axis"
      },
    ),
  ])
  stroke(writer, "chart-axis", x, plot.top, x, bottom, scheme.line, AXIS_STROKE)
  for i in 0..<=AXIS_INTERVALS {
    let f = i.to_double() / AXIS_INTERVALS.to_double()
    let y = bottom - f * PLOT_HEIGHT
    stroke(
      writer,
      "chart-tick",
      x,
      y,
      x + direction * TICK_SIZE,
      y,
      scheme.line,
      AXIS_STROKE,
    )
    text(
      writer,
      tick_label(range.at(f)),
      x + direction * 2.0 * TICK_SIZE,
      y + ascent - font.line_height.to_double() / 2.0,
      if secondary {
        "start"
      } else {
        "end"
      },
      scheme.text,
    )
  }
  if !axis.title.is_empty() {
    let x = x + direction * AXIS_SPACE
    let y = plot.top + PLOT_HEIGHT / 2.0
    let angle = if secondary { 90 } else { -90 }
    writer.open("g", attributes=[("transform", "rotate(\{angle} \{x} \{y})")])
    text(writer, axis.title, x, y, "middle", scheme.text)
    writer.close()
  }
  writer.close()
}

///|
fn horizontal_ticks(range : AxisRange) -> Array[Double] {
  let count = 2 * AXIS_INTERVALS
  let step = (range.high - range.low) / count.to_double()
  if step <= 0.0 || step.is_inf() {
    return Array::makei(count + 1, i => {
      range.at(i.to_double() / count.to_double())
    })
  }
  let start = (range.low / step).floor() * step
  let padding = step * 0.01
  let ticks = []
  for i in 0..<(count + 2) {
    let value = start + i.to_double() * step
    if value >= range.low - padding && value <= range.high + padding {
      ticks.push(value)
    }
  }
  ticks
}

///|
fn draw_axes(
  writer : @svg.XmlWriter,
  plot : Plot,
  chart : ChartDiagram,
  font : @metrics.FontMetrics,
  scheme : @style.ColorScheme,
) -> Unit {
  let right = plot.left + plot.width
  let bottom = plot.top + PLOT_HEIGHT
  let x_axis_y = if plot.range.low <= 0.0 && plot.range.high >= 0.0 {
    plot.y(0.0)
  } else {
    bottom
  }
  let y_axis_x = if plot.x_range is Some(range) &&
    range.low <= 0.0 &&
    range.high >= 0.0 {
    plot.left + range.fraction(0.0) * plot.width
  } else {
    plot.left
  }
  let ascent = font.ascent.to_double()
  draw_y_axis(
    writer,
    plot,
    chart.primary,
    plot.range,
    y_axis_x,
    font,
    scheme,
    secondary=false,
  )
  if chart.secondary is Some(axis) && plot.secondary_range is Some(range) {
    draw_y_axis(writer, plot, axis, range, right, font, scheme, secondary=true)
  }
  stroke(
    writer,
    "chart-axis",
    plot.left,
    x_axis_y,
    right,
    x_axis_y,
    scheme.line,
    AXIS_STROKE,
  )
  if chart.primary.grid || (chart.secondary is Some(axis) && axis.grid) {
    let steps = 2 * AXIS_INTERVALS
    for i in 0..<=steps {
      let y = plot.top + i.to_double() * PLOT_HEIGHT / steps.to_double()
      stroke(
        writer,
        "chart-grid",
        plot.left,
        y,
        right,
        y,
        scheme.line,
        AXIS_STROKE,
      )
    }
  }
  let ticks = if plot.x_range is Some(range) {
    horizontal_ticks(range).map(value => {
      (plot.left + range.fraction(value) * plot.width, tick_label(value))
    })
  } else {
    Array::makei(plot.categories.length(), i => {
      (plot.center(i), plot.categories[i])
    })
  }
  for (x, category) in ticks {
    if chart.category_grid {
      stroke(
        writer,
        "chart-grid",
        x,
        plot.top,
        x,
        bottom,
        scheme.line,
        AXIS_STROKE,
      )
    }
    stroke(
      writer,
      "chart-tick",
      x,
      x_axis_y,
      x,
      x_axis_y + TICK_SIZE,
      scheme.line,
      AXIS_STROKE,
    )
    text(
      writer,
      category,
      x,
      x_axis_y + 2.0 * TICK_SIZE + ascent,
      "middle",
      scheme.text,
    )
  }
  if !chart.category_title.is_empty() {
    text(
      writer,
      chart.category_title,
      plot.left + plot.width / 2.0,
      x_axis_y + TITLE_SPACE + ascent,
      "middle",
      scheme.text,
    )
  }
}

///|
fn Series::paint(self : Series, scheme : @style.ColorScheme) -> String {
  @svg.svg_color(
    self.color,
    if self.kind is (Bar | Area) {
      scheme.node
    } else {
      scheme.line
    },
  )
}

///|
const MARKER_SIZE : Double = 8.0

///|
const VALUE_FONT_SIZE : String = "10"

///|
const VALUE_LABEL_GAP : Double = 8.0

///|
fn draw_value(
  writer : @svg.XmlWriter,
  value : Double,
  x : Double,
  y : Double,
  color : String,
) -> Unit {
  writer.text("text", tick_label(value), attributes=[
    ("class", "chart-value"),
    ("x", x.to_string()),
    ("y", y.to_string()),
    ("text-anchor", "middle"),
    ("font-size", VALUE_FONT_SIZE),
    ("font-weight", "bold"),
    ("fill", color),
  ])
}

///|
fn draw_marker(
  writer : @svg.XmlWriter,
  marker : Marker,
  x : Double,
  y : Double,
  color : String,
  class_name : String,
) -> Unit {
  let half = MARKER_SIZE / 2.0
  let style = [("class", class_name), ("fill", color), ("stroke", color)]
  match marker {
    Circle =>
      writer.empty(
        "circle",
        attributes=[
          ..style,
          ("cx", x.to_string()),
          ("cy", y.to_string()),
          ("r", half.to_string()),
        ],
      )
    Square =>
      writer.empty(
        "rect",
        attributes=[
          ..style,
          ("x", (x - half).to_string()),
          ("y", (y - half).to_string()),
          ("width", MARKER_SIZE.to_string()),
          ("height", MARKER_SIZE.to_string()),
        ],
      )
    Triangle =>
      writer.empty(
        "polygon",
        attributes=[
          ..style,
          (
            "points",
            "\{x},\{y - half} \{x - half},\{y + half} \{x + half},\{y + half}",
          ),
        ],
      )
  }
}

///|
fn draw_bars(
  writer : @svg.XmlWriter,
  plot : Plot,
  bars : Array[Series],
  stacked : Bool,
  scheme : @style.ColorScheme,
) -> Unit {
  guard !bars.is_empty() else { return }
  for i, category in plot.categories {
    for j, span in bar_bands(bars, i, stacked) {
      guard span is Some(span) else { continue }
      let bar = bars[j]
      let value = bar.values[i].unwrap()
      let (slot, width) = if stacked {
        bar_slot(plot.band, 0, 1)
      } else {
        bar_slot(plot.band, j, bars.length())
      }
      let x = plot.left + i.to_double() * plot.band + slot
      let base = plot.y(span.base.unwrap())
      let top = plot.y(span.top)
      let height = (base - top).abs()
      if height > 0.0 {
        writer.open("g")
        writer.text("title", "\{bar.name}, \{category}: \{value}")
        writer.empty("rect", attributes=[
          ("class", "chart-bar"),
          ("x", x.to_string()),
          ("y", top.min(base).to_string()),
          ("width", width.to_string()),
          ("height", height.to_string()),
          ("fill", bar.paint(scheme)),
          ("stroke", scheme.line),
          ("stroke-width", AXIS_STROKE),
        ])
        writer.close()
      }
      if bar.labels {
        let y = if value < 0.0 {
          top + VALUE_LABEL_GAP
        } else {
          top - VALUE_LABEL_GAP
        }
        draw_value(writer, value, x + width / 2.0, y, scheme.text)
      }
    }
  }
}

///|
fn draw_area_run(
  writer : @svg.XmlWriter,
  edges : Array[(Double, Double, Double)],
  series : Series,
  color : String,
) -> Unit {
  guard !edges.is_empty() else { return }
  let upper = edges.map(edge => "\{edge.0},\{edge.1}")
  let lower = edges.rev().map(edge => "\{edge.0},\{edge.2}")
  let outline = upper.join(" ")
  writer.open("g")
  writer.text("title", series.name)
  writer.empty("polygon", attributes=[
    ("class", "chart-area"),
    ("points", outline + " " + lower.join(" ")),
    ("fill", color),
    ("stroke", color),
  ])
  writer.empty("polyline", attributes=[
    ("class", "chart-area-top"),
    ("points", outline),
    ("fill", "none"),
    ("stroke", color),
    ("stroke-width", LINE_STROKE),
  ])
  writer.close()
}

///|
fn draw_areas(
  writer : @svg.XmlWriter,
  plot : Plot,
  chart : ChartDiagram,
  areas : Array[(Series, Array[Band?])],
  scheme : @style.ColorScheme,
) -> Unit {
  for (series, bands) in areas {
    let secondary = chart.uses_secondary(series)
    let range = if secondary {
      plot.secondary_range.unwrap()
    } else {
      plot.range
    }
    let color = series.paint(scheme)
    let run : Array[(Double, Double, Double)] = []
    for i, span in bands {
      if span is Some(band) {
        run.push(
          (
            plot.sample_x(series, i),
            plot.y(band.top, secondary~),
            plot.y(band.base.unwrap_or(range.low), secondary~),
          ),
        )
      } else {
        draw_area_run(writer, run, series, color)
        run.clear()
      }
    }
    draw_area_run(writer, run, series, color)
    if series.labels {
      for i, span in bands {
        if span is Some(band) {
          draw_value(
            writer,
            series.values[i].unwrap(),
            plot.sample_x(series, i),
            plot.y(band.top, secondary~) - VALUE_LABEL_GAP,
            scheme.text,
          )
        }
      }
    }
  }
}

///|
fn draw_series(
  writer : @svg.XmlWriter,
  plot : Plot,
  chart : ChartDiagram,
  data : PlotData,
  scheme : @style.ColorScheme,
) -> Unit {
  draw_bars(writer, plot, data.bars, chart.stacked, scheme)
  for series in chart.series {
    let secondary = chart.uses_secondary(series)
    let color = series.paint(scheme)
    match series.kind {
      Line =>
        for
          (from, before, to, after) in series.segments(plot.categories.length()) {
          writer.open("g")
          writer.text(
            "title",
            "\{series.name}: \{plot.sample_label(series, from)} \{before} → \{plot.sample_label(series, to)} \{after}",
          )
          stroke(
            writer,
            "chart-line",
            plot.sample_x(series, from),
            plot.y(before, secondary~),
            plot.sample_x(series, to),
            plot.y(after, secondary~),
            color,
            LINE_STROKE,
          )
          writer.close()
        }
      Scatter =>
        for i in 0..<plot.categories.length().min(series.values.length()) {
          guard series.values[i] is Some(value) else { continue }
          let x = plot.sample_x(series, i)
          let y = plot.y(value, secondary~)
          writer.open("g")
          writer.text(
            "title",
            "\{series.name}, \{plot.sample_label(series, i)}: \{value}",
          )
          draw_marker(writer, series.marker, x, y, color, "chart-scatter")
          writer.close()
          if series.labels {
            draw_value(
              writer,
              value,
              x,
              y - MARKER_SIZE / 2.0 - VALUE_LABEL_GAP,
              scheme.text,
            )
          }
        }
      _ => ()
    }
  }
  draw_areas(writer, plot, chart, data.areas, scheme)
}

///|
fn draw_legend(
  writer : @svg.XmlWriter,
  chart : ChartDiagram,
  position : Legend,
  plot : Plot,
  font : @metrics.FontMetrics,
  scheme : @style.ColorScheme,
  header : Double,
) -> Unit {
  let mut x = match position {
    Left => FRAME_MARGIN + MARGIN
    Right =>
      plot.left +
      plot.width +
      LEGEND_MARGIN +
      (if plot.secondary_range is Some(_) { AXIS_SPACE } else { 0.0 })
    Top | Bottom => plot.left
  }
  let mut y = match position {
    Top => FRAME_MARGIN + MARGIN + header
    Bottom => plot.top + PLOT_HEIGHT + AXIS_SPACE + LEGEND_MARGIN
    Left | Right => plot.top
  }
  writer.open("g", attributes=[("class", "chart-legend")])
  for series in chart.series {
    let paint = series.paint(scheme)
    if series.kind is (Bar | Area) {
      writer.empty("rect", attributes=[
        ("x", x.to_string()),
        ("y", y.to_string()),
        ("width", LEGEND_SYMBOL.to_string()),
        ("height", LEGEND_SYMBOL.to_string()),
        ("fill", paint),
        ("stroke", paint),
      ])
    } else if series.kind is Scatter {
      draw_marker(
        writer,
        series.marker,
        x + LEGEND_SYMBOL / 2.0,
        y + LEGEND_SYMBOL / 2.0,
        paint,
        "chart-key-scatter",
      )
    } else {
      let center = y + LEGEND_SYMBOL / 2.0
      stroke(
        writer,
        "chart-key-line",
        x,
        center,
        x + LEGEND_SYMBOL,
        center,
        paint,
        LINE_STROKE,
      )
    }
    text(
      writer,
      series.name,
      x + LEGEND_SYMBOL + LEGEND_LABEL_SPACE,
      y + font.ascent.to_double(),
      "start",
      scheme.text,
    )
    match position {
      Left | Right => y += font.line_height.to_double() + LEGEND_ITEM_SPACE
      Top | Bottom =>
        x += LEGEND_SYMBOL +
          LEGEND_LABEL_SPACE +
          font.measure(series.name).width.to_double() +
          LEGEND_ITEM_SPACE
    }
  }
  writer.close()
}

///|
pub fn ChartDiagram::render_svg(
  self : ChartDiagram,
  context : @style.RenderContext,
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
) -> String {
  let font = @metrics.FontMetrics::from_defaults(
    context.measurer,
    font_family=CHART_FONT,
    font_size=CHART_FONT_SIZE,
    line_height=CHART_FONT_SIZE,
  )
  let data = self.plot_data()
  let categories = data.categories
  let legend = if self.series.is_empty() { None } else { self.legend }
  let legend_width = self.series
    .fold(init=0, (max_width, series) => {
      max_width.max(font.measure(series.name).width)
    })
    .to_double() +
    LEGEND_SYMBOL +
    LEGEND_LABEL_SPACE +
    3.0 * LEGEND_MARGIN
  let legend_height = font.line_height.to_double() + 3.0 * LEGEND_MARGIN
  let header = if self.title.is_empty() {
    0.0
  } else {
    font.line_height.to_double() + MARGIN
  }
  let x_range = self.horizontal_range()
  let plot_width = if x_range is Some(_) {
    PLOT_MIN_WIDTH
  } else {
    PLOT_MIN_WIDTH.max(categories.length().to_double() * CATEGORY_WIDTH)
  }
  let plot : Plot = {
    left: FRAME_MARGIN +
    MARGIN +
    AXIS_SPACE +
    (if legend is Some(Left) { legend_width } else { 0.0 }),
    top: FRAME_MARGIN +
    MARGIN +
    TITLE_SPACE +
    header +
    (if legend is Some(Top) { legend_height } else { 0.0 }),
    width: plot_width,
    band: plot_width / categories.length().max(1).to_double(),
    range: self.axis_range(data),
    secondary_range: self.secondary.map(_ => {
      self.axis_range(data, secondary=true)
    }),
    x_range,
    categories,
  }
  let extra_x = (if legend is Some(Right) { legend_width } else { 0.0 }) +
    (if self.secondary is Some(_) { AXIS_SPACE } else { 0.0 })
  let extra_y = (if legend is Some(Bottom) { legend_height } else { 0.0 }) +
    (if self.category_title.is_empty() { 0.0 } else { MARGIN })
  let width = plot.left + plot.width + MARGIN + FRAME_MARGIN + extra_x
  let height = plot.top +
    PLOT_HEIGHT +
    AXIS_SPACE +
    MARGIN +
    FRAME_MARGIN +
    extra_y
  let doc = @svg.SvgDocument::new(
    width.ceil().to_int() + 1,
    height.ceil().to_int() + 1,
    "Chart diagram",
    color_scheme.canvas,
    CHART_FONT,
    "\{CHART_FONT_SIZE}px",
  )
  let writer = doc.writer()
  if !self.title.is_empty() {
    text(
      writer,
      self.title,
      width / 2.0,
      FRAME_MARGIN + font.ascent.to_double(),
      "middle",
      color_scheme.text,
    )
  }
  draw_axes(writer, plot, self, font, color_scheme)
  draw_series(writer, plot, self, data, color_scheme)
  if legend is Some(position) {
    draw_legend(writer, self, position, plot, font, color_scheme, header)
  }
  doc.to_string()
}
