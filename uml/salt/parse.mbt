///|
priv enum Frame {
  Bare
  Outline
  Titled
  Full
  Horizontal
  Vertical
}

///|
priv enum Widget {
  Label(String)
  Button(String)
  Field(String)
  Checkbox(String, Bool)
  Radio(String, Bool)
  DropList(String, Array[String])
  Separator(Char)
  Spacer
  Nested(Grid)
  Menu(Array[MenuItem])
  Tabs(Array[String], Bool)
  Tree(Tree)
}

///|
priv struct MenuItem {
  label : String
  entries : Array[String]
}

///|
priv struct TreeRow {
  label : String
  depth : Int32
  cells : Array[Widget]
}

///|
priv struct Tree {
  frame : Frame
  rows : Array[TreeRow]
}

///|
priv struct Cell {
  widget : Widget
  mut span : Int32
}

///|
priv struct Grid {
  frame : Frame
  title : String
  rows : Array[Array[Cell]]
}

///|
pub struct SaltDiagram {
  priv root : Widget
}

///|
priv enum Token {
  Open(Frame)
  OpenMenu
  OpenTabs
  Close
  Text(String)
  NewRow
}

///|
fn frame(char : Char?) -> Frame {
  match char {
    Some('+') => Outline
    Some('^') => Titled
    Some('#') => Full
    Some('-') => Horizontal
    Some('!') => Vertical
    _ => Bare
  }
}

///|
fn tokenize(lines : Array[String]) -> Array[(Token, Int32)] {
  let tokens = []
  for index, raw in lines {
    let line = index + 1
    let source = raw.trim()
    if source.has_prefix("'") || source.equal_ignore_ascii_case("salt") {
      continue
    }
    let cursor = @tokenizer.Cursor::new(source.to_owned())
    let mut buffer = StringBuilder()
    while cursor.advance() is Some(char) {
      match char {
        '\\' if cursor.peek() is Some('|' | '{' | '}') =>
          buffer.write_char(cursor.advance().unwrap())
        '|' | '{' | '}' => {
          let value = buffer.to_string().trim().to_owned()
          if !value.is_empty() {
            tokens.push((Text(value), line))
          }
          buffer = StringBuilder()
          match char {
            '{' => {
              let opening = match cursor.peek() {
                Some('*') => {
                  ignore(cursor.advance())
                  OpenMenu
                }
                Some('/') => {
                  ignore(cursor.advance())
                  OpenTabs
                }
                char => {
                  let mode = frame(char)
                  if !(mode is Bare) {
                    ignore(cursor.advance())
                  }
                  Open(mode)
                }
              }
              tokens.push((opening, line))
            }
            '}' => tokens.push((Close, line))
            _ => ()
          }
        }
        _ => buffer.write_char(char)
      }
    }
    let value = buffer.to_string().trim().to_owned()
    if !value.is_empty() {
      tokens.push((Text(value), line))
    }
    tokens.push((NewRow, line))
  }
  tokens
}

///|
fn classify_widget(text : String) -> Widget {
  for prefix in ["[X]", "[]", "[ ]", "(X)", "()", "( )"] {
    if text.has_prefix(prefix) {
      let label = text[prefix.length():].trim().to_owned()
      if prefix.has_prefix("[") {
        return Checkbox(label, prefix == "[X]")
      }
      return Radio(label, prefix == "(X)")
    }
  }
  if text.length() >= 2 {
    let content = text[1:text.length() - 1].to_owned()
    if text.has_prefix("[") && text.has_suffix("]") && !text.has_prefix("[[") {
      return Button(content)
    }
    if text.has_prefix("\"") && text.has_suffix("\"") {
      return Field(content)
    }
    if text.has_prefix("^") && text.has_suffix("^") {
      let entries = content
        .split("^")
        .filter(entry => !entry.is_empty())
        .map(StringView::to_owned)
        .to_array()
      return if entries is [head, ..] {
        DropList(head, entries[1:].to_owned())
      } else {
        DropList("", [])
      }
    }
  }
  for separator in ['-', '=', '~', '.'] {
    let double = separator.to_string() + separator.to_string()
    if text.has_prefix(double) && text.has_suffix(double) {
      return Separator(separator)
    }
  }
  if text == "." {
    Spacer
  } else {
    Label(text)
  }
}

///|
const MAX_NESTING : Int32 = 128

///|
priv struct Parser {
  tokens : Array[(Token, Int32)]
  mut index : Int32
}

///|
fn Parser::peek(self : Parser) -> (Token, Int32)? {
  self.tokens.get(self.index)
}

///|
fn Parser::skip_rows(self : Parser) -> Unit {
  while self.peek() is Some((NewRow, _)) {
    self.index += 1
  }
}

///|
fn Parser::navigation_rows(
  self : Parser,
) -> (Array[Array[(String, Int32)]], Bool) raise @tokenizer.ParseError {
  let opening = self.peek().unwrap().1
  self.index += 1
  let rows : Array[Array[(String, Int32)]] = []
  let mut row = []
  let mut vertical = false
  while self.peek() is Some((token, line)) {
    self.index += 1
    match token {
      Text(value) => row.push((value, line))
      NewRow =>
        if !row.is_empty() {
          rows.push(row)
          row = []
          vertical = true
        }
      Close => {
        if !row.is_empty() {
          rows.push(row)
        }
        return (rows, vertical)
      }
      _ =>
        raise @tokenizer.SyntaxError(line, "expected a Salt menu or tab label")
    }
  }
  raise @tokenizer.SyntaxError(opening, "unclosed Salt navigation block")
}

