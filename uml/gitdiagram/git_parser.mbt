///|
priv struct Commit {
  name : String
  refs : String?
  parents : Array[Int32]
}

///|
pub struct GitDiagram {
  priv commits : Array[Commit]
}

///|
priv struct GridRow {
  lanes : ArrayView[Char]
  marker : (Int32, Int32)? // (column, commit index)
}

///|
priv struct Cursor {
  col : Int32
  row : Int32
}

///|
fn Cursor::shift(self : Cursor, dx : Int32, dy : Int32) -> Cursor {
  { col: self.col + dx, row: self.row + dy, }
}

///|
fn lane_matches(grid : Array[GridRow], at : Cursor, pattern : String) -> Bool {
  guard at.col >= 0 && at.row < grid.length() else { return false }
  let lanes = grid[at.row].lanes
  let mut col = at.col
  for char in pattern {
    // Git logs pasted into diagrams often lose trailing blanks.
    let cell = if col < lanes.length() { lanes[col] } else { ' ' }
    guard cell == char else { return false }
    col += 1
  }
  true
}

///|
fn commit_at(grid : Array[GridRow], at : Cursor) -> Int32? {
  guard at.row < grid.length() &&
    grid[at.row].marker is Some((col, index)) &&
    at.col == col else {
    return None
  }
  Some(index)
}

///|
fn scan(chars : Array[Char], start : Int32, keep : (Char) -> Bool) -> Int32 {
  let mut end = start
  while end < chars.length() && keep(chars[end]) {
    end += 1
  }
  end
}

///|
fn text(chars : ArrayView[Char]) -> String {
  let result = StringBuilder()
  for char in chars {
    result.write_char(char)
  }
  result.to_string()
}

///|
fn is_lane_char(char : Char) -> Bool {
  match char {
    ' ' | '\t' | '|' | '/' | '\\' | '_' => true
    _ => false
  }
}

///|
fn lex_row(
  line : String,
  row : Int32,
  commits : Array[Commit],
) -> GridRow raise @tokenizer.ParseError {
  let chars = line.to_array()
  let marker = scan(chars, 0, is_lane_char)
  guard marker < chars.length() && chars[marker] == '*' else {
    return { lanes: chars[:marker], marker: None, }
  }
  let connector_end = scan(chars, marker + 1, char => char == '-' || char == '.')
  let name_start = scan(chars, connector_end, is_lane_char)
  let name_end = scan(chars, name_start, char => !char.is_whitespace())
  guard name_end > name_start && name_start > marker + 1 else {
    raise @tokenizer.SyntaxError(row + 1, "expected a commit name after '*'")
  }
  let refs_start = scan(chars, name_start, char => char != '(') + 1
  let refs_end = scan(chars, refs_start, char => char != ')')
  let refs = if refs_end < chars.length() {
    Some(text(chars[refs_start:refs_end]))
  } else {
    None
  }
  let index = commits.length()
  commits.push({ name: text(chars[name_start:name_end]), refs, parents: [], })
  { lanes: chars[:name_start], marker: Some((marker, index)), }
}

///|
// Ordered lane transitions mirror the continuation cases in PlantUML's CursorPosition.
fn lane_step(grid : Array[GridRow], at : Cursor) -> Cursor? {
  let matches = (dx, dy, pattern) => {
    lane_matches(grid, at.shift(dx, dy), pattern)
  }
  let commit = (dx, dy) => commit_at(grid, at.shift(dx, dy)) is Some(_)
  let next = match () {
    _ if matches(0, 0, "/") && matches(-2, 0, "_|/") => (-2, 0)
    _ if matches(0, 0, "_") && matches(-2, 0, "_|_") => (-2, 0)
    _ if matches(0, 0, "_") && matches(-2, 1, "/") => (-2, 1)
    _ if matches(0, 0, "|") && (commit(0, 1) || matches(0, 1, "|")) => (0, 1)
    _ if matches(0, 0, "| ") &&
      matches(0, 1, " \\") &&
      (matches(2, 2, "|") || matches(2, 2, "\\")) => (2, 2)
    _ if matches(0, 0, "| ") && matches(-1, 1, "/ ") && commit(-2, 2) => (-2, 2)
    _ if matches(0, 0, "| ") && matches(-3, 1, "_|/ ") => (-3, 1)
    _ if matches(0, 0, "| ") && matches(-1, 1, "/ ") && matches(-2, 2, "| ") =>
      (-2, 2)
    _ if matches(0, 0, "| ") && matches(-3, 1, "_|/") => (-3, 1)
    _ if matches(0, 0, "| ") && matches(0, 1, " \\") && matches(1, 2, "/ ") =>
      (1, 2)
    _ if matches(0, 0, "| ") && matches(0, 1, " \\") && commit(2, 2) => (2, 2)
    _ if matches(0, 0, "\\ ") && commit(1, 1) => (1, 1)
    _ if matches(0, 0, " \\") => (2, 1)
    _ if matches(0, 0, "\\ ") && matches(0, 1, "/ ") => (0, 1)
    _ if matches(0, 0, "\\ ") && (matches(1, 1, "\\ ") || matches(1, 1, "|")) =>
      (1, 1)
    _ if matches(0, 0, "/ ") && matches(-1, 1, "/ ") => (-1, 1)
    _ if matches(0, 0, "/ ") && matches(-2, 1, "/| ") => (-2, 1)
    _ if matches(0, 0, "/") && (commit(-1, 1) || matches(-1, 1, "|")) => (-1, 1)
    _ => return None
  }
  Some(at.shift(next.0, next.1))
}

///|
fn trace_parent(
  grid : Array[GridRow],
  start : Cursor,
) -> Int32 raise @tokenizer.ParseError {
  for at = start {
    if commit_at(grid, at) is Some(commit) {
      break commit
    }
    match lane_step(grid, at) {
      Some(next) => continue next
      None =>
        raise @tokenizer.SyntaxError(
          at.row + 1,
          "commit lane does not connect to a parent",
        )
    }
  }
}

///|
fn append_parent(commit : Commit, parent : Int32) -> Unit {
  if !commit.parents.contains(parent) {
    commit.parents.push(parent)
  }
}

///|
pub fn parse(lines : Array[String]) -> GitDiagram raise @tokenizer.ParseError {
  let commits = []
  let grid = []
  for row, line in lines {
    grid.push(lex_row(line, row, commits))
  }
  for row, entry in grid {
    guard entry.marker is Some((col, index)) else { continue }
    let commit = commits[index]
    let start : Cursor = { row, col, }
    if commit_at(grid, start.shift(0, 1)) is Some(parent) {
      append_parent(commit, parent)
    }
    // An octopus merge starts another descending lane at each dot in `*---.`.
    for col in col..<entry.lanes.length() {
      match entry.lanes[col] {
        '*' | '.' => {
          let anchor : Cursor = { row, col, }
          for lane in [(0, "|"), (1, "\\"), (-1, "/")] {
            let candidate = anchor.shift(lane.0, 1)
            if lane_matches(grid, candidate, lane.1) {
              append_parent(commit, trace_parent(grid, candidate))
            }
          }
        }
        '-' => ()
        _ => break
      }
    }
  }
  { commits, }
}
