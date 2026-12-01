///|
const INSET : Double = 10.0

///|
const DEFAULT_SIZE : Double = 100.0

///|
const DOCUMENT_MARGIN : Double = 10.0

///|
const FIRST_PORT : Double = 5.0

///|
const WIRE_SPACING : Double = 15.0

///|
const BUS_SPACING : Double = 25.0

///|
priv struct PrintPlacement {
  point : Point
  text : String
}

///|
priv struct Placement {
  mut point : Point
  mut parent : Int32
  mut width : Double
  mut height : Double
  prints : Array[PrintPlacement]
}

///|
fn Point::translated(self : Point, x : Double, y : Double) -> Point {
  { x: self.x + x, y: self.y + y, }
}

///|
fn print_lines(text : String) -> Array[String] {
  text
  .replace(old="\\n", new="\n")
  .split("\n")
  .map(StringView::to_owned)
  .to_array()
}

///|
fn WireDiagram::placements(
  self : WireDiagram,
  text_height : Double,
) -> Array[Placement] {
  let rows : Array[Placement] = Array::makei(self.components.length(), _ => {
    point: { x: 0.0, y: 0.0, },
    parent: 0,
    width: 0.0,
    height: 0.0,
    prints: [],
  })
  let mut index = rows.length() - 1
  while index >= 0 {
    let component = self.components[index]
    let row = rows[index]
    let mut cursor : Point = { x: INSET, y: INSET, }
    let mut pending : Int32? = None
    let mut width = 0.0
    let mut height = 0.0
    let mut children = false
    for instruction in component.instructions {
      match instruction {
        Place(child) => {
          let previous = pending.map_or(0.0, item => rows[item].height)
          cursor = cursor.translated(0.0, INSET + previous)
          let box = rows[child]
          box.point = cursor
          box.parent = index
          width = width.max(cursor.x + box.width + INSET)
          height = height.max(cursor.y + box.height + INSET)
          cursor = cursor.translated(0.0, INSET)
          pending = Some(child)
          children = true
        }
        NewColumn => {
          cursor = { x: width + INSET, y: INSET, }
          pending = None
        }
        Goto(point) => {
          cursor = point
          pending = None
        }
        Move(point) => cursor = cursor.translated(point.x, point.y)
        Print(text) => {
          let previous = pending.map_or(0.0, item => rows[item].height)
          cursor = cursor.translated(0.0, previous)
          row.prints.push({ point: cursor, text, })
          cursor = cursor.translated(
            0.0,
            print_lines(text).length().to_double() * text_height,
          )
          pending = None
        }
      }
    }
    if children {
      row.width = if component.width > 0.0 { component.width } else { width }
      row.height = if component.width > 0.0 { component.height } else { height }
    } else {
      row.width = if component.width > 0.0 {
        component.width
      } else {
        DEFAULT_SIZE
      }
      row.height = if component.height > 0.0 {
        component.height
      } else {
        DEFAULT_SIZE
      }
    }
    index -= 1
  }
  for index in 1..<rows.length() {
    let row = rows[index]
    let parent = rows[row.parent].point
    row.point = row.point.translated(parent.x, parent.y)
  }
  rows
}

///|
fn Placement::port(self : Placement, port : (Offset, Offset)?) -> Point {
  if port is Some((x, y)) {
    self.point.translated(
      x.relative * self.width + x.fixed,
      y.relative * self.height + y.fixed,
    )
  } else {
    self.point
  }
}

///|
priv struct Connection {
  link : Link
  start : Point
  length : Double
}

///|
fn WireDiagram::connections(
  self : WireDiagram,
  rows : Array[Placement],
) -> Array[Connection] {
  let horizontal : Array[Point?] = Array::make(rows.length(), None)
  let vertical : Array[Point?] = Array::make(rows.length(), None)
  let result = []
  for link in self.links {
    let source = rows[link.source]
    let target = rows[link.target].point
    let spacing = if link.bus { BUS_SPACING } else { WIRE_SPACING }
    let next = if link.vertical { vertical } else { horizontal }
    let start = if link.port is Some(_) {
      source.port(link.port)
    } else if next[link.source] is Some(previous) {
      previous
    } else if link.vertical {
      source.point.translated(FIRST_PORT, source.height)
    } else {
      source.point.translated(source.width, FIRST_PORT)
    }
    next[link.source] = Some(
      if link.vertical {
        start.translated(spacing, 0.0)
      } else {
        start.translated(0.0, spacing)
      },
    )
    let length = if link.vertical {
      target.y - start.y
    } else {
      target.x - start.x
    }
    result.push({ link, start, length, })
  }
  result
}