///|
fn menu(
  rows : Array[Array[(String, Int32)]],
) -> Widget raise @tokenizer.ParseError {
  guard rows is [headers, ..] else { return Menu([]) }
  let items : Array[MenuItem] = headers.map(header => {
    label: header.0,
    entries: [],
  })
  for row in rows[1:] {
    let (name, line) = row[0]
    guard items.iter().find_first(item => item.label == name) is Some(item) else {
      raise @tokenizer.SyntaxError(line, "unknown Salt menu: \{name}")
    }
    for entry in row[1:] {
      item.entries.push(entry.0)
    }
  }
  Menu(items)
}

///|
fn tree_frame(value : String) -> Frame? {
  if value == "T" {
    return Some(Bare)
  }
  guard value.length() == 2 && value.has_prefix("T") else { return None }
  let mode = frame(@tokenizer.Cursor::new(value[1:].to_owned()).peek())
  if mode is Bare {
    None
  } else {
    Some(mode)
  }
}

///|
fn Parser::tree(
  self : Parser,
  mode : Frame,
  opening : Int32,
  depth : Int32,
) -> Tree raise @tokenizer.ParseError {
  let rows = []
  let mut current : TreeRow? = None
  while self.peek() is Some((token, line)) {
    match token {
      Close | NewRow => {
        self.index += 1
        if current is Some(row) {
          rows.push(row)
          current = None
        }
        if token is Close {
          return { frame: mode, rows, }
        }
      }
      Text(value) => {
        self.index += 1
        if current is Some(row) {
          row.cells.push(classify_widget(value))
        } else {
          let cursor = @tokenizer.Cursor::new(value)
          let depth = cursor.skip_while(c => c == '+')
          current = Some({
            label: cursor.take_rest_trimmed(),
            depth,
            cells: [],
          })
        }
      }
      _ => {
        guard current is Some(row) else {
          raise @tokenizer.SyntaxError(
            line, "expected a Salt tree label before other cells",
          )
        }
        row.cells.push(self.element(depth + 1))
      }
    }
  }
  raise @tokenizer.SyntaxError(opening, "unclosed Salt tree table")
}

///|
fn Parser::element(
  self : Parser,
  depth : Int32,
) -> Widget raise @tokenizer.ParseError {
  let line = self.peek().map_or(1, token => token.1)
  guard depth < MAX_NESTING else {
    raise @tokenizer.SyntaxError(line, "Salt grid is nested too deeply")
  }
  match self.peek() {
    Some((OpenMenu, _)) => {
      let (rows, _) = self.navigation_rows()
      menu(rows)
    }
    Some((OpenTabs, _)) => {
      let (rows, vertical) = self.navigation_rows()
      let labels = []
      for row in rows {
        for (label, _) in row {
          labels.push(label)
        }
      }
      Tabs(labels, vertical)
    }
    Some((Open(Bare), _)) => {
      let start = self.index
      self.index += 1
      self.skip_rows()
      if self.peek() is Some((Text(value), _)) &&
        tree_frame(value) is Some(mode) {
        self.index += 1
        Tree(self.tree(mode, line, depth))
      } else {
        self.index = start
        Nested(self.grid(depth))
      }
    }
    Some((Open(_), _)) => Nested(self.grid(depth))
    _ => raise @tokenizer.SyntaxError(line, "expected '{' to start a Salt grid")
  }
}

///|
fn Parser::grid(
  self : Parser,
  depth : Int32,
) -> Grid raise @tokenizer.ParseError {
  guard self.peek() is Some((Open(frame), opening_line)) else {
    raise @tokenizer.SyntaxError(
      self.peek().map_or(1, token => token.1),
      "expected '{' to start a Salt grid",
    )
  }
  guard depth < MAX_NESTING else {
    raise @tokenizer.SyntaxError(opening_line, "Salt grid is nested too deeply")
  }
  self.index += 1
  let title = if frame is Titled &&
    self.peek() is Some((Text(title), line)) &&
    line == opening_line {
    self.index += 1
    @tokenizer.unquote_identifier(title)
  } else {
    ""
  }
  let rows = []
  let mut row : Array[Cell] = []
  while self.peek() is Some((token, line)) {
    match token {
      Open(_) | OpenMenu | OpenTabs =>
        row.push({ widget: self.element(depth + 1), span: 1, })
      Close => {
        self.index += 1
        if !row.is_empty() {
          rows.push(row)
        }
        return { frame, title, rows, }
      }
      NewRow => {
        self.index += 1
        if !row.is_empty() {
          rows.push(row)
          row = []
        }
      }
      Text("*") => {
        guard row.last() is Some(previous) else {
          raise @tokenizer.SyntaxError(line, "Salt span needs a preceding cell")
        }
        previous.span += 1
        self.index += 1
      }
      Text(value) => {
        self.index += 1
        row.push({ widget: classify_widget(value), span: 1, })
      }
    }
  }
  raise @tokenizer.SyntaxError(opening_line, "unclosed Salt grid")
}

///|
pub fn parse(lines : Array[String]) -> SaltDiagram raise @tokenizer.ParseError {
  let parser : Parser = { tokens: tokenize(lines), index: 0, }
  parser.skip_rows()
  let root = parser.element(0)
  parser.skip_rows()
  if parser.peek() is Some((_, line)) {
    raise @tokenizer.SyntaxError(line, "unexpected content after the Salt grid")
  }
  { root, }
}
