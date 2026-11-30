///|
const CELL_WIDTH : Int32 = 10

///|
const CELL_HEIGHT : Int32 = 14

///|
fn cell_min() -> Double {
  CELL_WIDTH.min(CELL_HEIGHT).to_double()
}

///|
const WHITE : String = "#FFFFFF"

///|
priv struct Point {
  x : Double
  y : Double
}

///|
fn Point::markup(self : Point) -> String {
  "\{self.x} \{self.y}"
}

///|
fn Point::shift(
  self : Point,
  direction : Int32,
  x : Double,
  y : Double,
) -> Point {
  {
    x: self.x + dx(direction).to_double() * x,
    y: self.y + dy(direction).to_double() * y,
  }
}

///|
fn Grid::point(self : Grid, cell : Int32) -> Point {
  {
    x: (cell % self.width * CELL_WIDTH).to_double() +
    CELL_WIDTH.to_double() / 2.0,
    y: (cell / self.width * CELL_HEIGHT).to_double() +
    CELL_HEIGHT.to_double() / 2.0,
  }
}

///|
fn path_d(
  points : Array[Point],
  rounded : Array[Bool],
  closed : Bool,
) -> String {
  let d = StringBuilder()
  let n = points.length()
  for i, vertex in points {
    let command = if i == 0 { "M" } else { " L" }
    if rounded[i] && (closed || (i > 0 && i + 1 < n)) {
      let previous = points[(i + n - 1) % n]
      let next = points[(i + 1) % n]
      let entry = corner_inset(vertex, previous)
      let exit = corner_inset(vertex, next)
      d <+ "\{command}\{entry.markup()} Q\{vertex.markup()} \{exit.markup()}"
    } else {
      d <+ "\{command}\{vertex.markup()}"
    }
  }
  if closed {
    d <+ " Z"
  }
  d.to_string()
}

///|
fn corner_inset(a : Point, b : Point) -> Point {
  let limit_x = CELL_WIDTH.to_double() / 2.0
  let limit_y = CELL_HEIGHT.to_double() / 2.0
  {
    x: a.x + (b.x - a.x).clamp(min=-limit_x, max=limit_x),
    y: a.y + (b.y - a.y).clamp(min=-limit_y, max=limit_y),
  }
}

///|
fn rounded_cell(grid : Grid, cell : Int32, round : Bool) -> Bool {
  round || grid.cells[cell] is ('/' | '\\')
}

///|
fn box_points(grid : Grid, face : Face, separate : Bool) -> Array[Point] {
  let points = []
  let sides = face.sides
  let n = sides.length()
  let separation = cell_min() / 5.0
  for i, side in sides {
    let mut point = grid.point(side.start.cell)
    if separate {
      for adjacent in [sides[(i + n - 1) % n], side] {
        if adjacent.shared {
          let inward = (adjacent.start.direction + 1) % DIRECTIONS
          point = point.shift(inward, separation, separation)
        }
      }
    }
    points.push(point)
  }
  points
}

///|
fn BoxKind::name(self : BoxKind) -> String {
  match self {
    Box => "box"
    Document => "document"
    Storage => "storage"
    InputOutput => "input-output"
    Decision => "decision"
    Manual => "manual-operation"
    Trapezoid => "trapezoid"
    Ellipse => "ellipse"
  }
}

