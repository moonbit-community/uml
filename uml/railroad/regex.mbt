///|
pub struct RegexDiagram {
  priv rail : Rail
}

///|
/// Parse a PlantUML regex block without compiling or matching the expression.
pub fn parse_regex(
  lines : Array[String],
  line_offset~ : Int32 = 0,
) -> RegexDiagram raise @tokenizer.ParseError {
  let mut rail = None
  for index, line in lines {
    let pattern = line.trim().to_owned()
    if pattern.is_empty() {
      continue
    }
    let source : RailSource = {
      cursor: @tokenizer.Cursor::new(pattern),
      first_line: line_offset + index + 1,
    }
    let expression = source.regex_choice(0)
    guard source.cursor.is_eof() else {
      raise source.error("unexpected regex group delimiter")
    }
    // PlantUML displays the last expression command in the block.
    rail = Some(expression)
  }
  guard rail is Some(rail) else {
    raise @tokenizer.SyntaxError(line_offset + 1, "expected a regex expression")
  }
  { rail, }
}

///|
fn RailSource::regex_choice(
  self : RailSource,
  depth : Int32,
) -> Rail raise @tokenizer.ParseError {
  self.check_nesting(depth)
  let first = self.regex_series(depth)
  guard self.cursor.consume('|') else { return first }
  let branches = []
  push_choice(branches, first)
  while true {
    push_choice(branches, self.regex_series(depth))
    guard self.cursor.consume('|') else { return choice(branches) }
  }
  choice(branches)
}

///|
fn RailSource::regex_skip_comments(
  self : RailSource,
) -> Unit raise @tokenizer.ParseError {
  while self.cursor.consume_literal("(?#") {
    ignore(self.cursor.take_while(char => char != ')'))
    guard self.cursor.consume(')') else {
      raise self.error("unclosed regex comment")
    }
  }
}

///|
fn RailSource::regex_series(
  self : RailSource,
  depth : Int32,
) -> Rail raise @tokenizer.ParseError {
  let atoms = []
  self.regex_skip_comments()
  while self.cursor.peek() is Some(char) && char != '|' && char != ')' {
    let atom = self.regex_atom(depth)
    self.regex_skip_comments()
    match self.regex_quantify(atom) {
      Series(children) => atoms.append(children)
      item => atoms.push(item)
    }
    self.regex_skip_comments()
  }
  // Merge only adjacent unquantified literals, never classes or assertions.
  let items = []
  for index = 0; index < atoms.length(); {
    match atoms[index] {
      Box(Literal, _) => {
        let text = StringBuilder()
        let mut next = index
        while next < atoms.length() && atoms[next] is Box(Literal, value) {
          text.write_string(value)
          next += 1
        }
        items.push(Box(Literal, text.to_string()))
        continue next
      }
      item => {
        items.push(item)
        continue index + 1
      }
    }
  }
  series(items)
}

///|
fn RailSource::regex_atom(
  self : RailSource,
  depth : Int32,
) -> Rail raise @tokenizer.ParseError {
  match self.cursor.advance() {
    Some('(') => self.regex_group(depth)
    Some('[') => self.regex_class()
    Some('\\') => self.regex_escape()
    Some('.' | '^' | '$' as char) => Box(Reference, char.to_string())
    Some('*' | '+' | '?' | '{') =>
      raise self.error("regex quantifier has no preceding atom")
    Some(char) => Box(Literal, char.to_string())
    None => raise self.error("expected a regex atom")
  }
}

///|
priv enum RegexGroup {
  Plain
  Look(String)
  Capturing(String)
}

///|
fn RailSource::regex_group(
  self : RailSource,
  depth : Int32,
) -> Rail raise @tokenizer.ParseError {
  let cursor = self.cursor
  let group : RegexGroup = if cursor.consume('?') {
    if cursor.consume(':') {
      Plain
    } else if cursor.consume('=') {
      Look("?=")
    } else if cursor.consume('!') {
      Look("?!")
    } else if cursor.consume('<') {
      if cursor.consume('=') {
        Look("?<=")
      } else if cursor.consume('!') {
        Look("?<!")
      } else {
        guard cursor.peek() is Some(char) && @identifier.is_unicode_letter(char) else {
          raise self.error("expected a regex capture name")
        }
        let name = cursor.take_while(@identifier.is_identifier_char)
        self.expect('>')
        Capturing(name)
      }
    } else {
      raise self.error("unsupported regex group prefix")
    }
  } else {
    Plain
  }
  let child = self.regex_choice(depth + 1)
  self.expect(')')
  match group {
    Plain => child
    Look(label) => Assertion(label, child)
    Capturing(name) => NamedGroup(name, child)
  }
}

