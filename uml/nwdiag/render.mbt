///|
const FONT_FAMILY : String = "sans-serif"

///|
const LABEL_FONT_SIZE : Int32 = 12

///|
const ADDRESS_FONT_SIZE : Int32 = 11

///|
const SHAPE_STROKE : String = "0.5"

///|
const CROSSING_LEAD : Double = 3.0

///|
const CROSSING_TRAIL : Double = 9.0

///|
const CROSSING_RADIUS : Double = 4.0

///|
fn draw_label(
  writer : @svg.XmlWriter,
  label : Label,
  font : @metrics.FontMetrics,
  x : Double,
  top : Double,
  color : String,
  right_aligned~ : Bool = false,
) -> Unit {
  if label.text.is_empty() {
    return
  }
  writer.append_text_markup(
    x,
    top + label.baseline,
    label.text,
    [
      ("fill", color),
      ("font-size", font.font_size.to_string()),
      ("text-anchor", if right_aligned { "end" } else { "start" }),
      ("xml:space", "preserve"),
    ],
    line_height=font.line_height.to_double(),
    anchor=Baseline,
    text_metrics=Some(font),
  )
}

///|
fn draw_link(
  writer : @svg.XmlWriter,
  link : Link,
  rows : Array[NetworkRow],
  color : String,
) -> Unit {
  guard link.draw_stem else { return }
  let x = link.x
  let path = StringBuilder()
  path <+ "M \{x} \{link.top}"
  for row in rows[:link.row] {
    if row.visible &&
      link.top < row.y &&
      row.y < link.bottom &&
      row.left < link.column_center &&
      link.column_center < row.right {
      path <+
        " V \{row.y - CROSSING_LEAD} A \{CROSSING_RADIUS} \{CROSSING_RADIUS} 0 0 1 \{x} \{row.y + CROSSING_TRAIL}"
    }
  }
  path <+ " V \{link.bottom}"
  writer.empty("path", attributes=[
    ("class", "nwdiag-link"),
    ("d", path.to_string()),
    ("fill", "none"),
    ("stroke", color),
  ])
}

///|
pub fn NwdiagDiagram::render_svg(
  self : NwdiagDiagram,
  context : @style.RenderContext,
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
) -> String {
  let font = @metrics.FontMetrics::from_defaults(
    context.measurer,
    font_family=FONT_FAMILY,
    font_size=LABEL_FONT_SIZE,
  )
  let address_font = font.with_size(ADDRESS_FONT_SIZE)
  let layout = layout(self, font, address_font)
  let document = @svg.SvgDocument::new(
    (layout.max_x - layout.min_x + CANVAS_MARGIN).ceil().to_int(),
    layout.height.ceil().to_int(),
    "Network diagram",
    color_scheme.canvas,
    FONT_FAMILY,
    LABEL_FONT_SIZE.to_string(),
  )
  let writer = document.writer()
  writer.open("g", attributes=[
    ("class", "nwdiag"),
    ("transform", "translate(\{-layout.min_x} 0)"),
  ])
  for row in layout.rows {
    if row.visible {
      draw_label(
        writer,
        row.label,
        font,
        layout.label_right,
        row.y - layout.label_shift,
        color_scheme.text,
        right_aligned=true,
      )
      writer.empty("rect", attributes=[
        ("class", "nwdiag-network"),
        ("x", row.left.to_string()),
        ("y", row.y.to_string()),
        ("width", row.tube_width().to_string()),
        ("height", NETWORK_THICKNESS.to_string()),
        ("fill", color_scheme.participant),
        ("stroke", color_scheme.line),
        ("stroke-width", SHAPE_STROKE),
      ])
    }
  }
  for link in layout.links {
    draw_link(writer, link, layout.rows, color_scheme.line)
    draw_label(
      writer,
      link.label,
      address_font,
      link.label_x,
      link.label_y,
      color_scheme.text,
    )
  }
  for box in layout.boxes {
    writer.empty("rect", attributes=[
      ("class", "nwdiag-host"),
      ("x", (box.center - box.width / 2.0).to_string()),
      ("y", box.top.to_string()),
      ("width", box.width.to_string()),
      ("height", box.height.to_string()),
      ("fill", color_scheme.node),
      ("stroke", color_scheme.line),
      ("stroke-width", SHAPE_STROKE),
    ])
    draw_label(
      writer,
      box.label,
      font,
      box.center - box.label.width / 2.0,
      box.top + HOST_PADDING,
      color_scheme.text,
    )
  }
  writer.close()
  document.to_string()
}
