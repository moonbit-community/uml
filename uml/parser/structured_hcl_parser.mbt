///|
const HCL_MAX_DEPTH : Int32 = 128

///|
fn @tokenizer.Cursor::hcl_error(
  self : @tokenizer.Cursor,
  message : String,
) -> @tokenizer.ParseError {
  @tokenizer.SyntaxError(self.diagnostic(message).line_number(), message)
}

///|
fn @tokenizer.Cursor::hcl_skip(self : @tokenizer.Cursor) -> Unit {
  while true {
    ignore(self.skip_while(Char::is_whitespace))
    if self.consume('#') || self.consume_literal("//") {
      self.skip_line()
    } else {
      break
    }
  }
}

///|
fn @tokenizer.Cursor::hcl_atom(
  self : @tokenizer.Cursor,
) -> (String, Bool) raise @tokenizer.ParseError {
  if self.consume('"') {
    let text = StringBuilder()
    while self.advance() is Some(c) {
      match c {
        '"' => return (text.to_string(), true)
        '\\' => {
          guard self.advance() is Some(next) else { break }
          text.write_char(next)
        }
        _ => text.write_char(c)
      }
    }
    raise self.hcl_error("unclosed HCL string")
  }
  let text = self.take_while(c => {
    !c.is_whitespace() && !"{}[]()=,:#\"".contains(c.to_string())
  })
  guard !text.is_empty() else {
    raise self.hcl_error("expected an HCL name or value")
  }
  (text, false)
}

///|
fn @tokenizer.Cursor::hcl_object(
  self : @tokenizer.Cursor,
  depth : Int32,
) -> Json raise @tokenizer.ParseError {
  let fields : Map[String, Json] = Map([])
  self.hcl_skip()
  while !self.consume('}') {
    let (name, _) = self.hcl_atom()
    self.hcl_skip()
    guard self.consume('=') || self.consume(':') else {
      raise self.hcl_error("expected '=' or ':' after an HCL field name")
    }
    fields[name] = self.hcl_value(depth + 1)
    self.hcl_skip()
  }
  Json::object(fields)
}

///|
fn @tokenizer.Cursor::hcl_list(
  self : @tokenizer.Cursor,
  closing : Char,
  depth : Int32,
) -> Array[Json] raise @tokenizer.ParseError {
  let values = []
  self.hcl_skip()
  while !self.consume(closing) {
    if self.consume(',') {
      self.hcl_skip()
      continue
    }
    // The reference projects only strings and objects from square-bracket lists.
    if closing == ']' && self.peek() is Some(c) && c != '"' && c != '{' {
      ignore(self.hcl_atom())
    } else {
      values.push(self.hcl_value(depth + 1))
    }
    self.hcl_skip()
  }
  values
}

///|
fn @tokenizer.Cursor::hcl_value(
  self : @tokenizer.Cursor,
  depth : Int32,
) -> Json raise @tokenizer.ParseError {
  self.hcl_skip()
  guard depth <= HCL_MAX_DEPTH else {
    raise self.hcl_error("HCL value is nested too deeply")
  }
  if self.consume('{') {
    return self.hcl_object(depth)
  }
  if self.consume('[') {
    return Json::array(self.hcl_list(']', depth))
  }
  let (name, quoted) = self.hcl_atom()
  if !quoted && self.consume('(') {
    let label = name + "()"
    let values = self.hcl_list(')', depth)
    return if values.is_empty() {
      Json::string(label)
    } else {
      Json::object(Map([(label, Json::array(values))]))
    }
  }
  Json::string(name)
}

///|
fn hcl_root(source : String) -> Json raise @tokenizer.ParseError {
  let cursor = @tokenizer.Cursor::new(source)
  let blocks : Map[String, Json] = Map([])
  cursor.hcl_skip()
  while !cursor.is_eof() {
    let words : Array[String] = []
    while !cursor.consume('{') {
      let (word, quoted) = cursor.hcl_atom()
      words.push(if quoted { "\"\{word}\"" } else { word })
      cursor.hcl_skip()
    }
    guard !words.is_empty() else {
      raise cursor.hcl_error("expected an HCL block name")
    }
    blocks[words.join(" ")] = cursor.hcl_object(0)
    cursor.hcl_skip()
  }
  if blocks.to_array() is [(_, block)] {
    block
  } else {
    Json::object(blocks)
  }
}

///|
pub fn parse_structured_hcl(
  input : String,
) -> @structured.StructuredDiagram raise @tokenizer.ParseError {
  let source = structured_source(input, "hcl")
  let root = hcl_root(source.data) catch {
    @tokenizer.SyntaxError(line, message) =>
      raise @tokenizer.SyntaxError(
        source.data_lines.get(line - 1).unwrap_or(line),
        message,
      )
  }
  {
    format: @structured.Hcl,
    root: json_root(root),
    style: source.style,
    styles: source.styles,
    highlights: source.highlights,
  }
}
