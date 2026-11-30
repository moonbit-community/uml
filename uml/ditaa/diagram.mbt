///|
struct Options {
  separate : Bool
  shadows : Bool
  round : Bool
  transparent : Bool
  scale : Double
}

///|
fn parse_options(source : String) -> Options {
  let mut options = {
    separate: true,
    shadows: true,
    round: false,
    transparent: false,
    scale: 1.0,
  }
  let parts = source
    .replace(old="(", new=" ")
    .replace(old=")", new=" ")
    .replace_all(old=",", new=" ")
    .replace_all(old="\t", new=" ")
  for part in parts.split(" ") {
    options = match part.to_owned() {
      "-E" | "--no-separation" => { ..options, separate: false, }
      "-S" | "--no-shadows" => { ..options, shadows: false, }
      "-r" | "--round-corners" => { ..options, round: true, }
      "-T" | "--transparent" => { ..options, transparent: true, }
      token if token.strip_prefix("scale=") is Some(value) => {
        let scale = @string.parse_double(value) catch { _ => options.scale }
        if scale > 0.0 && scale <= 100.0 {
          { ..options, scale, }
        } else {
          options
        }
      }
      _ => options
    }
  }
  options
}

///|
struct Label {
  row : Int32
  start : Int32
  end : Int32
  text : String
  dark_fill : Bool
}

///|
pub struct DitaaDiagram {
  grid : Grid
  faces : Array[Face]
  connectors : Array[Connector]
  labels : Array[Label]
  options : Options
}

///|
fn containing_face(faces : Array[Face], grid : Grid, cell : Int32) -> Face? {
  for i in 0..<faces.length() {
    let face = faces[faces.length() - 1 - i]
    if face.contains(grid, cell) {
      return Some(face)
    }
  }
  None
}

///|
fn find_labels(grid : Grid, faces : Array[Face]) -> Array[Label] {
  let visible = grid.cells.copy()
  for cell, ch in grid.cells {
    if grid.color(cell) is Some(color) {
      if containing_face(faces, grid, cell) is Some(face) {
        face.color = Some(color)
      }
      for i in cell..<(cell + 4) {
        visible[i] = ' '
      }
    } else if grid.tag(cell) is Some((kind, size)) {
      if containing_face(faces, grid, cell) is Some(face) {
        face.kind = kind
      }
      for i in cell..<(cell + size) {
        visible[i] = ' '
      }
    } else if grid.arrow(cell) is Some(_) ||
      grid.point_marker(cell) ||
      (grid.ports[cell] != 0 && ch is ('-' | '=' | '|' | ':' | '/' | '\\')) ||
      (ch == '+' && grid.connected(cell)) {
      visible[cell] = ' '
    }
  }
  let labels = []
  for row in 0..<grid.height {
    let offset = row * grid.width
    let mut x = 0
    while x < grid.width {
      if visible[offset + x] == ' ' {
        x += 1
        continue
      }
      let start = x
      let text = StringBuilder()
      while x < grid.width {
        let ch = visible[offset + x]
        if ch == ' ' &&
          (
            grid.cells[offset + x] != ' ' ||
            x + 1 == grid.width ||
            visible[offset + x + 1] == ' '
          ) {
          break
        }
        text.write_char(ch)
        x += 1
      }
      let dark_fill = containing_face(faces, grid, offset + start).map_or(
        false,
        face => !face.dashed && face.color.map_or(false, color => color.dark),
      )
      labels.push({ row, start, end: x, text: text.to_string(), dark_fill, })
    }
  }
  labels
}

///|
pub fn parse(lines : Array[String], options : String) -> DitaaDiagram {
  let grid = Grid::new(lines)
  let (faces, closed) = find_faces(grid)
  let connectors = find_connectors(grid, closed)
  let labels = find_labels(grid, faces)
  { grid, faces, connectors, labels, options: parse_options(options), }
}
