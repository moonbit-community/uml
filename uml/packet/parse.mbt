///|
const DEFAULT_COLUMNS : Int32 = 16

///|
const DEFAULT_NODE_HEIGHT : Int32 = 32

///|
const MAX_BIT : Int32 = 9_999_999

///|
const MAX_OPTION : Int32 = 999

///|
const MAX_FRAGMENTS : Int32 = 2048

///|
priv struct Options {
  mut columns : Int32
  mut node_height : Int32
  mut interval : Int32?
  mut rtl : Bool
  mut same_height : Bool
}

///|
priv struct Field {
  start : Int32
  end : Int32
  label : String
  height : Int32
  line : Int32
}

///|
fn Field::width(self : Field) -> Int32 {
  self.end - self.start + 1
}

///|
pub struct PacketDiagram {
  priv fields : Array[Field]
  priv options : Options
}

///|
fn unsigned(
  raw : String,
  line : Int32,
  name : String,
) -> Int32 raise @tokenizer.ParseError {
  guard !raw.is_empty() && raw.iter().all(Char::is_ascii_digit) else {
    raise @tokenizer.SyntaxError(
      line,
      "expected an unsigned integer for \{name}",
    )
  }
  @string.parse_int(raw) catch {
    _ => raise @tokenizer.SyntaxError(line, "\{name} is too large")
  }
}

///|
fn parse_option(
  options : Options,
  source : String,
  line : Int32,
) -> Bool raise @tokenizer.ParseError {
  let cursor = @tokenizer.Cursor::new(source)
  let key = cursor
    .take_while(c => c == '_' || c.is_ascii_alphabetic())
    .to_lower()
  guard [
    "colwidth", "node_height", "scale_interval", "scale_direction", "same_height",
  ].contains(key) else {
    return false
  }
  cursor.skip_inline_spaces()
  guard cursor.consume('=') else {
    raise @tokenizer.SyntaxError(line, "expected '=' after \{key}")
  }
  let value = cursor
    .take_rest_trimmed()
    .trim_end(chars=";")
    .trim_end()
    .to_owned()
  match key {
    "colwidth" | "node_height" => {
      let amount = unsigned(value, line, key)
      guard amount <= MAX_OPTION else {
        raise @tokenizer.SyntaxError(line, "\{key} is too large")
      }
      if key == "node_height" {
        options.node_height = amount
      } else if amount > 0 {
        options.columns = amount
      }
    }
    "scale_interval" => {
      let interval = unsigned(value, line, key)
      if interval > 0 {
        options.interval = Some(interval.min(options.columns))
      }
    }
    "scale_direction" =>
      match value.to_lower() {
        "ltr" => options.rtl = false
        "rtl" => options.rtl = true
        _ => raise @tokenizer.SyntaxError(line, "expected ltr or rtl")
      }
    _ =>
      match value.to_lower() {
        "true" => options.same_height = true
        "false" => options.same_height = false
        _ => raise @tokenizer.SyntaxError(line, "expected true or false")
      }
  }
  true
}

///|
fn parse_attributes(
  raw : String,
  line : Int32,
) -> (Int32, Int32) raise @tokenizer.ParseError {
  let cursor = @tokenizer.Cursor::new(raw)
  let mut length = 1
  let mut height = 1
  while !cursor.is_eof() {
    cursor.skip_inline_spaces()
    if cursor.consume(',') || cursor.is_eof() {
      continue
    }
    let key = cursor.take_while(c => {
      c == '_' || c.is_ascii_alphabetic() || c.is_ascii_digit()
    })
    cursor.skip_inline_spaces()
    guard !key.is_empty() && cursor.consume('=') else {
      raise @tokenizer.SyntaxError(line, "expected a field attribute")
    }
    cursor.skip_inline_spaces()
    let value = if cursor.peek() == Some('"') {
      guard cursor.take_quoted_value() is Some(value) else {
        raise @tokenizer.SyntaxError(line, "unterminated field attribute")
      }
      value
    } else {
      cursor.take_while(c => c != ',' && !c.is_whitespace())
    }
    if key == "len" || key == "height" {
      let amount = @string.parse_int(value) catch { _ => 1 }
      if key == "len" {
        length = amount
      } else {
        height = amount
      }
    }
  }
  (length, height)
}

