///|
const RAIL_FONT_FAMILY : String = "sans-serif"

///|
const RAIL_FONT_SIZE : Int32 = 14

///|
const CANVAS_MARGIN : Double = 10.0

///|
const REGEX_INSET : Double = 5.0

///|
const PRODUCTION_TITLE_GAP : Double = 10.0

///|
const PRODUCTION_BOTTOM_GAP : Double = 15.0

///|
const END_RADIUS : Double = 4.0

///|
const END_LEAD : Double = 30.0

///|
const TILE_DASH : String = "5 5"

///|
const ARROW_THRESHOLD : Double = 25.0

///|
const ARROW_HALF_HEIGHT : Double = 3.0

///|
const ARROW_WIDTH : Double = 6.0

///|
priv struct RailLabel {
  value : String
  font : @metrics.FontMetrics
  width : Double
  height : Double
  baseline : Double
}

///|
fn label_text(font : @metrics.FontMetrics, value : String) -> RailLabel {
  let measured = font.measure(value)
  {
    value,
    font,
    width: measured.advance_width,
    height: measured.height.to_double(),
    baseline: measured.baseline.to_double(),
  }
}

///|
fn rail_fonts(context : @style.RenderContext) -> RailFonts {
  {
    main: @metrics.FontMetrics::from_defaults(
      context.measurer,
      font_family=RAIL_FONT_FAMILY,
      font_size=RAIL_FONT_SIZE,
    ),
    small: @metrics.FontMetrics::from_defaults(
      context.measurer,
      font_family=RAIL_FONT_FAMILY,
      font_size=RAIL_FONT_SIZE - 2,
    ),
  }
}

///|
priv struct RailInk {
  writer : @svg.XmlWriter
  colors : @style.ColorScheme
  group_fill : String
}

///|
fn RailInk::start_group(self : RailInk, class_name : String) -> Unit {
  self.writer.open("g", attributes=[("class", class_name)])
}

///|
fn RailInk::text(
  self : RailInk,
  label : RailLabel,
  x : Double,
  top : Double,
) -> Unit {
  let baseline = top + label.baseline
  let attributes = [
    ("fill", self.colors.text),
    ("stroke", "none"),
    ("font-size", label.font.font_size.to_string()),
    ("xml:space", "preserve"),
  ]
  if label.value.contains("\n") {
    self.writer.append_text_markup(
      x,
      baseline,
      label.value,
      attributes,
      line_height=label.font.line_height.to_double(),
      anchor=Baseline,
      text_metrics=Some(label.font),
    )
  } else {
    self.writer.raw(
      @svg.text_markup(x, baseline, label.value, attributes, label.font),
    )
  }
}

///|
fn RailInk::rect(
  self : RailInk,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  class_name : String,
  radius~ : Double = 0.0,
  border~ : Double,
  dash~ : String = "none",
  fill~ : String = "none",
) -> Unit {
  self.writer.empty("rect", attributes=[
    ("class", class_name),
    ("x", x.to_string()),
    ("y", y.to_string()),
    ("width", width.to_string()),
    ("height", height.to_string()),
    ("rx", radius.to_string()),
    ("fill", fill),
    ("stroke-width", border.to_string()),
    ("stroke-dasharray", dash),
  ])
}

///|
fn RailInk::path(
  self : RailInk,
  path : String,
  border? : Double,
  dash? : String,
  fill? : String,
) -> Unit {
  self.writer.empty(
    "path",
    attributes=[
      ("d", path),
      ..border.map_or([], value => [("stroke-width", value.to_string())]),
      ..dash.map_or([], value => [("stroke-dasharray", value)]),
      ..fill.map_or([], value => [("fill", value)]),
    ],
  )
}

///|
fn RailInk::hline(
  self : RailInk,
  x1 : Double,
  x2 : Double,
  y : Double,
  border? : Double,
) -> Unit {
  if x2 > x1 {
    self.path("M \{x1} \{y} H \{x2}", border?)
  }
}

///|
fn RailInk::directed(
  self : RailInk,
  x1 : Double,
  x2 : Double,
  y : Double,
  fraction~ : Double,
  reverse~ : Bool = false,
) -> Unit {
  self.hline(x1, x2, y)
  if reverse || x2 - x1 > ARROW_THRESHOLD {
    let mid = x1 + (x2 - x1) * fraction
    let base = mid - 2.0
    let tip = base + (if reverse { -ARROW_WIDTH } else { ARROW_WIDTH })
    self.path(
      "M \{base} \{y - ARROW_HALF_HEIGHT} L \{tip} \{y} L \{base} \{y + ARROW_HALF_HEIGHT} Z",
      fill=self.colors.line,
    )
  }
}

///|
fn RailInk::branch_spine(
  self : RailInk,
  x : Double,
  y : Double,
  last_y : Double,
  radius : Double,
  sign : Double,
) -> Unit {
  self.path(
    "M \{x - sign * radius} \{y} Q \{x} \{y} \{x} \{y + radius} V \{last_y - radius} Q \{x} \{last_y} \{x + sign * radius} \{last_y}",
  )
}

