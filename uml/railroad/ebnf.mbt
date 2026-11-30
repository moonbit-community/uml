///|
pub struct EbnfDiagram {
  priv rules : Array[Production]
}

///|
priv struct Production {
  name : String
  rail : Rail
}

///|
/// Parse the body of a PlantUML EBNF block, with one or more productions.
pub fn parse_ebnf(
  lines : Array[String],
  line_offset~ : Int32 = 0,
) -> EbnfDiagram raise @tokenizer.ParseError {
  let source : RailSource = {
    cursor: @tokenizer.Cursor::new(lines.join("\n")),
    first_line: line_offset + 1,
  }
  let cursor = source.cursor
  let rules = []
  source.ebnf_skip()
  while !cursor.is_eof() {
    let name = source.ebnf_identifier()
    source.ebnf_skip()
    source.expect('=')
    source.ebnf_skip()
    let rail = if cursor.peek() == Some(';') {
      Empty
    } else {
      source.ebnf_choice(0)
    }
    source.expect(';')
    rules.push({ name, rail, })
    source.ebnf_skip()
  }
  guard !rules.is_empty() else {
    raise source.error("expected an EBNF production")
  }
  { rules, }
}

///|
fn RailSource::ebnf_skip(self : RailSource) -> Unit raise @tokenizer.ParseError {
  let cursor = self.cursor
  while true {
    ignore(cursor.skip_while(char => char.is_whitespace()))
    guard cursor.consume_literal("(*") else { return }
    while !cursor.consume_literal("*)") {
      guard cursor.advance() is Some(_) else {
        raise self.error("unclosed EBNF comment")
      }
    }
  }
}

///|
fn RailSource::ebnf_identifier(
  self : RailSource,
) -> String raise @tokenizer.ParseError {
  guard self.cursor.peek() is Some(char) && @identifier.is_identifier_char(char) else {
    raise self.error("expected an EBNF identifier")
  }
  self.cursor.take_while(char => {
    @identifier.is_identifier_char(char) || char == '-'
  })
}

///|
fn RailSource::ebnf_choice(
  self : RailSource,
  depth : Int32,
) -> Rail raise @tokenizer.ParseError {
  self.check_nesting(depth)
  let first = self.ebnf_series(depth)
  guard self.cursor.consume('|') else { return first }
  let branches = []
  push_choice(branches, first)
  while true {
    push_choice(branches, self.ebnf_series(depth))
    guard self.cursor.consume('|') else { return choice(branches) }
  }
  choice(branches)
}

///|
fn push_ebnf_series(items : Array[Rail], item : Rail) -> Unit {
  match item {
    Series(children) => items.append(children)
    _ => items.push(item)
  }
}

///|
fn RailSource::ebnf_series(
  self : RailSource,
  depth : Int32,
) -> Rail raise @tokenizer.ParseError {
  let first = self.ebnf_factor(depth)
  guard self.cursor.peek() is Some(',' | '-') else { return first }
  let items = []
  push_ebnf_series(items, first)
  while self.cursor.peek() is Some(',' | '-') {
    let exception = self.cursor.advance() == Some('-')
    let item = self.ebnf_factor(depth)
    if exception {
      items.push(Exception(item))
    } else {
      push_ebnf_series(items, item)
    }
  }
  series(items)
}

///|
fn RailSource::ebnf_factor(
  self : RailSource,
  depth : Int32,
) -> Rail raise @tokenizer.ParseError {
  self.check_nesting(depth)
  self.ebnf_skip()
  let item = self.ebnf_atom(depth)
  self.ebnf_skip()
  guard self.cursor.consume('*') else { return item }
  guard item is Box(Reference, count) &&
    !count.is_empty() &&
    count.to_array().all(char => char.is_ascii_digit()) else {
    raise self.error("expected a numeric EBNF repetition count")
  }
  let repeated = Loop(self.ebnf_factor(depth + 1), Some(count + "×"))
  if count == "0" {
    Optional(repeated)
  } else {
    repeated
  }
}

///|
fn RailSource::ebnf_atom(
  self : RailSource,
  depth : Int32,
) -> Rail raise @tokenizer.ParseError {
  let cursor = self.cursor
  match cursor.peek() {
    Some('(' | '[' | '{') => {
      let opening = cursor.advance()
      let closing = match opening {
        Some('(') => ')'
        Some('[') => ']'
        _ => '}'
      }
      let child = self.ebnf_choice(depth + 1)
      self.expect(closing)
      match opening {
        Some('[') => Optional(child)
        Some('{') => {
          let repeated = Loop(child, None)
          if cursor.consume('-') {
            repeated
          } else {
            Optional(repeated)
          }
        }
        _ => child
      }
    }
    Some('"' | '\'' | '?' as quote) => {
      ignore(cursor.advance())
      let value = cursor.take_while(char => char != quote)
      guard cursor.consume(quote) else {
        raise self.error("unclosed EBNF terminal")
      }
      Box(
        if quote == '?' {
          Special
        } else {
          Literal
        },
        if value.is_empty() {
          " "
        } else {
          value
        },
      )
    }
    _ => Box(Reference, self.ebnf_identifier())
  }
}