///|
fn read_bit(
  cursor : @tokenizer.Cursor,
  line : Int32,
) -> Int32 raise @tokenizer.ParseError {
  let amount = unsigned(
    cursor.take_while(Char::is_ascii_digit),
    line,
    "bit index",
  )
  guard amount <= MAX_BIT else {
    raise @tokenizer.SyntaxError(line, "bit index is too large")
  }
  amount
}

///|
fn parse_field(
  source : String,
  line : Int32,
  next_bit : Int32,
) -> Field raise @tokenizer.ParseError {
  let cursor = @tokenizer.Cursor::new(source)
  let auto = cursor.consume('*')
  let start = if auto { next_bit } else { read_bit(cursor, line) }
  let explicit_end = if !auto && cursor.consume('-') {
    Some(read_bit(cursor, line))
  } else {
    None
  }
  if !auto {
    ignore(cursor.consume(':'))
  }
  guard cursor.consume_inline_space1() else {
    raise @tokenizer.SyntaxError(
      line, "expected a space before the field label",
    )
  }
  let rest = cursor.take_rest_trimmed()
  let (label, len, height) = if rest.has_suffix("]") &&
    @tokenizer.find_unquoted_literal(rest, "[") is Some(index) {
    let label_cursor = @tokenizer.Cursor::new(rest)
    let attrs = label_cursor.slice(index + 1, label_cursor.length() - 1)
    let (len, height) = parse_attributes(attrs, line)
    (label_cursor.slice(0, index).trim_end().to_owned(), len, height)
  } else {
    (rest, 1, 1)
  }
  let end = match explicit_end {
    Some(end) => end
    None => {
      guard len > 0 && len - 1 <= MAX_BIT - start else {
        raise @tokenizer.SyntaxError(line, "invalid field length")
      }
      start + len - 1
    }
  }
  guard end >= start else {
    raise @tokenizer.SyntaxError(line, "field range ends before it starts")
  }
  guard height >= 0 && height <= MAX_OPTION else {
    raise @tokenizer.SyntaxError(line, "invalid field height")
  }
  { start, end, label, height, line, }
}

///|
pub fn parse(
  lines : Array[String],
) -> PacketDiagram raise @tokenizer.ParseError {
  let options : Options = {
    columns: DEFAULT_COLUMNS,
    node_height: DEFAULT_NODE_HEIGHT,
    interval: None,
    rtl: false,
    same_height: false,
  }
  let fields : Array[Field] = []
  for index, raw in lines {
    let source = @tokenizer.strip_line_comment(raw)
    if source.is_empty() ||
      source.has_prefix("//") ||
      ["{", "}"].contains(source) {
      continue
    }
    let normalized = source.to_lower()
    if normalized == "packetdiag" ||
      (
        normalized.has_prefix("packetdiag") &&
        normalized["packetdiag".length():].trim() == "{"
      ) {
      continue
    }
    let line = index + 1
    if !parse_option(options, source, line) {
      fields.push(
        parse_field(
          source,
          line,
          fields.last().map_or(0, field => field.end + 1),
        ),
      )
    }
  }
  let mut fragments = 0
  let mut used = 0
  for field in fields {
    let extent = used + field.width()
    fragments += (extent - 1) / options.columns + 1
    guard fragments <= MAX_FRAGMENTS else {
      raise @tokenizer.SyntaxError(
        field.line,
        "packet layout has too many field fragments",
      )
    }
    used = extent % options.columns
  }
  { fields, options, }
}
