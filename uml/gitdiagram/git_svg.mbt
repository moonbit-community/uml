///|
const GIT_RANK_SEP : String = "0.35"

///|
const GIT_ARROW_SIZE : String = "0.7"

///|
const GIT_ARROW_HALF_WIDTH : Double = 0.4

///|
const GIT_ARROW_NOTCH : Double = 0.3

///|
const GIT_NODE_RADIUS : Double = 4.0

///|
const GIT_NODE_STROKE : Double = 1.5

///|
const GIT_EDGE_DASH : Double = 2.0

///|
const GIT_NODE_PADDING_X : Double = 4.0

///|
const GIT_NODE_PADDING_Y : Double = 1.0

///|
const GIT_CANVAS_PADDING : Double = 5.0

///|
const GIT_COMMIT_FONT_SIZE : Int32 = 15

///|
const GIT_REF_FONT_SIZE : Int32 = 13

///|
fn git_class(name : String) -> @graphics.Metadata {
  { ..Default::default(), class_name: Some(name), }
}

///|
fn git_label(
  graphic : @graphics.Graphic,
  label : String,
  x : Double,
  y : Double,
  font : @metrics.FontMetrics,
  ink : String,
  class_name : String,
  anchor~ : @graphics.TextAnchor = Middle,
) -> Unit {
  graphic
  .with_style({ ..Default::default(), fill: Color(ink), })
  .draw(
    StyledText(
      {
        text: label,
        position: { x, y: y + font.ascent.to_double(), },
        advance: None,
        anchor,
        font_size: font.font_size.to_double(),
        font_family: Some(font.font_family),
        strike: false,
      },
      { ..Default::default(), weight: Some(font.font_weight), },
    ),
    metadata=git_class(class_name),
  )
}

///|
fn ref_height(block : CommitBlock, font : @metrics.FontMetrics) -> Double {
  if block.refs is Some(_) {
    font.line_height.to_double()
  } else {
    0.0
  }
}

///|
fn draw_block(
  graphic : @graphics.Graphic,
  block : CommitBlock,
  size : @graphics.Size,
  commit_font : @metrics.FontMetrics,
  ref_font : @metrics.FontMetrics,
  colors : @style.ColorScheme,
) -> Unit {
  graphic.group(git_class("git-node"), graphic => {
    let offset = ref_height(block, ref_font)
    graphic
    .with_style({
      ..Default::default(),
      fill: None,
      stroke: Color(colors.line),
      stroke_width: Some(GIT_NODE_STROKE),
    })
    .draw(
      Rectangle(
        origin={ x: 0.0, y: offset, },
        width=size.width,
        height=size.height - offset,
        rx=Some(GIT_NODE_RADIUS),
        ry=Some(GIT_NODE_RADIUS),
      ),
      metadata=git_class("git-box"),
    )
    let center_x = size.width / 2.0
    if block.refs is Some(label) {
      git_label(
        graphic,
        label,
        0.0,
        0.0,
        ref_font,
        colors.text,
        "git-ref",
        anchor=Start,
      )
    }
    let line_height = commit_font.line_height.to_double()
    let labels_y = (
        size.height + offset - block.labels.length().to_double() * line_height
      ) /
      2.0
    for index, label in block.labels {
      git_label(
        graphic,
        label,
        center_x,
        labels_y + index.to_double() * line_height,
        commit_font,
        colors.text,
        "git-commit",
      )
    }
  })
}

