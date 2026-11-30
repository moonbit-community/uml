///|
priv enum BoxKind {
  Literal
  Reference
  Special
}

///|
priv enum Rail {
  Empty
  Box(BoxKind, String)
  Series(Array[Rail])
  Choice(Array[Rail])
  Optional(Rail)
  Loop(Rail, String?)
  Class(Array[String], Bool)
  Assertion(String, Rail)
  NamedGroup(String, Rail)
  Exception(Rail)
}

///|
fn series(items : Array[Rail]) -> Rail {
  match items.length() {
    0 => Empty
    1 => items[0]
    _ => Series(items)
  }
}

///|
fn choice(items : Array[Rail]) -> Rail {
  if items.length() == 1 {
    items[0]
  } else {
    Choice(items)
  }
}

///|
fn push_choice(items : Array[Rail], item : Rail) -> Unit {
  match item {
    Choice(children) => items.append(children)
    _ => items.push(item)
  }
}

///|
const MAX_RAIL_NESTING : Int32 = 128

///|
priv struct RailSource {
  cursor : @tokenizer.Cursor
  first_line : Int32
}

///|
fn RailSource::error(
  self : RailSource,
  message : String,
) -> @tokenizer.ParseError {
  let mut line = self.first_line
  for offset in 0..<self.cursor.offset() {
    if self.cursor.char_at(offset) == Some('\n') {
      line += 1
    }
  }
  @tokenizer.SyntaxError(line, message)
}

///|
fn RailSource::expect(
  self : RailSource,
  char : Char,
) -> Unit raise @tokenizer.ParseError {
  guard self.cursor.consume(char) else {
    raise self.error("expected '\{char}'")
  }
}

///|
fn RailSource::check_nesting(
  self : RailSource,
  depth : Int32,
) -> Unit raise @tokenizer.ParseError {
  guard depth < MAX_RAIL_NESTING else {
    raise self.error("railroad expression nested too deeply")
  }
}