///|
fn special_box_path(kind : BoxKind, points : Array[Point]) -> (String, String)? {
  guard points.length() == 4 &&
    kind
    is (Document
    | Storage
    | InputOutput
    | Decision
    | Manual
    | Trapezoid
    | Ellipse) else {
    return None
  }
  let mut l = points[0].x
  let mut r = l
  let mut t = points[0].y
  let mut b = t
  for p in points {
    l = l.min(p.x)
    r = r.max(p.x)
    t = t.min(p.y)
    b = b.max(p.y)
  }
  let w = r - l
  let h = b - t
  let cx = (l + r) / 2.0
  let cy = (t + b) / 2.0
  let offset = CELL_WIDTH.to_double() / 2.0
  match kind {
    Document =>
      Some(
        (
          "M\{l} \{t} H\{r} V\{b} Q\{cx + w / 6.0} \{b - h / 8.0} \{cx} \{b} Q\{cx - w / 6.0} \{b + h / 8.0} \{l} \{b} Z",
          "",
        ),
      )
    Storage => {
      let inset = w / 6.0
      let top = CELL_HEIGHT.to_double() / 2.0
      let base = CELL_HEIGHT.to_double() * 10.0 / 14.0
      Some(
        (
          "M\{l} \{t} C\{l + inset} \{t - top} \{r - inset} \{t - top} \{r} \{t} V\{b} C\{r - inset} \{b + base} \{l + inset} \{b + base} \{l} \{b} Z",
          "M\{l} \{t} C\{l + inset} \{t + top} \{r - inset} \{t + top} \{r} \{t}",
        ),
      )
    }
    InputOutput =>
      Some(
        (
          "M\{l + offset} \{t} H\{r + offset} L\{r - offset} \{b} H\{l - offset} Z",
          "",
        ),
      )
    Decision => Some(("M\{l} \{cy} L\{cx} \{t} \{r} \{cy} \{cx} \{b} Z", ""))
    Manual | Trapezoid => {
      let s = if kind is Manual { -offset } else { offset }
      Some(("M\{l + s} \{t} H\{r - s} L\{r + s} \{b} H\{l - s} Z", ""))
    }
    Ellipse =>
      Some(
        (
          "M\{l} \{cy} A\{w / 2.0} \{h / 2.0} 0 1 1 \{r} \{cy} A\{w / 2.0} \{h / 2.0} 0 1 1 \{l} \{cy} Z",
          "",
        ),
      )
    Box => None
  }
}

///|
fn box_path(grid : Grid, face : Face, opts : Options) -> (String, String) {
  let points = box_points(grid, face, opts.separate)
  match special_box_path(face.kind, points) {
    Some(path) => path
    None =>
      (
        path_d(
          points,
          face.sides.map(side => rounded_cell(grid, side.start.cell, opts.round)),
          true,
        ),
        "",
      )
  }
}

///|
fn connector_path(grid : Grid, connector : Connector, round : Bool) -> String {
  let cells = connector.cells
  let points : Array[Point] = []
  let rounded = []
  let n = cells.length()
  for i, cell in cells {
    let point = grid.point(cell)
    if i == 0 {
      points.push(connector_end(grid, point, cell, connector.start_out))
      rounded.push(false)
    }
    if i + 1 == n {
      points.push(connector_end(grid, point, cell, connector.end_out))
      rounded.push(false)
    } else if i > 0 && cells[i + 1] - cell != cell - cells[i - 1] {
      points.push(point)
      rounded.push(rounded_cell(grid, cell, round))
    }
  }
  path_d(points, rounded, false)
}

///|
fn connector_end(
  grid : Grid,
  point : Point,
  cell : Int32,
  direction : Int32?,
) -> Point {
  match direction {
    None => point
    Some(dir) => {
      let next = grid.step(cell, dir)
      let distance = if grid.connected(next) { 1.0 } else { 0.5 }
      point.shift(
        dir,
        CELL_WIDTH.to_double() * distance,
        CELL_HEIGHT.to_double() * distance,
      )
    }
  }
}

///|
fn dash_attributes(dashed : Bool) -> Array[(String, String)] {
  if dashed {
    [
      ("stroke-dasharray", (cell_min() / 2.0).to_string()),
      ("stroke-linecap", "butt"),
    ]
  } else {
    []
  }
}

///|
fn draw_arrow(
  writer : @svg.XmlWriter,
  point : Point,
  direction : Int32,
  ink : String,
) -> Unit {
  let x = CELL_WIDTH.to_double() / 2.0
  let y = CELL_HEIGHT.to_double() / 2.0
  let tip = point.shift(direction, x, y)
  let back = point.shift(opposite(direction), x, y)
  let a = back.shift((direction + 1) % DIRECTIONS, x, y)
  let b = back.shift((direction + DIRECTIONS - 1) % DIRECTIONS, x, y)
  writer.empty("polygon", attributes=[
    ("class", "ditaa-arrow"),
    ("points", "\{tip.markup()} \{a.markup()} \{b.markup()}"),
    ("fill", ink),
    ("stroke", "none"),
  ])
}