///|
fn draw_parent_link(
  graphic : @graphics.Graphic,
  edge : @graphviz.GraphvizEdge,
  child : String,
  parent : String,
  ink : String,
) -> Unit {
  graphic.group(
    { ..git_class("git-link"), data: [("child", child), ("parent", parent)], },
    graphic => {
      let line = graphic.with_style({
        ..Default::default(),
        fill: None,
        stroke: Color(ink),
        dash: Some([GIT_EDGE_DASH, GIT_EDGE_DASH]),
      })
      let arrow = graphic.with_style({
        ..Default::default(),
        fill: Color(ink),
        stroke: Color(ink),
      })
      for spline in edge.splines {
        guard spline.points.last() is Some(last) else { continue }
        let path = @graphics.spline_segments(
          spline.points.map(point => point.pair()),
        )
        line.draw(Path(path), metadata=git_class("git-edge"))
        if spline.arrow_end is Some(end) {
          let dx = end.x - last.x
          let dy = end.y - last.y
          arrow.draw(
            Polygon([
              {
                x: last.x - dy * GIT_ARROW_HALF_WIDTH,
                y: last.y + dx * GIT_ARROW_HALF_WIDTH,
              },
              {
                x: last.x + dx * GIT_ARROW_NOTCH,
                y: last.y + dy * GIT_ARROW_NOTCH,
              },
              {
                x: last.x + dy * GIT_ARROW_HALF_WIDTH,
                y: last.y - dx * GIT_ARROW_HALF_WIDTH,
              },
              { x: end.x, y: end.y, },
            ]),
            metadata=git_class("git-arrow"),
          )
        }
      }
    },
  )
}

///|
pub fn GitDiagram::render_svg(
  self : GitDiagram,
  context : @style.RenderContext,
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
) -> String raise @dot_layout.DotLayoutError {
  let blocks = self.blocks()
  let commit_font = @metrics.FontMetrics::from_defaults(
    context.measurer,
    font_family="monospace",
    font_size=GIT_COMMIT_FONT_SIZE,
    font_weight=700,
  )
  let ref_font = @metrics.FontMetrics::from_defaults(
    context.measurer,
    font_size=GIT_REF_FONT_SIZE,
  )
  let graph = @cgraph.Graph::new(@cgraph.Directed, name="git", strict=false)
  graph.set_attr("ranksep", GIT_RANK_SEP)
  graph.set_attr("splines", "spline")
  let nodes = []
  let block_indices : Map[Int32, Int32] = Map([])
  for index, block in blocks {
    let mut label_width = block.refs.map_or(0, label => {
      ref_font.measure(label).width
    })
    for label in block.labels {
      label_width = label_width.max(commit_font.measure(label).width)
    }
    let width = label_width.to_double() + 2.0 * GIT_NODE_PADDING_X
    let height = ref_height(block, ref_font) +
      block.labels.length().to_double() * commit_font.line_height.to_double() +
      2.0 * GIT_NODE_PADDING_Y
    let node = graph.node("commit\{index}")
    @graphviz.set_fixed_node_size(node, width, height)
    block_indices[node.id] = index
    nodes.push(node)
  }
  let links = []
  let edge_indices : Map[Int32, Int32] = Map([])
  for index, block in blocks {
    for parent in block.parents {
      let edge = graph.edge(nodes[index], nodes[parent])
      edge.set_attr("arrowsize", GIT_ARROW_SIZE)
      edge.set_attr("arrowhead", "normal")
      edge_indices[edge.id()] = links.length()
      links.push((index, parent))
    }
  }
  let layout = @dot_layout.layout_dot(
    graph,
    text_context=context.graphviz_context,
  )
  let bbox = layout.bbox
  let width = (bbox.urx - bbox.llx + 2.0 * GIT_CANVAS_PADDING).ceil().to_int()
  let height = (bbox.ury - bbox.lly + 2.0 * GIT_CANVAS_PADDING).ceil().to_int()
  let document = @svg.SvgDocument::new(
    width,
    height,
    "Git diagram",
    color_scheme.canvas,
    ref_font.font_family,
    "\{ref_font.font_size}px",
  )
  let graphic = document
    .graphic()
    .translated(GIT_CANVAS_PADDING, GIT_CANVAS_PADDING)
  for placement in layout.nodes {
    let index = block_indices[placement.node.id]
    let (x, y, width, height) = @graphviz.graphviz_node_rect(placement, bbox)
    draw_block(
      graphic.translated(x, y),
      blocks[index],
      { width, height, },
      commit_font,
      ref_font,
      color_scheme,
    )
  }
  for edge in @graphviz.graphviz_edges(layout, edge_indices, bbox) {
    let (child, parent) = links[edge.index]
    draw_parent_link(
      graphic,
      edge,
      blocks[child].labels.last().unwrap(),
      blocks[parent].labels[0],
      color_scheme.line,
    )
  }
  document.to_string()
}