///|
fn RailSource::regex_escape(
  self : RailSource,
) -> Rail raise @tokenizer.ParseError {
  let cursor = self.cursor
  let start = cursor.offset() - 1
  guard cursor.advance() is Some(char) else {
    raise self.error("unfinished regex escape")
  }
  match char {
    'p' | 'P' | 'x' if cursor.consume('{') => {
      ignore(cursor.take_while(ch => ch != '}'))
      self.expect('}')
    }
    'u' => self.regex_escape_digits(4, Char::is_ascii_hexdigit)
    '0' => self.regex_escape_digits(3, Char::is_ascii_octdigit)
    '.'
    | '*'
    | '+'
    | '\\'
    | '?'
    | '^'
    | '$'
    | '|'
    | '('
    | ')'
    | '['
    | ']'
    | '{'
    | '}'
    | '<'
    | '>' => return Box(Literal, char.to_string())
    _ => ()
  }
  Box(Reference, cursor.slice(start, cursor.offset()))
}

///|
fn RailSource::regex_escape_digits(
  self : RailSource,
  count : Int32,
  predicate : (Char) -> Bool,
) -> Unit raise @tokenizer.ParseError {
  for _ in 0..<count {
    guard self.cursor.advance() is Some(char) && predicate(char) else {
      raise self.error("invalid digits in regex escape")
    }
  }
}

///|
fn RailSource::regex_class(
  self : RailSource,
) -> Rail raise @tokenizer.ParseError {
  let cursor = self.cursor
  let negated = cursor.consume('^')
  let items = []
  while true {
    if !items.is_empty() && cursor.consume(']') {
      break
    }
    let left = self.regex_class_member()
    if cursor.peek() == Some('-') &&
      cursor.peek_ahead(1) is Some(char) &&
      char != ']' {
      ignore(cursor.advance())
      let right = self.regex_class_member()
      items.push(left + "-" + right)
    } else {
      items.push(left)
    }
  }
  if !negated &&
    items.length() == 1 &&
    items[0].has_prefix(":") &&
    items[0].has_suffix(":") &&
    items[0].length() > 2 {
    Box(Reference, items[0])
  } else {
    Class(items, negated)
  }
}

///|
fn RailSource::regex_class_member(
  self : RailSource,
) -> String raise @tokenizer.ParseError {
  let cursor = self.cursor
  if cursor.consume_literal("[:") {
    let name = cursor.take_while(char => char != ':')
    guard !name.is_empty() && cursor.consume_literal(":]") else {
      raise self.error("invalid POSIX character class")
    }
    return ":" + name + ":"
  }
  guard cursor.advance() is Some(char) else {
    raise self.error("unclosed regex character class")
  }
  if char == '\\' {
    guard cursor.advance() is Some(escaped) else {
      raise self.error("unfinished regex character class escape")
    }
    return if @identifier.is_unicode_letter(escaped) {
      "\\" + escaped.to_string()
    } else {
      escaped.to_string()
    }
  }
  char.to_string()
}

///|
fn RailSource::regex_quantify(
  self : RailSource,
  atom : Rail,
) -> Rail raise @tokenizer.ParseError {
  let cursor = self.cursor
  let quantifier = match cursor.peek() {
    Some('*' | '+' | '?' | '{' as char) => char
    _ => return atom
  }
  ignore(cursor.advance())
  let start = cursor.offset() - 1
  let rail = match quantifier {
    '*' => Optional(Loop(atom, None))
    '+' => Loop(atom, None)
    '?' => Optional(atom)
    _ => self.regex_braced_repeat(atom, start)
  }
  // The default PlantUML layout does not distinguish lazy repeats.
  ignore(cursor.consume('?'))
  rail
}

///|
fn RailSource::regex_braced_repeat(
  self : RailSource,
  atom : Rail,
  start : Int32,
) -> Rail raise @tokenizer.ParseError {
  let cursor = self.cursor
  let low = cursor.take_while(Char::is_ascii_digit)
  let has_comma = cursor.consume(',')
  let high = if has_comma {
    cursor.take_while(Char::is_ascii_digit)
  } else {
    low
  }
  guard !(low.is_empty() && high.is_empty()) && cursor.consume('}') else {
    raise self.error("bad regex repetition range")
  }
  let min = low.trim_start(chars="0")
  let max = high.trim_start(chars="0")
  guard high.is_empty() ||
    min.length() < max.length() ||
    (min.length() == max.length() && min.to_owned() <= max.to_owned()) else {
    raise self.error("reversed regex repetition range")
  }
  let label = cursor.slice(start, cursor.offset())
  if min.is_empty() {
    if max.is_empty() {
      Optional(Loop(atom, None))
    } else if max == "1" {
      Optional(atom)
    } else {
      Optional(Loop(atom, Some(label)))
    }
  } else {
    Loop(atom, Some(label))
  }
}
