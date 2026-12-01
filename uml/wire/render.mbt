///|
const WIRE_FONT : String = "sans-serif"

///|
const NAME_SIZE : Int32 = 12

///|
const TEXT_SIZE : Int32 = 10

///|
const NAME_INSET : Double = 5.0

///|
const NORMAL_HEAD : Double = 5.0

///|
const BUS_THICKNESS : Double = 10.0

///|
const BUS_HEAD : Double = 15.0

///|
const LINK_INSET : Double = 1.0

///|
const LABEL_INSET : Double = 4.0

///|
const SPOT_RADIUS : Double = 2.5

///|
fn wire_text(
  writer : @svg.XmlWriter,
  text : String,
  point : Point,
  font : @metrics.FontMetrics,
  color : String,
) -> Unit {
  for index, line in print_lines(text) {
    writer.text("text", line, attributes=[
      ("x", point.x.to_string()),
      (
        "y",
        (point.y +
        font.ascent.to_double() +
        index.to_double() * font.line_height.to_double()).to_string(),
      ),
      ("font-size", font.font_size.to_string()),
      ("fill", color),
      ("xml:space", "preserve"),
    ])
  }
}

///|
fn rect_attributes(
  point : Point,
  width : Double,
  height : Double,
) -> Array[(String, String)] {
  [
    ("x", point.x.to_string()),
    ("y", point.y.to_string()),
    ("width", width.to_string()),
    ("height", height.to_string()),
  ]
}

///|
fn Connection::point(
  self : Connection,
  along : Double,
  across : Double,
) -> Point {
  if self.link.vertical {
    self.start.translated(across, along)
  } else {
    self.start.translated(along, across)
  }
}

///|
fn draw_polygon(
  writer : @svg.XmlWriter,
  connection : Connection,
  points : Array[(Double, Double)],
  stroke : String,
  fill : String,
  class_name : String,
) -> Unit {
  let points = points
    .map(pair => {
      let point = connection.point(pair.0, pair.1)
      "\{point.x},\{point.y}"
    })
    .join(" ")
  writer.empty("polygon", attributes=[
    ("class", class_name),
    ("points", points),
    ("stroke", stroke),
    ("fill", fill),
  ])
}

///|
fn draw_wire_link(
  writer : @svg.XmlWriter,
  diagram : WireDiagram,
  connection : Connection,
  font : @metrics.FontMetrics,
  scheme : @style.ColorScheme,
) -> Unit {
  let link = connection.link
  let stroke = @svg.svg_color(link.color, scheme.text)
  let background = if scheme.canvas is ("transparent" | "none" | "") {
    "#FFFFFF"
  } else {
    scheme.canvas
  }
  let end = connection.length - LINK_INSET
  writer.open("g", attributes=[
    ("class", "wire-link"),
    ("data-from", diagram.components[link.source].path),
    ("data-to", diagram.components[link.target].path),
  ])
  if link.bus {
    let first = if link.backward { LINK_INSET + BUS_HEAD } else { LINK_INSET }
    let last = if link.forward { end - BUS_HEAD } else { end }
    let half = BUS_THICKNESS / 2.0
    draw_polygon(
      writer,
      connection,
      [
        ..if link.backward {
          [(LINK_INSET, half), (first, -half)]
        } else {
          []
        },
        (first, 0.0),
        (last, 0.0),
        ..if link.forward {
          [(last, -half), (end, half), (last, BUS_THICKNESS + half)]
        } else {
          []
        },
        (last, BUS_THICKNESS),
        (first, BUS_THICKNESS),
        ..if link.backward {
          [(first, BUS_THICKNESS + half)]
        } else {
          []
        },
      ],
      stroke,
      background,
      "wire-bus",
    )
  } else {
    let left = connection.point(LINK_INSET, 0.0)
    let right = connection.point(end, 0.0)
    writer.empty("line", attributes=[
      ("x1", left.x.to_string()),
      ("y1", left.y.to_string()),
      ("x2", right.x.to_string()),
      ("y2", right.y.to_string()),
      ("stroke", stroke),
    ])
    if link.forward {
      let head = end - LINK_INSET
      draw_polygon(
        writer,
        connection,
        [
          (head, 0.0),
          (head - NORMAL_HEAD, -NORMAL_HEAD),
          (head - NORMAL_HEAD, NORMAL_HEAD),
        ],
        stroke,
        stroke,
        "wire-arrow",
      )
    }
    if link.backward {
      let head = LINK_INSET + NORMAL_HEAD
      draw_polygon(
        writer,
        connection,
        [(LINK_INSET, 0.0), (head, -NORMAL_HEAD), (head, NORMAL_HEAD)],
        stroke,
        stroke,
        "wire-arrow",
      )
    }
  }
  if !link.vertical && !link.label.is_empty() {
    let lines = print_lines(link.label)
    let width = lines.fold(init=0.0, (max_width, line) => {
      max_width.max(font.measure(line).width.to_double())
    })
    let height = lines.length().to_double() * font.line_height.to_double()
    let x = if link.forward && !link.backward {
      LABEL_INSET
    } else if link.backward && !link.forward {
      connection.length - width - LABEL_INSET
    } else {
      (connection.length - width) / 2.0
    }
    let point = connection.start.translated(
      x,
      (if link.bus { BUS_THICKNESS / 2.0 } else { 0.0 }) - height / 2.0,
    )
    if !link.bus {
      writer.empty(
        "rect",
        attributes=[
          ..rect_attributes(point, width, height),
          ("fill", background),
        ],
      )
    }
    wire_text(writer, link.label, point, font, stroke)
  }
  writer.close()
}

