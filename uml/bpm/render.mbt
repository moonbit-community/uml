///|
const CELL_MARGIN : Double = 30.0

///|
const PAGE_MARGIN : Double = 10.0

///|
const CONNECTOR_HALF : Double = 10.0

///|
const START_RADIUS : Double = 10.0

///|
const DIAMOND_HALF : Double = 12.0

///|
const ACTION_PADDING : Double = 10.0

///|
const ACTION_RADIUS : String = "12.5"

///|
const BPM_FONT : String = "sans-serif"

///|
const BPM_FONT_SIZE : Int32 = 12

///|
priv struct Size {
  width : Double
  height : Double
}

///|
fn action_lines(label : String) -> Array[String] {
  label
  .replace(old="\\n", new="\n")
  .split("\n")
  .map(line => line.to_owned())
  .to_array()
}

///|
fn Cell::measure(self : Cell, font : @metrics.FontMetrics) -> Size {
  match self.node {
    Some(Action(label)) => {
      let lines = action_lines(label)
      let width = lines.fold(init=0, (max_width, text) => {
        max_width.max(font.measure(text).width)
      })
      {
        width: width.to_double() + 2.0 * ACTION_PADDING,
        height: (lines.length() * font.line_height).to_double() +
        2.0 * ACTION_PADDING,
      }
    }
    node => {
      let diameter = 2.0 *
        (match node {
          Some(Start) => START_RADIUS
          Some(Gateway) => DIAMOND_HALF
          _ => CONNECTOR_HALF
        })
      { width: diameter, height: diameter, }
    }
  }
}

///|
fn rule(
  writer : @svg.XmlWriter,
  kind : String,
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  ink : String,
) -> Unit {
  writer.empty("line", attributes=[
    ("class", kind),
    ("x1", x1.to_string()),
    ("y1", y1.to_string()),
    ("x2", x2.to_string()),
    ("y2", y2.to_string()),
    ("stroke", ink),
  ])
}

///|
fn draw_cell(
  writer : @svg.XmlWriter,
  cell : Cell,
  size : Size,
  x : Double,
  y : Double,
  font : @metrics.FontMetrics,
  color : @style.ColorScheme,
) -> Unit {
  let left = x - size.width / 2.0
  let top = y - size.height / 2.0
  let defaults = @style.ColorScheme::default()
  let shape_stroke = "0.5"
  match cell.node {
    Some(Start) =>
      writer.empty("circle", attributes=[
        ("class", "bpm-start"),
        ("cx", x.to_string()),
        ("cy", y.to_string()),
        ("r", START_RADIUS.to_string()),
        ("fill", color.node),
        ("stroke", color.line),
        ("stroke-width", shape_stroke),
      ])
    Some(Gateway) =>
      writer.empty("polygon", attributes=[
        ("class", "bpm-gateway"),
        (
          "points",
          "\{x},\{top} \{x + DIAMOND_HALF},\{y} \{x},\{y + DIAMOND_HALF} \{left},\{y}",
        ),
        (
          "fill",
          if color.node == defaults.node {
            "#FEFECE"
          } else {
            color.node
          },
        ),
        (
          "stroke",
          if color.line == defaults.line {
            "#A80036"
          } else {
            color.line
          },
        ),
        ("stroke-width", shape_stroke),
      ])
    Some(Action(label)) => {
      writer.empty("rect", attributes=[
        ("class", "bpm-action"),
        ("x", left.to_string()),
        ("y", top.to_string()),
        ("width", size.width.to_string()),
        ("height", size.height.to_string()),
        ("rx", ACTION_RADIUS),
        ("fill", color.node),
        ("stroke", color.line),
        ("stroke-width", shape_stroke),
      ])
      for i, line in action_lines(label) {
        let baseline = top +
          ACTION_PADDING +
          (font.ascent + i * font.line_height).to_double()
        writer.text("text", line, attributes=[
          ("class", "bpm-label"),
          ("x", (left + ACTION_PADDING).to_string()),
          ("y", baseline.to_string()),
          ("fill", color.text),
          ("xml:space", "preserve"),
        ])
      }
    }
    None => ()
  }
  // The experimental BPM renderer paints element stubs red and puzzle stubs blue.
  let ink = match cell.node {
    Some(_) => if color.line == defaults.line { "#FF0000" } else { color.line }
    None => if color.line == defaults.line { "#0000FF" } else { color.line }
  }
  let inset_x = if cell.node is Some(_) { size.width / 2.0 } else { 0.0 }
  let inset_y = if cell.node is Some(_) { size.height / 2.0 } else { 0.0 }
  for
    (port, dx, dy) in [
      (NORTH, 0.0, -1.0),
      (SOUTH, 0.0, 1.0),
      (WEST, -1.0, 0.0),
      (EAST, 1.0, 0.0),
    ] {
    if (cell.ports & port) != 0 {
      let x1 = x + inset_x * dx
      let y1 = y + inset_y * dy
      rule(
        writer,
        "bpm-connector",
        x1,
        y1,
        x1 + CONNECTOR_HALF * dx,
        y1 + CONNECTOR_HALF * dy,
        ink,
      )
    }
  }
}

///|
fn offsets(sizes : Array[Double]) -> Array[Double] {
  let bounds = [PAGE_MARGIN]
  for size in sizes {
    bounds.push(bounds.last().unwrap() + size + CELL_MARGIN)
  }
  bounds
}

///|
pub fn BpmDiagram::render_svg(
  self : BpmDiagram,
  context : @style.RenderContext,
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
) -> String {
  let font = @metrics.FontMetrics::from_defaults(
    context.measurer,
    font_family=BPM_FONT,
    font_size=BPM_FONT_SIZE,
  )
  let widths = Array::make(self.cols, 0.0)
  let heights = Array::make(self.rows.length(), 0.0)
  let sizes = self.rows.map(row => {
    let measured : Map[Int32, Size] = Map([])
    for col, cell in row {
      measured[col] = cell.measure(font)
    }
    measured
  })
  for row, cells in sizes {
    for col, size in cells {
      widths[col] = widths[col].max(size.width)
      heights[row] = heights[row].max(size.height)
    }
  }
  let xs = offsets(widths)
  let ys = offsets(heights)
  let right = xs.last().unwrap()
  let bottom = ys.last().unwrap()
  let doc = @svg.SvgDocument::new(
    (right + PAGE_MARGIN).ceil().to_int() + 1,
    (bottom + PAGE_MARGIN).ceil().to_int() + 1,
    "BPM diagram",
    color_scheme.canvas,
    BPM_FONT,
    "\{BPM_FONT_SIZE}px",
  )
  let writer = doc.writer()
  for row in 0..<self.rows.length() {
    rule(
      writer,
      "bpm-grid",
      PAGE_MARGIN,
      ys[row],
      right,
      ys[row],
      color_scheme.text,
    )
  }
  for col in 0..<self.cols {
    rule(
      writer,
      "bpm-grid",
      xs[col],
      PAGE_MARGIN,
      xs[col],
      bottom,
      color_scheme.text,
    )
  }
  for row, cells in self.rows {
    for col, cell in cells {
      draw_cell(
        writer,
        cell,
        sizes[row][col],
        (xs[col] + xs[col + 1]) / 2.0,
        (ys[row] + ys[row + 1]) / 2.0,
        font,
        color_scheme,
      )
    }
  }
  doc.to_string()
}
