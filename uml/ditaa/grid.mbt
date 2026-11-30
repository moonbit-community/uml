///|
const GRID_BORDER : Int32 = 2

///|
const TAB_SIZE : Int32 = 8

///|
const EAST : Int32 = 0

///|
const SOUTH : Int32 = 1

///|
const WEST : Int32 = 2

///|
const NORTH : Int32 = 3

///|
const DIRECTIONS : Int32 = 4

///|
fn opposite(direction : Int32) -> Int32 {
  (direction + DIRECTIONS / 2) % DIRECTIONS
}

///|
fn dx(direction : Int32) -> Int32 {
  if direction == EAST {
    1
  } else if direction == WEST {
    -1
  } else {
    0
  }
}

///|
fn dy(direction : Int32) -> Int32 {
  if direction == SOUTH {
    1
  } else if direction == NORTH {
    -1
  } else {
    0
  }
}

///|
struct Grid {
  width : Int32
  height : Int32
  cells : Array[Char]
  ports : Array[Int32]
}

///|
fn Grid::new(lines : Array[String]) -> Grid {
  let rows = lines.map(String::to_array)
  let mut height = rows.length()
  while height > 0 && rows[height - 1].all(Char::is_whitespace) {
    height -= 1
  }
  let mut indent = None
  for y in 0..<height {
    let mut leading = 0
    while leading < rows[y].length() && rows[y][leading] == ' ' {
      leading += 1
    }
    indent = Some(indent.map_or(leading, old => old.min(leading)))
  }
  let indent = indent.unwrap_or(0)
  let mut width = 0
  let expanded = []
  for y in 0..<height {
    let row = []
    for i in indent..<rows[y].length() {
      match rows[y][i] {
        '\t' =>
          for _ in 0..<(TAB_SIZE - row.length() % TAB_SIZE) {
            row.push(' ')
          }
        ch => if ch.to_int() >= 0x20 { row.push(ch) }
      }
    }
    width = width.max(row.length())
    expanded.push(row)
  }
  let width = width + 2 * GRID_BORDER
  let height = height + 2 * GRID_BORDER
  let cells = Array::make(width * height, ' ')
  for y, row in expanded {
    for x, ch in row {
      cells[(y + GRID_BORDER) * width + x + GRID_BORDER] = ch
    }
  }
  let ports = cells.map(ch => {
    match ch {
      '-' | '=' => (1 << EAST) | (1 << WEST)
      '|' | ':' => (1 << NORTH) | (1 << SOUTH)
      '+' | '*' => (1 << DIRECTIONS) - 1
      _ => 0
    }
  })
  let grid = { width, height, cells, ports, }
  for cell, ch in cells {
    if ch is ('A'..<='Z' | 'a'..<='z' | '0'..<='9') && grid.arrow(cell) is None {
      if cells[grid.step(cell, EAST)] is ('-' | '=') &&
        cells[grid.step(cell, WEST)] is ('-' | '=') {
        ports[cell] = (1 << EAST) | (1 << WEST)
      }
      if cells[grid.step(cell, NORTH)] is ('|' | ':') &&
        cells[grid.step(cell, SOUTH)] is ('|' | ':') {
        ports[cell] = ports[cell] | (1 << NORTH) | (1 << SOUTH)
      }
    }
  }
  // Choose / and \\ corner orientation from adjoining lines, not adjacent text.
  for cell, ch in cells {
    if ch != '/' && ch != '\\' {
      continue
    }
    for horizontal in [EAST, WEST] {
      let vertical = if (ch == '/') == (horizontal == EAST) {
        SOUTH
      } else {
        NORTH
      }
      if grid.admits(grid.step(cell, horizontal), opposite(horizontal)) &&
        grid.admits(grid.step(cell, vertical), opposite(vertical)) {
        ports[cell] = (1 << horizontal) | (1 << vertical)
        break
      }
    }
  }
  grid
}

///|
fn Grid::step(self : Grid, cell : Int32, direction : Int32) -> Int32 {
  cell + dy(direction) * self.width + dx(direction)
}

///|
fn Grid::admits(self : Grid, cell : Int32, direction : Int32) -> Bool {
  (self.ports[cell] & (1 << direction)) != 0
}

///|
fn Grid::links(self : Grid, cell : Int32, direction : Int32) -> Bool {
  self.admits(cell, direction) &&
  self.admits(self.step(cell, direction), opposite(direction))
}

///|
fn Grid::arrow(self : Grid, cell : Int32) -> Int32? {
  match self.cells[cell] {
    '>' => Some(EAST)
    '^' => Some(NORTH)
    '<' => Some(WEST)
    'v' | 'V' if self.cells[self.step(cell, NORTH)] is ('|' | ':') =>
      Some(SOUTH)
    _ => None
  }
}

///|
fn is_dashed(ch : Char) -> Bool {
  ch is ('=' | ':')
}

///|
fn Grid::connected(self : Grid, cell : Int32) -> Bool {
  for direction in 0..<DIRECTIONS {
    if self.links(cell, direction) {
      return true
    }
  }
  false
}

///|
fn Grid::point_marker(self : Grid, cell : Int32) -> Bool {
  self.cells[cell] == '*' && self.connected(cell)
}

///|
priv struct Color {
  value : String
  dark : Bool
}

///|
fn Grid::color(self : Grid, cell : Int32) -> Color? {
  guard self.cells[cell] == 'c' && cell % self.width + 3 < self.width else {
    return None
  }
  let code = "\{self.cells[cell + 1]}\{self.cells[cell + 2]}\{self.cells[cell + 3]}"
  let hex = match code {
    "GRE" => "9D9"
    "BLU" => "55B"
    "PNK" => "FAA"
    "RED" => "E32"
    "YEL" => "FF3"
    "BLK" => "000"
    _ => code
  }
  let mut brightest = 0
  for digit in hex {
    let value = match digit {
      '0'..<='9' => digit.to_int() - '0'.to_int()
      'A'..<='F' => digit.to_int() - 'A'.to_int() + 10
      _ => return None
    }
    brightest = brightest.max(value * 17)
  }
  Some({ value: "#" + hex, dark: brightest < 200, })
}

///|
priv enum BoxKind {
  Box
  Document
  Storage
  InputOutput
  Decision
  Manual
  Trapezoid
  Ellipse
}

///|
fn Grid::tag(self : Grid, cell : Int32) -> (BoxKind, Int32)? {
  guard self.cells[cell] == '{' && cell % self.width + 3 < self.width else {
    return None
  }
  match (self.cells[cell + 1], self.cells[cell + 2], self.cells[cell + 3]) {
    ('d', '}', _) => Some((Document, 3))
    ('s', '}', _) => Some((Storage, 3))
    ('c', '}', _) => Some((Decision, 3))
    ('o', '}', _) => Some((Ellipse, 3))
    ('i', 'o', '}') => Some((InputOutput, 4))
    ('m', 'o', '}') => Some((Manual, 4))
    ('t', 'r', '}') => Some((Trapezoid, 4))
    _ => None
  }
}
