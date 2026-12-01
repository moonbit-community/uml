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
  priv root : Grid
}

///|
priv enum Token {
  Open(Frame)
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
              let mode = frame(cursor.peek())
              if !(mode is Bare) {
                ignore(cursor.advance())
              }
              tokens.push((Open(mode), line))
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
      Open(_) => row.push({ widget: Nested(self.grid(depth + 1)), span: 1, })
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
  let root = parser.grid(0)
  parser.skip_rows()
  if parser.peek() is Some((_, line)) {
    raise @tokenizer.SyntaxError(line, "unexpected content after the Salt grid")
  }
  { root, }
}
