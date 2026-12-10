///|
const MIDDLE_RADIUS : Double = 6.0

///|
const MIDDLE_ARM : Double = 10.0

///|
fn middle_pose(
  edge : @graphviz.GraphvizEdge,
) -> ((Double, Double), (Double, Double))? {
  guard edge.splines is [first, ..] &&
    first.points is [start, ..] &&
    edge.splines.last() is Some(last) &&
    last.points.last() is Some(end) else {
    return None
  }
  let mid_x = (start.x + end.x) / 2.0
  let mid_y = (start.y + end.y) / 2.0
  let mut best : ((Double, Double), (Double, Double), Double)? = None
  let consider = (x : Double, y : Double, dx : Double, dy : Double) => {
    let length = (dx * dx + dy * dy).sqrt()
    if length > 0.0 {
      let mx = x - mid_x
      let my = y - mid_y
      let score = mx * mx + my * my
      if best.map_or(true, current => score < current.2) {
        best = Some(((x, y), (dx / length, dy / length), score))
      }
    }
  }
  for spline in edge.splines {
    let points = spline.points
    guard points.length() > 1 else { continue }
    if (points.length() - 1) % 3 == 0 {
      for segment in 0..<((points.length() - 1) / 3) {
        let a = points[segment * 3]
        let b = points[segment * 3 + 1]
        let c = points[segment * 3 + 2]
        let d = points[segment * 3 + 3]
        consider(a.x, a.y, b.x - a.x, b.y - a.y)
        consider(
          (a.x + 3.0 * (b.x + c.x) + d.x) / 8.0,
          (a.y + 3.0 * (b.y + c.y) + d.y) / 8.0,
          d.x + c.x - b.x - a.x,
          d.y + c.y - b.y - a.y,
        )
        consider(d.x, d.y, d.x - c.x, d.y - c.y)
      }
    } else {
      for index in 1..<points.length() {
        let a = points[index - 1]
        let b = points[index]
        consider((a.x + b.x) / 2.0, (a.y + b.y) / 2.0, b.x - a.x, b.y - a.y)
      }
    }
  }
  best.map(value => (value.0, value.1))
}

///|
fn draw_middle(
  writer : @svg.XmlWriter,
  edge : @graphviz.GraphvizEdge,
  mark : MiddleMark,
  stroke : String,
) -> Unit {
  guard middle_pose(edge) is Some(((x, y), (along_x, along_y))) else { return }
  let is_subset = mark is Subset
  let sign = if is_subset { -1.0 } else { 1.0 }
  let dx = along_x * sign
  let dy = along_y * sign
  let r = MIDDLE_RADIUS
  let arm = -MIDDLE_ARM
  writer.empty("path", attributes=[
    ("class", if is_subset { "chen-subset" } else { "chen-superset" }),
    ("d", "M \{arm} \{r} H 0 A \{r} \{r} 0 0 0 0 \{-r} H \{arm}"),
    (
      "transform",
      "matrix(\{dx} \{dy} \{-dy} \{dx} \{x + CANVAS_MARGIN} \{y + CANVAS_MARGIN})",
    ),
    ("fill", "none"),
    ("stroke", stroke),
    ("stroke-width", "1.5"),
  ])
}
