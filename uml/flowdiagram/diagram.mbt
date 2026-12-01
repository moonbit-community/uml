///|
priv enum Direction {
  North
  South
  East
  West
}

///|
fn Direction::parse(value : String) -> Direction? {
  match value.to_lower() {
    "n" => Some(North)
    "s" => Some(South)
    "e" => Some(East)
    "w" => Some(West)
    _ => None
  }
}

///|
fn Direction::opposite(self : Direction) -> Direction {
  match self {
    North => South
    South => North
    East => West
    West => East
  }
}

///|
#derive(Eq)
priv struct GridPoint {
  col : Int32
  row : Int32
}

///|
fn GridPoint::step(self : GridPoint, direction : Direction) -> GridPoint {
  match direction {
    North => { ..self, row: self.row - 1, }
    South => { ..self, row: self.row + 1, }
    East => { ..self, col: self.col + 1, }
    West => { ..self, col: self.col - 1, }
  }
}

///|
priv struct Tile {
  label : String
  mut point : GridPoint
}

///|
priv struct Link {
  source : Int32
  target : Int32
  direction : Direction
}

///|
pub struct FlowDiagram {
  priv tiles : Array[Tile]
  priv links : Array[Link]
}

///|
fn identifier(c : Char) -> Bool {
  c.is_ascii_alphabetic() || c.is_ascii_digit() || c == '_'
}

///|
fn parse_line(
  source : String,
  line : Int32,
) -> (Direction, String, String?) raise @tokenizer.ParseError {
  let cursor = @tokenizer.Cursor::new(source)
  let first = cursor.take_while(identifier)
  let first_space = cursor.consume_inline_space1()
  cursor.skip_inline_spaces()
  let (direction, id, label_space) = if first_space &&
    Direction::parse(first) is Some(direction) &&
    cursor.peek() is Some(c) &&
    identifier(c) {
    let id = cursor.take_while(identifier)
    (direction, id, cursor.consume_inline_space1())
  } else {
    (South, first, first_space)
  }
  guard !id.is_empty() else {
    raise @tokenizer.SyntaxError(line, "expected a flow tile id")
  }
  if cursor.is_eof() {
    return (direction, id, None)
  }
  guard label_space else {
    raise @tokenizer.SyntaxError(line, "expected a space before the tile label")
  }
  cursor.skip_inline_spaces()
  guard cursor.take_quoted_value() is Some(label) && cursor.is_eof() else {
    raise @tokenizer.SyntaxError(line, "expected a quoted flow tile label")
  }
  (direction, id, Some(label))
}

///|
fn connect(
  diagram : FlowDiagram,
  source : Int32,
  target : Int32,
  direction : Direction,
  line : Int32,
) -> Unit raise @tokenizer.ParseError {
  let from = diagram.tiles[source].point
  let to = diagram.tiles[target].point
  guard source == target ||
    from.step(direction) == to ||
    (direction is West && from.row == to.row) else {
    raise @tokenizer.SyntaxError(
      line, "flow link cannot reach the target on that side",
    )
  }
  diagram.links.push({ source, target, direction, })
}

///|
pub fn parse(lines : Array[String]) -> FlowDiagram raise @tokenizer.ParseError {
  let diagram : FlowDiagram = { tiles: [], links: [], }
  let ids : Map[String, Int32] = Map([])
  for index, raw in lines {
    let source = raw.trim()
    if source.is_empty() || source.has_prefix("'") {
      continue
    }
    let line = index + 1
    let (direction, id, label) = parse_line(source.to_owned(), line)
    let previous = diagram.tiles.length() - 1
    if label is Some(label) {
      guard !ids.contains(id) else {
        raise @tokenizer.SyntaxError(line, "duplicate flow tile id: \{id}")
      }
      let point = if previous < 0 {
        { col: 0, row: 0, }
      } else {
        diagram.tiles[previous].point.step(direction)
      }
      if diagram.tiles.any(tile => tile.point == point) {
        // Keep the proposed slot and shift its southeast quadrant as in TilesField.
        for tile in diagram.tiles {
          if tile.point.col >= point.col && tile.point.row >= point.row {
            tile.point = tile.point.step(East)
          }
        }
      }
      ids[id] = previous + 1
      diagram.tiles.push({ label, point, })
      if previous >= 0 {
        connect(diagram, previous, previous + 1, direction, line)
      }
    } else {
      guard previous >= 0 && ids.get(id) is Some(target) else {
        raise @tokenizer.SyntaxError(line, "unknown flow tile: \{id}")
      }
      connect(diagram, previous, target, direction, line)
    }
  }
  diagram
}