///|
pub fn DitaaDiagram::render_svg(
  self : DitaaDiagram,
  color_scheme~ : @style.ColorScheme,
) -> String {
  let grid = self.grid
  let options = self.options
  let width = grid.width * CELL_WIDTH
  let height = grid.height * CELL_HEIGHT
  let writer = @svg.XmlWriter::new()
  writer.open(
    "svg",
    attributes=@svg.svg_root_attributes(
      (width.to_double() * options.scale).round().to_int().max(1),
      (height.to_double() * options.scale).round().to_int().max(1),
      "0 0 \{width} \{height}",
      "Ditaa diagram",
    ),
  )
  let defaults = @style.ColorScheme::default()
  let box_fill = if color_scheme.node == defaults.node {
    WHITE
  } else {
    color_scheme.node
  }
  let canvas = if color_scheme.canvas == defaults.canvas &&
    color_scheme.text == defaults.text &&
    color_scheme.line == defaults.line &&
    color_scheme.node == defaults.node {
    WHITE
  } else {
    color_scheme.canvas
  }
  let ink = if color_scheme.line == defaults.line {
    defaults.text
  } else {
    color_scheme.line
  }
  if !options.transparent {
    writer.empty(
      "rect",
      attributes=@svg.background_rect_attributes(
        width,
        height,
        canvas,
        class_name="ditaa-background",
      ),
    )
  }
  let paths = self.faces.map(face => box_path(grid, face, options))
  if options.shadows {
    let offset = cell_min() / 3.333
    writer.open("g", attributes=[
      ("class", "ditaa-shadows"),
      ("fill", "#969696"),
      ("style", "filter:blur(1.5px)"),
      ("transform", "translate(\{offset} \{offset})"),
    ])
    for i, face in self.faces {
      if !face.dashed {
        writer.empty("path", attributes=[("d", paths[i].0)])
      }
    }
    writer.close()
  }
  writer.open("g", attributes=[
    ("stroke", ink),
    ("stroke-width", (cell_min() / 10.0).to_string()),
    ("stroke-linecap", "round"),
    ("stroke-linejoin", "round"),
  ])
  for i, face in self.faces {
    let (d, detail) = paths[i]
    let fill = if face.dashed {
      "none"
    } else {
      face.color.map_or(box_fill, color => color.value)
    }
    writer.empty(
      "path",
      attributes=[
        ("class", "ditaa-shape"),
        ("data-shape", face.kind.name()),
        ("d", d),
        ("fill", fill),
        ..dash_attributes(face.dashed),
      ],
    )
    if detail != "" {
      writer.empty(
        "path",
        attributes=[
          ("class", "ditaa-shape-detail"),
          ("d", detail),
          ("fill", "none"),
          ..dash_attributes(face.dashed),
        ],
      )
    }
  }
  for connector in self.connectors {
    writer.empty(
      "path",
      attributes=[
        ("class", "ditaa-connector"),
        ("d", connector_path(grid, connector, options.round)),
        ("fill", "none"),
        ..dash_attributes(connector.dashed),
      ],
    )
  }
  for cell in 0..<grid.cells.length() {
    if grid.arrow(cell) is Some(direction) {
      draw_arrow(writer, grid.point(cell), direction, ink)
    } else if grid.point_marker(cell) {
      let point = grid.point(cell)
      writer.empty("circle", attributes=[
        ("class", "ditaa-point"),
        ("cx", point.x.to_string()),
        ("cy", point.y.to_string()),
        ("r", (cell_min() * 0.35).to_string()),
        ("fill", box_fill),
      ])
    }
  }
  writer.close()
  writer.open("g", attributes=[
    ("font-family", "sans-serif"),
    ("font-size", CELL_HEIGHT.to_string()),
    ("font-weight", "bold"),
    ("dominant-baseline", "central"),
    ("text-anchor", "middle"),
    ("fill", color_scheme.text),
  ])
  for label in self.labels {
    let x = (label.start + label.end).to_double() * CELL_WIDTH.to_double() / 2.0
    let y = (label.row.to_double() + 0.5) * CELL_HEIGHT.to_double()
    writer.text(
      "text",
      label.text,
      attributes=[
        ("x", x.to_string()),
        ("y", y.to_string()),
        ..if label.dark_fill {
          [("fill", WHITE)]
        } else {
          []
        },
      ],
    )
  }
  writer.close()
  writer.close()
  writer.to_string()
}