///|
pub fn WireDiagram::render_svg(
  self : WireDiagram,
  context : @style.RenderContext,
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
) -> String {
  let label_font = @metrics.FontMetrics::from_defaults(
    context.measurer,
    font_family=WIRE_FONT,
    font_size=TEXT_SIZE,
    line_height=TEXT_SIZE,
  )
  let name_font = @metrics.FontMetrics::from_defaults(
    context.measurer,
    font_family=WIRE_FONT,
    font_size=NAME_SIZE,
    line_height=NAME_SIZE,
  )
  let rows = self.placements(label_font.line_height.to_double())
  let width = (rows[0].width + 2.0 * DOCUMENT_MARGIN).ceil().to_int()
  let height = (rows[0].height + 2.0 * DOCUMENT_MARGIN).ceil().to_int()
  let doc = @svg.SvgDocument::new(
    width,
    height,
    "Wire diagram",
    color_scheme.canvas,
    WIRE_FONT,
    "\{NAME_SIZE}px",
  )
  let writer = doc.writer()
  writer.open("g", attributes=[
    ("transform", "translate(\{DOCUMENT_MARGIN} \{DOCUMENT_MARGIN})"),
  ])
  for index in 1..<rows.length() {
    let row = rows[index]
    let component = self.components[index]
    writer.empty(
      "rect",
      attributes=[
        ..rect_attributes(row.point, row.width, row.height),
        ("class", "wire-component"),
        ("data-component", component.path),
        ("fill", @svg.svg_color(component.color, "none")),
        ("stroke", color_scheme.text),
      ],
    )
    wire_text(
      writer,
      component.name.replace(old="_", new=" "),
      row.point.translated(NAME_INSET, 0.0),
      name_font,
      color_scheme.text,
    )
  }
  for row in rows {
    for print in row.prints {
      wire_text(
        writer,
        print.text,
        row.point.translated(print.point.x, print.point.y),
        label_font,
        color_scheme.text,
      )
    }
  }
  for spot in self.spots {
    let point = rows[spot.component]
      .port(spot.port)
      .translated(LINK_INSET / 2.0, LINK_INSET / 2.0)
    let color = @svg.svg_color(spot.color, "#FF0000")
    writer.empty("circle", attributes=[
      ("class", "wire-spot"),
      ("cx", point.x.to_string()),
      ("cy", point.y.to_string()),
      ("r", SPOT_RADIUS.to_string()),
      ("stroke", color),
      ("fill", color),
    ])
  }
  let connections = self.connections(rows)
  for vertical in [false, true] {
    for connection in connections {
      if connection.link.vertical == vertical {
        draw_wire_link(writer, self, connection, label_font, color_scheme)
      }
    }
  }
  writer.close()
  doc.to_string()
}
