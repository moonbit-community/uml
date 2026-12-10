///|
const CHEN_FONT : String = "sans-serif"

///|
const CHEN_FONT_SIZE : Int32 = 14

///|
const ENTITY_PADDING : Double = 20.0

///|
const DIAMOND_PADDING : Double = 10.0

///|
const ELLIPSE_PADDING : Double = 6.0

///|
const DOUBLE_INSET : Double = 3.0

///|
const DIAMOND_DOUBLE_INSET : Double = 10.0

///|
const SPECIALIZATION_DIAMETER : Double = 25.0

///|
const CANVAS_MARGIN : Double = 6.0

///|
fn Item::size(self : Item, font : @metrics.FontMetrics) -> (Double, Double) {
  let width = font.measure(self.label).width.to_double().max(1.0)
  let height = font.line_height.to_double()
  match self.kind {
    Specialization => (SPECIALIZATION_DIAMETER, SPECIALIZATION_DIAMETER)
    Entity => (width + ENTITY_PADDING, height + ENTITY_PADDING)
    Relationship => {
      let w = width + 2.0 * height + DIAMOND_PADDING * 5.0.sqrt()
      (w, w / 2.0)
    }
    Attribute => {
      let ratio = (height / width).clamp(min=0.2, max=0.8)
      let h = height / ratio
      let w = (h * h + width * width).sqrt()
      (w + ELLIPSE_PADDING, w * ratio + ELLIPSE_PADDING)
    }
  }
}

///|
fn Kind::shape(self : Kind) -> String {
  match self {
    Entity => "box"
    Relationship => "diamond"
    Attribute | Specialization => "ellipse"
  }
}

///|
fn Item::double_border(self : Item) -> Bool {
  match self.kind {
    Entity => self.decorations.contains("<<weak>>")
    Relationship => self.decorations.contains("<<identifying>>")
    Attribute => self.decorations.contains("<<multi>>")
    Specialization => false
  }
}

///|
fn render_shape(
  writer : @svg.XmlWriter,
  kind : Kind,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  attrs : Array[(String, String)],
) -> Unit {
  let cx = x + width / 2.0
  let cy = y + height / 2.0
  match kind {
    Entity =>
      writer.empty(
        "rect",
        attributes=[
          ..attrs,
          ("x", x.to_string()),
          ("y", y.to_string()),
          ("width", width.to_string()),
          ("height", height.to_string()),
        ],
      )
    Relationship =>
      writer.empty(
        "polygon",
        attributes=[
          ..attrs,
          (
            "points",
            "\{x},\{cy} \{cx},\{y} \{x + width},\{cy} \{cx},\{y + height}",
          ),
        ],
      )
    Attribute | Specialization =>
      writer.empty(
        "ellipse",
        attributes=[
          ..attrs,
          ("cx", cx.to_string()),
          ("cy", cy.to_string()),
          ("rx", (width / 2.0).to_string()),
          ("ry", (height / 2.0).to_string()),
        ],
      )
  }
}

///|
fn label(
  writer : @svg.XmlWriter,
  value : String,
  x : Double,
  y : Double,
  ink : String,
  class_name : String,
  underlined~ : Bool = false,
) -> Unit {
  writer.text(
    "text",
    value,
    attributes=[
      ("class", class_name),
      ("x", x.to_string()),
      ("y", y.to_string()),
      ("text-anchor", "middle"),
      ("fill", ink),
      ..if underlined {
        [("text-decoration", "underline")]
      } else {
        []
      },
    ],
  )
}

///|
fn draw_item(
  writer : @svg.XmlWriter,
  item : Item,
  rect : (Double, Double, Double, Double),
  font : @metrics.FontMetrics,
  scheme : @style.ColorScheme,
) -> Unit {
  let (left, top, width, height) = rect
  let x = left + CANVAS_MARGIN
  let y = top + CANVAS_MARGIN
  let stroke = @svg.svg_color(item.colors.stroke, scheme.line)
  let fill = @svg.svg_color(item.colors.fill, scheme.node)
  let derived = item.kind is Attribute &&
    item.decorations.contains("<<derived>>")
  let kind_name = match item.kind {
    Entity => "chen-entity"
    Relationship => "chen-relationship"
    Attribute => "chen-attribute"
    Specialization => "chen-specialization"
  }
  writer.open("g", attributes=[("class", kind_name), ("data-name", item.name)])
  let paint = [
    ("stroke", stroke),
    ("stroke-width", "0.5"),
    ..if derived {
      [("stroke-dasharray", "10 10")]
    } else {
      []
    },
  ]
  render_shape(
    writer,
    item.kind,
    x,
    y,
    width,
    height,
    [..paint, ("fill", fill)],
  )
  if item.double_border() {
    let inset_x = if item.kind is Relationship {
      DIAMOND_DOUBLE_INSET
    } else {
      DOUBLE_INSET
    }
    let inset_y = if item.kind is Relationship {
      inset_x / 2.0
    } else {
      inset_x
    }
    render_shape(
      writer,
      item.kind,
      x + inset_x,
      y + inset_y,
      width - 2.0 * inset_x,
      height - 2.0 * inset_y,
      [..paint, ("fill", "none")],
    )
  }
  label(
    writer,
    item.label,
    x + width / 2.0,
    y + (height - font.line_height.to_double()) / 2.0 + font.ascent.to_double(),
    scheme.text,
    "chen-label",
    underlined=item.kind is Attribute && item.decorations.contains("<<key>>"),
  )
  writer.close()
}