///|
fn RailInk::branch_corner(
  self : RailInk,
  spine_x : Double,
  y : Double,
  branch_x : Double,
  radius : Double,
) -> Unit {
  let corner_x = if branch_x < spine_x {
    spine_x - radius
  } else {
    spine_x + radius
  }
  self.path(
    "M \{spine_x} \{y - radius} Q \{spine_x} \{y} \{corner_x} \{y} H \{branch_x}",
  )
}

///|
fn RailInk::bypass(
  self : RailInk,
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
) -> Unit {
  let mid_x = (x1 + x2) / 2
  let mid_y = (y1 + y2) / 2
  let control = 9.0
  let tangent = if y2 > y1 { control } else { -control }
  self.path(
    "M \{x1} \{y1} C \{x1 + control} \{y1} \{mid_x} \{mid_y - tangent} \{mid_x} \{mid_y} C \{mid_x} \{mid_y + tangent} \{x2 - control} \{y2} \{x2} \{y2}",
  )
}

///|
fn RailInk::brace(
  self : RailInk,
  x : Double,
  y : Double,
  width : Double,
) -> Unit {
  let end = x + width
  let middle = x + width / 2
  let r = 5.0
  self.path(
    "M \{x} \{y + r} Q \{x} \{y} \{x + r} \{y} H \{middle - r} Q \{middle} \{y} \{middle} \{y - r} Q \{middle} \{y} \{middle + r} \{y} H \{end - r} Q \{end} \{y} \{end} \{y + r}",
    border=0.5,
  )
}

///|
fn RailInk::terminator(
  self : RailInk,
  x : Double,
  y : Double,
  start : Bool,
) -> Unit {
  self.writer.empty("circle", attributes=[
    ("class", if start { "rail-start" } else { "rail-end" }),
    ("cx", x.to_string()),
    ("cy", y.to_string()),
    ("r", END_RADIUS.to_string()),
    ("fill", if start { "none" } else { self.colors.line }),
    ("stroke-width", if start { "2" } else { "1" }),
  ])
}

///|
fn railroad_document(
  width : Double,
  height : Double,
  label : String,
  colors : @style.ColorScheme,
  stroke_width : Double,
) -> (@svg.SvgDocument, RailInk) {
  let document = @svg.SvgDocument::new(
    (width + 2 * CANVAS_MARGIN).ceil().to_int(),
    (height + 2 * CANVAS_MARGIN).ceil().to_int(),
    label,
    colors.canvas,
    RAIL_FONT_FAMILY,
    "\{RAIL_FONT_SIZE}px",
  )
  let writer = document.writer()
  writer.open("g", attributes=[
    ("fill", "none"),
    ("stroke", colors.line),
    ("stroke-width", stroke_width.to_string()),
  ])
  let group_fill = if colors.participant ==
    @style.ColorScheme::default().participant {
    "#E8E8FF"
  } else {
    colors.participant
  }
  (document, { writer, colors, group_fill, })
}

///|
pub fn EbnfDiagram::render_svg(
  self : EbnfDiagram,
  context : @style.RenderContext,
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
) -> String {
  let fonts = rail_fonts(context)
  let rules = self.rules.map(rule => {
    (label_text(fonts.main, rule.name), layout_rail(rule.rail, fonts))
  })
  let mut width = 0.0
  let mut height = 0.0
  for rule in rules {
    let (title, tile) = rule
    width = width.max(title.width).max(tile.width + 2 * END_LEAD + END_RADIUS)
    height += title.height +
      PRODUCTION_TITLE_GAP +
      tile.above.max(END_RADIUS) +
      tile.below.max(END_RADIUS) +
      PRODUCTION_BOTTOM_GAP
  }
  let (document, ink) = railroad_document(
    width, height, "EBNF diagram", color_scheme, 1.5,
  )
  let x = CANVAS_MARGIN
  let mut top = CANVAS_MARGIN
  for rule in rules {
    let (title, tile) = rule
    let y = top +
      title.height +
      PRODUCTION_TITLE_GAP +
      tile.above.max(END_RADIUS)
    let content_left = x + END_LEAD
    let content_right = content_left + tile.width
    let end = content_right + END_LEAD
    ink.start_group("rail-production")
    ink.text(title, x, top)
    ink.terminator(x + END_RADIUS, y, true)
    ink.directed(x + 2 * END_RADIUS, content_left, y, fraction=0.5)
    (tile.draw)(ink, content_left, y)
    ink.directed(content_right, end - END_RADIUS, y, fraction=0.5)
    ink.terminator(end, y, false)
    ink.writer.close()
    top = y + tile.below.max(END_RADIUS) + PRODUCTION_BOTTOM_GAP
  }
  ink.writer.close()
  document.to_string()
}

///|
pub fn RegexDiagram::render_svg(
  self : RegexDiagram,
  context : @style.RenderContext,
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
) -> String {
  let tile = layout_rail(self.rail, rail_fonts(context))
  let (document, ink) = railroad_document(
    tile.width + 2 * REGEX_INSET,
    tile.above + tile.below + 2 * REGEX_INSET,
    "Regular expression diagram",
    color_scheme,
    1.0,
  )
  let inset = CANVAS_MARGIN + REGEX_INSET
  (tile.draw)(ink, inset, inset + tile.above)
  ink.writer.close()
  document.to_string()
}
