///|
const CARD_WIDTH : Int32 = 150

///|
const CARD_HEIGHT : Int32 = 70

///|
const COLUMN_WIDTH : Int32 = 170

///|
const STAGE_HEIGHT : Int32 = 90

///|
const SEPARATOR_INSET : Int32 = 10

///|
const CANVAS_PADDING : Int32 = 10

///|
const PAGE_MARGIN : Int32 = 10

///|
const BOUNDS_PAD : Int32 = 2

///|
const SHADOW_ID : String = "uml-board-shadow"

///|
fn write_shadow(writer : @svg.XmlWriter) -> Unit {
  writer.open("defs")
  writer.open("filter", attributes=[
    ("id", SHADOW_ID),
    ("x", "-1"),
    ("y", "-1"),
    ("width", "300%"),
    ("height", "300%"),
  ])
  writer.empty("feGaussianBlur", attributes=[
    ("in", "SourceAlpha"),
    ("stdDeviation", "2"),
    ("result", "blur"),
  ])
  writer.empty("feColorMatrix", attributes=[
    ("in", "blur"),
    ("type", "matrix"),
    ("values", "0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 .4 0"),
    ("result", "shadow"),
  ])
  writer.empty("feOffset", attributes=[
    ("in", "shadow"),
    ("dx", "4"),
    ("dy", "4"),
    ("result", "offsetShadow"),
  ])
  writer.empty("feBlend", attributes=[
    ("in", "SourceGraphic"),
    ("in2", "offsetShadow"),
    ("mode", "normal"),
  ])
  writer.close()
  writer.close()
}

///|
const LABEL_INSET : Int32 = 3

///|
const BOARD_FONT : String = "sans-serif"

///|
const BOARD_FONT_SIZE : Int32 = 14

///|
const LIGHT_CARD : String = "#C0C0C0"

///|
fn draw_card(
  writer : @svg.XmlWriter,
  placement : PlacedCard,
  font : @metrics.FontMetrics,
  fill : String,
  ink : String,
  border : String,
) -> Unit {
  let x = PAGE_MARGIN + placement.column * COLUMN_WIDTH
  let y = PAGE_MARGIN + placement.card.stage * STAGE_HEIGHT
  let size = [
    ("width", CARD_WIDTH.to_string()),
    ("height", CARD_HEIGHT.to_string()),
  ]
  writer.open("g", attributes=[
    (
      "class",
      if placement.card.stage == 0 {
        "board-activity"
      } else {
        "board-release"
      },
    ),
  ])
  writer.empty(
    "rect",
    attributes=[
      ..size,
      ("x", x.to_string()),
      ("y", y.to_string()),
      ("class", "board-card"),
      ("fill", fill),
      ("stroke", border),
      ("stroke-width", "1"),
      ("filter", "url(#\{SHADOW_ID})"),
    ],
  )
  writer.text("text", placement.card.label, attributes=[
    ("class", "board-label"),
    ("x", (x + LABEL_INSET).to_string()),
    ("y", (y + LABEL_INSET + font.line_height - font.descent).to_string()),
    ("fill", ink),
    ("xml:space", "preserve"),
  ])
  writer.close()
}

///|
pub fn BoardDiagram::render_svg(
  self : BoardDiagram,
  context : @style.RenderContext,
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
) -> String {
  let font = @metrics.FontMetrics::from_defaults(
    context.measurer,
    font_family=BOARD_FONT,
    font_size=BOARD_FONT_SIZE,
  )
  let layout = self.layout()
  let lanes_width = layout.columns * COLUMN_WIDTH
  let mut right = if layout.max_stage > 0 { lanes_width } else { 0 }
  for placement in layout.cards {
    let width = CARD_WIDTH.max(
      LABEL_INSET + font.measure(placement.card.label).width,
    )
    right = right.max(placement.column * COLUMN_WIDTH + width)
  }
  let bottom = if layout.cards.is_empty() {
    0
  } else {
    layout.max_stage * STAGE_HEIGHT + CARD_HEIGHT
  }
  let padding = 2 * PAGE_MARGIN + CANVAS_PADDING + BOUNDS_PAD
  let doc = @svg.SvgDocument::new(
    right + padding,
    bottom + padding,
    "Board diagram",
    color_scheme.canvas,
    BOARD_FONT,
    BOARD_FONT_SIZE.to_string(),
  )
  let writer = doc.writer()
  write_shadow(writer)
  let defaults = @style.ColorScheme::default()
  let fill = if color_scheme.node == defaults.node {
    LIGHT_CARD
  } else {
    color_scheme.node
  }
  let border = if color_scheme.line == defaults.line {
    defaults.text
  } else {
    color_scheme.line
  }
  for placement in layout.cards {
    draw_card(writer, placement, font, fill, color_scheme.text, border)
  }
  for stage in 1..<=layout.max_stage {
    let y = (PAGE_MARGIN + stage * STAGE_HEIGHT - SEPARATOR_INSET).to_string()
    writer.empty("line", attributes=[
      ("class", "board-stage-divider"),
      ("x1", PAGE_MARGIN.to_string()),
      ("x2", (PAGE_MARGIN + lanes_width).to_string()),
      ("y1", y),
      ("y2", y),
      ("stroke", border),
      ("stroke-width", "0.5"),
      ("stroke-dasharray", "5 5"),
    ])
  }
  doc.to_string()
}