///|
fn draw_link(
  writer : @svg.XmlWriter,
  diagram : ChenDiagram,
  edge : @graphviz.GraphvizEdge,
  font : @metrics.FontMetrics,
  scheme : @style.ColorScheme,
) -> Unit {
  let link = diagram.links[edge.index]
  let source = diagram.items[link.source].name
  let target = diagram.items[link.target].name
  let stroke = @svg.svg_color(link.stroke, scheme.line)
  writer.open("g", attributes=[
    ("class", "chen-link"),
    ("data-from", source),
    ("data-to", target),
  ])
  for spline in edge.splines {
    writer.empty("path", attributes=[
      (
        "d",
        @svg.spline_path_data(
          spline.points.map(point => {
            (point.x + CANVAS_MARGIN, point.y + CANVAS_MARGIN)
          }),
        ),
      ),
      ("stroke", stroke),
      ("stroke-width", if link.total { "2" } else { "1" }),
      ("fill", "none"),
    ])
  }
  if link.middle is Some(mark) {
    draw_middle(writer, edge, mark, stroke)
  }
  if edge.label is Some(point) && link.label is Some(value) {
    label(
      writer,
      value,
      point.x + CANVAS_MARGIN,
      point.y +
      CANVAS_MARGIN +
      font.ascent.to_double() -
      font.line_height.to_double() / 2.0,
      scheme.text,
      "chen-cardinality",
    )
  }
  writer.close()
}

///|
pub fn ChenDiagram::render_svg(
  self : ChenDiagram,
  context : @style.RenderContext,
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
) -> String raise @dot_layout.DotLayoutError {
  let font = @metrics.FontMetrics::from_defaults(
    context.measurer,
    font_family=CHEN_FONT,
    font_size=CHEN_FONT_SIZE,
    line_height=CHEN_FONT_SIZE,
  )
  let graph = @cgraph.Graph::new(@cgraph.Directed, name="chen", strict=false)
  graph.set_attr("rankdir", if self.left_to_right { "LR" } else { "TB" })
  graph.set_attr("splines", "spline")
  let nodes = []
  let node_indices : Map[Int32, Int32] = Map([])
  for index, item in self.items {
    let (width, height) = item.size(font)
    let node = graph.node("chen\{index}")
    @graphviz.set_fixed_node_size(node, width, height, shape=item.kind.shape())
    node_indices[node.id] = index
    nodes.push(node)
  }
  let edge_indices : Map[Int32, Int32] = Map([])
  for index, link in self.links {
    let edge = graph.edge(nodes[link.source], nodes[link.target])
    edge.set_attr("dir", "none")
    edge.set_attr("minlen", link.rank_gap.to_string())
    if link.label is Some(value) {
      edge.set_attr("label", value)
      edge.set_attr("fontname", CHEN_FONT)
      edge.set_attr("fontsize", CHEN_FONT_SIZE.to_string())
    }
    edge_indices[edge.id()] = index
  }
  let layout = @dot_layout.layout_dot(
    graph,
    text_context=context.graphviz_context,
  )
  let bounds = layout.bbox
  let doc = @svg.SvgDocument::new(
    (bounds.urx - bounds.llx + 2.0 * CANVAS_MARGIN).ceil().to_int(),
    (bounds.ury - bounds.lly + 2.0 * CANVAS_MARGIN).ceil().to_int(),
    "Chen diagram",
    color_scheme.canvas,
    CHEN_FONT,
    "\{CHEN_FONT_SIZE}px",
  )
  let writer = doc.writer()
  for node in layout.nodes {
    let item = self.items[node_indices[node.node.id]]
    draw_item(
      writer,
      item,
      @graphviz.graphviz_node_rect(node, bounds),
      font,
      color_scheme,
    )
  }
  for edge in @graphviz.graphviz_edges(layout, edge_indices, bounds) {
    draw_link(writer, self, edge, font, color_scheme)
  }
  doc.to_string()
}
