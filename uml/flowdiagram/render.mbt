///|
const TILE_WIDTH : Double = 200.0

///|
const TILE_HEIGHT : Double = 70.0

///|
const BOX_PADDING : Double = 10.0

///|
const BOX_RADIUS : String = "12.5"

///|
const BOX_STROKE : String = "1.5"

///|
const END_RADIUS : Double = 3.5

///|
const FLOW_FONT : String = "serif"

///|
const FLOW_FONT_SIZE : Int32 = 14

///|
const FLOW_RED : String = "#A80036"

///|
const FLOW_YELLOW : String = "#FEFECE"

///|
priv struct Box {
  x : Double
  y : Double
  width : Double
  height : Double
}

///|
fn Box::port(self : Box, direction : Direction) -> (Double, Double) {
  match direction {
    North => (self.x, self.y - self.height / 2.0)
    South => (self.x, self.y + self.height / 2.0)
    East => (self.x + self.width / 2.0, self.y)
    West => (self.x - self.width / 2.0, self.y)
  }
}

///|
pub fn FlowDiagram::render_svg(
  self : FlowDiagram,
  context : @style.RenderContext,
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
) -> String {
  let font = @metrics.FontMetrics::from_defaults(
    context.measurer,
    font_family=FLOW_FONT,
    font_size=FLOW_FONT_SIZE,
  )
  let mut min_col = 0
  let mut max_col = 0
  let mut min_row = 0
  let mut max_row = 0
  if self.tiles is [first, ..] {
    min_col = first.point.col
    max_col = min_col
    min_row = first.point.row
    max_row = min_row
  }
  for tile in self.tiles {
    min_col = min_col.min(tile.point.col)
    max_col = max_col.max(tile.point.col)
    min_row = min_row.min(tile.point.row)
    max_row = max_row.max(tile.point.row)
  }
  let doc = @svg.SvgDocument::new(
    ((max_col - min_col + 1).to_double() * TILE_WIDTH).to_int() + 1,
    ((max_row - min_row + 1).to_double() * TILE_HEIGHT).to_int() + 1,
    "Flow diagram",
    color_scheme.canvas,
    FLOW_FONT,
    "\{FLOW_FONT_SIZE}px",
  )
  let writer = doc.writer()
  let defaults = @style.ColorScheme::default()
  let fill = if color_scheme.node == defaults.node {
    FLOW_YELLOW
  } else {
    color_scheme.node
  }
  let border = if color_scheme.line == defaults.line {
    FLOW_RED
  } else {
    color_scheme.line
  }
  let boxes : Array[Box] = []
  for tile in self.tiles {
    let size = font.measure(tile.label)
    let box : Box = {
      x: ((tile.point.col - min_col).to_double() + 0.5) * TILE_WIDTH,
      y: ((tile.point.row - min_row).to_double() + 0.5) * TILE_HEIGHT,
      width: size.width.to_double() + 2.0 * BOX_PADDING,
      height: font.line_height.to_double() + 2.0 * BOX_PADDING,
    }
    boxes.push(box)
    let left = box.x - box.width / 2.0
    let top = box.y - box.height / 2.0
    writer.empty("rect", attributes=[
      ("class", "flow-tile"),
      ("x", left.to_string()),
      ("y", top.to_string()),
      ("width", box.width.to_string()),
      ("height", box.height.to_string()),
      ("rx", BOX_RADIUS),
      ("stroke", border),
      ("stroke-width", BOX_STROKE),
      ("fill", fill),
    ])
    writer.text("text", tile.label, attributes=[
      ("class", "flow-label"),
      ("x", (left + BOX_PADDING).to_string()),
      (
        "y",
        (top + BOX_PADDING + (font.line_height - font.descent).to_double()).to_string(),
      ),
      ("fill", color_scheme.text),
      ("xml:space", "preserve"),
    ])
  }
  for link in self.links {
    let (x1, y1) = boxes[link.source].port(link.direction)
    let (x2, y2) = boxes[link.target].port(link.direction.opposite())
    writer.empty("line", attributes=[
      ("class", "flow-link"),
      ("x1", x1.to_string()),
      ("y1", y1.to_string()),
      ("x2", x2.to_string()),
      ("y2", y2.to_string()),
      ("stroke", border),
    ])
    writer.empty("circle", attributes=[
      ("class", "flow-link-end"),
      ("cx", (x2 + 0.5).to_string()),
      ("cy", (y2 + 0.5).to_string()),
      ("r", END_RADIUS.to_string()),
      ("fill", border),
      ("stroke", border),
    ])
  }
  doc.to_string()
}
