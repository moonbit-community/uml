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
  categories : Array[String]
}

///|
fn Plot::y(self : Plot, value : Double) -> Double {
  self.top + PLOT_HEIGHT * (1.0 - self.range.fraction(value))
}

///|
fn Plot::center(self : Plot, index : Int32) -> Double {
  self.left + (index.to_double() + 0.5) * self.band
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
  let ascent = font.ascent.to_double()
  stroke(
    writer,
    "chart-axis",
    plot.left,
    plot.top,
    plot.left,
    bottom,
    scheme.line,
    AXIS_STROKE,
  )
  for i in 0..<=AXIS_INTERVALS {
    let f = i.to_double() / AXIS_INTERVALS.to_double()
    let y = bottom - f * PLOT_HEIGHT
    stroke(
      writer,
      "chart-tick",
      plot.left,
      y,
      plot.left - TICK_SIZE,
      y,
      scheme.line,
      AXIS_STROKE,
    )
    text(
      writer,
      tick_label(plot.range.at(f)),
      plot.left - 2.0 * TICK_SIZE,
      y + ascent - font.line_height.to_double() / 2.0,
      "end",
      scheme.text,
    )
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
  if chart.value_grid {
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
  for i, category in plot.categories {
    let x = plot.center(i)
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
  if !chart.value_title.is_empty() {
    let x = plot.left - AXIS_SPACE
    let y = plot.top + PLOT_HEIGHT / 2.0
    writer.open("g", attributes=[("transform", "rotate(-90 \{x} \{y})")])
    text(writer, chart.value_title, x, y, "middle", scheme.text)
    writer.close()
  }
}

///|
fn Series::paint(self : Series, scheme : @style.ColorScheme) -> String {
  @svg.svg_color(
    self.color,
    if self.kind is Bar {
      scheme.node
    } else {
      scheme.line
    },
  )
}

///|
fn draw_series(
  writer : @svg.XmlWriter,
  plot : Plot,
  series : Array[Series],
  scheme : @style.ColorScheme,
) -> Unit {
  let bars = series.filter(s => s.kind is Bar)
  let baseline = plot.y(0.0)
  for i, category in plot.categories {
    for j, bar in bars {
      guard bar.values.get(i) is Some(Some(value)) else { continue }
      let (slot, width) = bar_slot(plot.band, j, bars.length())
      let y = plot.y(value)
      let height = (baseline - y).abs()
      guard height > 0.0 else { continue }
      writer.open("g")
      writer.text("title", "\{bar.name}, \{category}: \{value}")
      writer.empty("rect", attributes=[
        ("class", "chart-bar"),
        ("x", (plot.left + i.to_double() * plot.band + slot).to_string()),
        ("y", y.min(baseline).to_string()),
        ("width", width.to_string()),
        ("height", height.to_string()),
        ("fill", bar.paint(scheme)),
        ("stroke", scheme.line),
        ("stroke-width", AXIS_STROKE),
      ])
      writer.close()
    }
  }
  for line in series {
    guard line.kind is Line else { continue }
    let color = line.paint(scheme)
    for (from, before, to, after) in line.segments(plot.categories.length()) {
      writer.open("g")
      writer.text(
        "title",
        "\{line.name}: \{plot.categories[from]} \{before} → \{plot.categories[to]} \{after}",
      )
      stroke(
        writer,
        "chart-line",
        plot.center(from),
        plot.y(before),
        plot.center(to),
        plot.y(after),
        color,
        LINE_STROKE,
      )
      writer.close()
    }
  }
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
    Right => plot.left + plot.width + LEGEND_MARGIN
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
    if series.kind is Bar {
      writer.empty("rect", attributes=[
        ("x", x.to_string()),
        ("y", y.to_string()),
        ("width", LEGEND_SYMBOL.to_string()),
        ("height", LEGEND_SYMBOL.to_string()),
        ("fill", paint),
        ("stroke", paint),
      ])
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
  let categories = self.category_names()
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
  let plot_width = PLOT_MIN_WIDTH.max(
    categories.length().to_double() * CATEGORY_WIDTH,
  )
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
    range: self.axis_range(),
    categories,
  }
  let extra_x = if legend is Some(Right) { legend_width } else { 0.0 }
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
  draw_series(writer, plot, self.series, color_scheme)
  if legend is Some(position) {
    draw_legend(writer, self, position, plot, font, color_scheme, header)
  }
  doc.to_string()
}
