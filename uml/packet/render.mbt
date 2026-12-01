///|
const FONT : String = "sans-serif"

///|
const FONT_SIZE : Int32 = 14

///|
const BIT_WIDTH_PER_FONT_SIZE : Double = 3.0

///|
const MARGIN : Double = 10.0

///|
const LABEL_PADDING : Double = 10.0

///|
const TICK_HEIGHT : Double = 32.0

///|
const STROKE_WIDTH : String = "0.5"

///|
const ELLIPSIS : String = "..."

///|
fn fit_label(
  text : String,
  width : Double,
  font : @metrics.FontMetrics,
) -> String {
  if font.measure(text).width.to_double() < width {
    return text
  }
  let chars = text.to_array()
  let mut low = 0
  let mut high = chars.length()
  while low < high {
    let middle = low + (high - low + 1) / 2
    let trial = StringView::from_array(chars[:middle]).to_owned() + ELLIPSIS
    if font.measure(trial).width.to_double() < width {
      low = middle
    } else {
      high = middle - 1
    }
  }
  StringView::from_array(chars[:low]).to_owned() + ELLIPSIS
}

///|
fn centered_label(
  writer : @svg.XmlWriter,
  label : String,
  x : Double,
  baseline : Double,
  class_name : String,
  color : String,
) -> Unit {
  if !label.is_empty() {
    writer.text("text", label, attributes=[
      ("class", class_name),
      ("x", x.to_string()),
      ("y", baseline.to_string()),
      ("text-anchor", "middle"),
      ("xml:space", "preserve"),
      ("fill", color),
    ])
  }
}

///|
pub fn PacketDiagram::render_svg(
  self : PacketDiagram,
  context : @style.RenderContext,
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
) -> String {
  let font = @metrics.FontMetrics::from_defaults(
    context.measurer,
    font_family=FONT,
    font_size=FONT_SIZE,
    line_height=FONT_SIZE,
  )
  let rows = self.rows()
  let width = if rows is [row, ..] {
    row.fold(init=0, (bits, fragment) => bits + fragment.bits)
  } else {
    self.options.columns
  }
  let ticks = self.options.ruler(width)
  let bit_width = font.font_size.to_double() * BIT_WIDTH_PER_FONT_SIZE
  let line_height = font.line_height.to_double()
  let ruler_bottom = MARGIN + line_height + TICK_HEIGHT
  let writer = @svg.XmlWriter::new()
  let mut y = ruler_bottom
  let mut bottom = y
  for column, tick in ticks {
    let x = MARGIN + column.to_double() * bit_width
    let offset = if tick.major { 0.0 } else { TICK_HEIGHT / 2.0 }
    writer.empty("line", attributes=[
      ("class", "packet-tick"),
      ("x1", x.to_string()),
      ("x2", x.to_string()),
      ("y1", (MARGIN + line_height + offset).to_string()),
      ("y2", ruler_bottom.to_string()),
      ("stroke", color_scheme.line),
      ("stroke-width", STROKE_WIDTH),
    ])
    if tick.numbered {
      centered_label(
        writer,
        tick.bit.to_string(),
        x,
        MARGIN + offset + font.ascent.to_double(),
        "packet-bit-number",
        color_scheme.text,
      )
    }
  }
  for row in rows {
    let heights = self.options.heights(row)
    let mut x = MARGIN
    let mut last_height = 0.0
    for index, fragment in row {
      let field_width = fragment.bits.to_double() * bit_width
      let label = fit_label(fragment.field.label, field_width, font)
      let label_height = if label.is_empty() { 0.0 } else { line_height }
      let height = (label_height + 2.0 * LABEL_PADDING).max(
        heights[index].to_double() * self.options.node_height.to_double(),
      )
      writer.empty("rect", attributes=[
        ("class", "packet-field"),
        ("x", x.to_string()),
        ("y", y.to_string()),
        ("width", field_width.to_string()),
        ("height", height.to_string()),
        ("fill", color_scheme.node),
        ("stroke", color_scheme.line),
        ("stroke-width", STROKE_WIDTH),
      ])
      centered_label(
        writer,
        label,
        x + field_width / 2.0,
        y + (height - label_height) / 2.0 + font.ascent.to_double(),
        "packet-field-label",
        color_scheme.text,
      )
      x += field_width
      last_height = height
      bottom = bottom.max(y + height)
    }
    // PlantUML advances by the last box, even if an earlier box was taller.
    y += last_height
  }
  let doc = @svg.SvgDocument::new(
    (ticks.length().to_double() * bit_width + 2.0 * MARGIN).ceil().to_int() + 1,
    (bottom + MARGIN).ceil().to_int() + 1,
    "Packet diagram",
    color_scheme.canvas,
    FONT,
    FONT_SIZE.to_string(),
  )
  doc.writer().raw(writer.to_string())
  doc.to_string()
}
