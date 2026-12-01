///|
const NORTH : Int32 = 1

///|
const SOUTH : Int32 = 2

///|
const WEST : Int32 = 4

///|
const EAST : Int32 = 8

///|
priv struct Cell {
  node : Node?
  ports : Int32
}

///|
pub struct BpmDiagram {
  priv rows : Array[Map[Int32, Cell]]
  priv cols : Int32
}

///|
fn add_port(
  rows : Array[Map[Int32, Cell]],
  row : Int32,
  col : Int32,
  port : Int32,
) -> Unit {
  let cell = rows[row].get(col).unwrap_or({ node: None, ports: 0, })
  rows[row][col] = { ..cell, ports: cell.ports | port, }
}

///|
fn route(
  rows : Array[Map[Int32, Cell]],
  source : Positioned,
  target : Positioned,
  horizontal_first : Bool,
  line : Int32,
) -> Unit raise @tokenizer.ParseError {
  let mut row = source.row
  let mut col = source.col
  while row != target.row || col != target.col {
    let across = col != target.col && (row == target.row || horizontal_first)
    let (next_row, next_col, exit, entry) = if across {
      if col < target.col {
        (row, col + 1, EAST, WEST)
      } else {
        (row, col - 1, WEST, EAST)
      }
    } else if row < target.row {
      (row + 1, col, SOUTH, NORTH)
    } else {
      (row - 1, col, NORTH, SOUTH)
    }
    if (next_row != target.row || next_col != target.col) &&
      rows[next_row].get(next_col) is Some(cell) &&
      cell.node is Some(_) {
      raise @tokenizer.SyntaxError(
        line, "BPM connection crosses another element",
      )
    }
    add_port(rows, row, col, exit)
    add_port(rows, next_row, next_col, entry)
    row = next_row
    col = next_col
  }
}

///|
fn mergeable(above : Cell, below : Cell) -> Bool {
  let vertical = NORTH | SOUTH
  match (above.node, below.node) {
    (Some(_), Some(_)) => false
    (Some(_), None) => below.ports == vertical
    (None, Some(_)) => above.ports == vertical || above.ports == (SOUTH | WEST)
    (None, None) =>
      above.ports == vertical &&
      (
        below.ports == vertical ||
        below.ports == (NORTH | EAST) ||
        below.ports == (NORTH | WEST)
      )
  }
}

///|
fn merge_rows(above : Map[Int32, Cell], below : Map[Int32, Cell]) -> Bool {
  for col, cell in below {
    if above.get(col) is Some(other) && !mergeable(other, cell) {
      return false
    }
  }
  for col, cell in below {
    match above.get(col) {
      Some(other) if other.node is Some(_) => ()
      Some(other) if cell.node is Some(_) && other.ports == (SOUTH | WEST) =>
        above[col] = {
          ..cell,
          ports: (cell.ports & (SOUTH | EAST | WEST)) | WEST,
        }
      _ => above[col] = cell
    }
  }
  true
}

///|
fn Builder::grid(self : Builder) -> BpmDiagram raise @tokenizer.ParseError {
  let rows : Array[Map[Int32, Cell]] = Array::makei(self.rows, _ => Map([]))
  for entry in self.nodes {
    rows[entry.row][entry.col] = { node: Some(entry.node), ports: 0, }
  }
  let seen : Set[Int32] = Set([])
  for link in self.connections {
    guard link.source != link.target else {
      raise @tokenizer.SyntaxError(
        link.line,
        "BPM gateway cannot link to itself",
      )
    }
    let source = self.nodes[link.source]
    let target = self.nodes[link.target]
    // The first connection exits horizontally; later connections turn vertically.
    let first = !seen.contains(link.source)
    seen.insert(link.source)
    route(rows, source, target, first, link.line)
  }
  let compact : Array[Map[Int32, Cell]] = []
  for row in rows {
    if !row.is_empty() {
      if compact.last() is Some(above) && merge_rows(above, row) {
        continue
      }
      compact.push(row)
    }
  }
  { rows: compact, cols: self.cols, }
}
