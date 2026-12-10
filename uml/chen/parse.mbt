///|
priv enum Kind {
  Entity
  Relationship
  Attribute
  Specialization
}

///|
priv struct Colors {
  fill : String?
  stroke : String?
}

///|
priv struct Item {
  name : String
  label : String
  kind : Kind
  decorations : Array[String]
  colors : Colors
}

///|
priv enum MiddleMark {
  Subset
  Superset
}

///|
const NEAR_RANK_GAP : Int32 = 1

///|
const FAR_RANK_GAP : Int32 = 2

///|
priv struct Association {
  source : Int32
  target : Int32
  label : String?
  total : Bool
  stroke : String?
  middle : MiddleMark?
  rank_gap : Int32
}

///|
pub struct ChenDiagram {
  priv items : Array[Item]
  priv links : Array[Association]
  priv left_to_right : Bool
}

///|
fn name_char(c : Char) -> Bool {
  c.is_ascii_alphabetic() ||
  c.is_ascii_digit() ||
  c.to_int() >= 0x80 ||
  c == '_' ||
  c == '.'
}

///|
fn read_colors(
  cursor : @tokenizer.Cursor,
  default_fill : Bool,
  line : Int32,
) -> Colors raise @tokenizer.ParseError {
  guard cursor.consume('#') else { return { fill: None, stroke: None, } }
  let specification = cursor.take_while(c => {
    !c.is_whitespace() && c != '{' && c != '}'
  })
  let mut fill = None
  let mut stroke = None
  for item in specification.split(";") {
    let parts = item.split(":").to_array()
    let (role, raw) = match parts {
      [raw] => (if default_fill { "back" } else { "line" }, raw)
      [role, raw] => (role.to_lower().to_owned(), raw)
      _ => raise @tokenizer.SyntaxError(line, "invalid Chen color")
    }
    let value = raw.trim(chars="#").to_owned()
    guard !value.is_empty() &&
      value.iter().all(c => c.is_ascii_alphabetic() || c.is_ascii_digit()) else {
      raise @tokenizer.SyntaxError(
        line, "expected a Chen color name or hex value",
      )
    }
    match role {
      "back" => fill = Some(value)
      "line" => stroke = Some(value)
      _ => raise @tokenizer.SyntaxError(line, "unsupported Chen color role")
    }
  }
  { fill, stroke, }
}

///|
fn declaration(
  cursor : @tokenizer.Cursor,
  kind : Kind,
  line : Int32,
) -> (Item, Bool) raise @tokenizer.ParseError {
  cursor.skip_inline_spaces()
  let display = if cursor.peek() is Some('"') {
    guard cursor.take_quoted_value() is Some(label) else {
      raise @tokenizer.SyntaxError(line, "unclosed Chen display name")
    }
    cursor.skip_inline_spaces()
    guard cursor
      .take_while(Char::is_ascii_alphabetic)
      .equal_ignore_ascii_case("as") &&
      cursor.consume_inline_space1() else {
      raise @tokenizer.SyntaxError(line, "a quoted Chen name requires an alias")
    }
    cursor.skip_inline_spaces()
    Some(label)
  } else {
    None
  }
  let name = if kind is Attribute {
    cursor
    .take_while(c => name_char(c) || c == ':' || c == ' ' || c == '\t')
    .trim()
    .to_owned()
  } else {
    cursor.take_while(name_char)
  }
  guard !name.is_empty() else {
    raise @tokenizer.SyntaxError(line, "expected a Chen name")
  }
  cursor.skip_inline_spaces()
  let decorations = []
  while cursor.take_stereotype_value() is Some(stereotype) {
    decorations.push(stereotype)
    cursor.skip_inline_spaces()
  }
  let colors = read_colors(cursor, !(kind is Attribute), line)
  cursor.skip_inline_spaces()
  let has_brace = cursor.consume('{')
  cursor.skip_inline_spaces()
  let closed = has_brace && cursor.consume('}')
  cursor.skip_inline_spaces()
  guard cursor.is_eof() && (kind is Attribute || has_brace) else {
    raise @tokenizer.SyntaxError(
      line, "expected a Chen declaration or attribute body",
    )
  }
  (
    { name, label: display.unwrap_or(name), kind, decorations, colors, },
    has_brace && !closed,
  )
}

///|
fn read_association(
  cursor : @tokenizer.Cursor,
  names : Map[String, Int32],
  line : Int32,
) -> Association raise @tokenizer.ParseError {
  let from = cursor.take_while(name_char)
  cursor.skip_inline_spaces()
  let total = cursor.consume('=')
  guard total || cursor.consume('-') else {
    raise @tokenizer.SyntaxError(
      line, "expected a Chen association or declaration",
    )
  }
  let label = if cursor.consume('(') {
    let start = cursor.offset()
    let left = cursor.take_while(name_char)
    guard !left.is_empty() && cursor.consume(',') else {
      raise @tokenizer.SyntaxError(line, "expected a Chen cardinality pair")
    }
    cursor.skip_inline_spaces()
    let right = cursor.take_while(name_char)
    let end = cursor.offset()
    guard !right.is_empty() && cursor.consume(')') else {
      raise @tokenizer.SyntaxError(line, "expected a Chen cardinality pair")
    }
    Some("(" + cursor.slice(start, end) + ")")
  } else {
    let value = cursor.take_while(name_char)
    if value.is_empty() {
      None
    } else {
      Some(value)
    }
  }
  guard cursor.consume('-') || cursor.consume('=') else {
    raise @tokenizer.SyntaxError(
      line, "expected '-' or '=' after Chen cardinality",
    )
  }
  cursor.skip_inline_spaces()
  let to = cursor.take_while(name_char)
  cursor.skip_inline_spaces()
  let colors = read_colors(cursor, false, line)
  cursor.skip_inline_spaces()
  guard cursor.is_eof() else {
    raise @tokenizer.SyntaxError(line, "unsupported Chen association")
  }
  guard names.get(from) is Some(source) else {
    raise @tokenizer.SyntaxError(line, "unknown Chen endpoint \{from}")
  }
  guard names.get(to) is Some(target) else {
    raise @tokenizer.SyntaxError(line, "unknown Chen endpoint \{to}")
  }
  {
    source,
    target,
    label,
    total,
    stroke: colors.stroke,
    middle: None,
    rank_gap: if label is Some(_) {
      FAR_RANK_GAP
    } else {
      NEAR_RANK_GAP
    },
  }
}

///|
fn specialization_endpoint(
  names : Map[String, Int32],
  name : String,
  line : Int32,
) -> Int32 raise @tokenizer.ParseError {
  guard names.get(name) is Some(endpoint) else {
    raise @tokenizer.SyntaxError(
      line,
      "unknown Chen specialization endpoint \{name}",
    )
  }
  endpoint
}

///|
fn read_specialization(
  cursor : @tokenizer.Cursor,
  names : Map[String, Int32],
  items : Array[Item],
  links : Array[Association],
  line : Int32,
) -> Bool raise @tokenizer.ParseError {
  let start = cursor.offset()
  let from = cursor.take_while(name_char)
  cursor.skip_inline_spaces()
  let total = cursor.consume('=')
  guard (total || cursor.consume('-')) &&
    cursor.peek() is Some('<' | '>' as direction) else {
    ignore(cursor.restore(start))
    return false
  }
  ignore(cursor.advance())
  guard cursor.consume('-') || cursor.consume('=') else {
    raise @tokenizer.SyntaxError(
      line, "expected '-' or '=' after Chen specialization direction",
    )
  }
  let source = specialization_endpoint(names, from, line)
  cursor.skip_inline_spaces()
  let name = cursor.take_while(name_char)
  cursor.skip_inline_spaces()
  if cursor.consume('{') {
    guard direction == '>' && (name == "d" || name == "o" || name == "U") else {
      raise @tokenizer.SyntaxError(
        line, "expected d, o, or U after '>' in grouped Chen specialization",
      )
    }
    let targets = []
    while true {
      cursor.skip_inline_spaces()
      let target = cursor.take_while(name_char)
      guard !target.is_empty() else {
        raise @tokenizer.SyntaxError(
          line, "expected a Chen specialization member",
        )
      }
      targets.push(specialization_endpoint(names, target, line))
      cursor.skip_inline_spaces()
      if cursor.consume('}') {
        break
      }
      guard cursor.consume(',') else {
        raise @tokenizer.SyntaxError(
          line, "expected ',' or '}' after Chen specialization member",
        )
      }
    }
    cursor.skip_inline_spaces()
    let colors = read_colors(cursor, true, line)
    cursor.skip_inline_spaces()
    guard cursor.is_eof() else {
      raise @tokenizer.SyntaxError(
        line, "unexpected text after grouped Chen specialization",
      )
    }
    let center = items.length()
    items.push({
      name: "\{from}/\{name}/\{center}",
      label: name,
      kind: Specialization,
      decorations: [],
      colors,
    })
    let union = name == "U"
    links.push({
      source,
      target: center,
      label: None,
      total,
      stroke: colors.stroke,
      middle: if union {
        Some(Superset)
      } else {
        None
      },
      rank_gap: NEAR_RANK_GAP,
    })
    for target in targets {
      links.push({
        source: center,
        target,
        label: None,
        total: false,
        stroke: colors.stroke,
        middle: if union {
          None
        } else {
          Some(Superset)
        },
        rank_gap: FAR_RANK_GAP,
      })
    }
  } else {
    let target = specialization_endpoint(names, name, line)
    let colors = read_colors(cursor, false, line)
    cursor.skip_inline_spaces()
    guard cursor.is_eof() else {
      raise @tokenizer.SyntaxError(
        line, "unexpected text after Chen subclass link",
      )
    }
    links.push({
      source,
      target,
      label: None,
      total,
      stroke: colors.stroke,
      middle: Some(if direction == '>' { Superset } else { Subset }),
      rank_gap: FAR_RANK_GAP,
    })
  }
  true
}

///|
pub fn parse(lines : Array[String]) -> ChenDiagram raise @tokenizer.ParseError {
  let items : Array[Item] = []
  let links : Array[Association] = []
  let names : Map[String, Int32] = Map([])
  let attributes : Set[(Int32, String)] = Set([])
  let owners : Array[(Int32, Int32)] = []
  let mut left_to_right = false
  for index, raw in lines {
    let line = index + 1
    let text = @tokenizer.strip_line_comment(raw)
    if text.is_empty() {
      continue
    }
    if text == "}" {
      guard owners.pop() is Some(_) else {
        raise @tokenizer.SyntaxError(line, "unexpected closing Chen body")
      }
      continue
    }
    let cursor = @tokenizer.Cursor::new(text)
    if owners.last() is Some((owner, _)) {
      let (item, nested) = declaration(cursor, Attribute, line)
      let key = (owner, item.name)
      guard !attributes.contains(key) else {
        raise @tokenizer.SyntaxError(
          line,
          "duplicate Chen attribute \{item.name}",
        )
      }
      attributes.insert(key)
      let source = items.length()
      items.push(item)
      links.push({
        source,
        target: owner,
        label: None,
        total: false,
        stroke: item.colors.stroke,
        middle: None,
        rank_gap: NEAR_RANK_GAP,
      })
      if nested {
        owners.push((source, line))
      }
      continue
    }
    if text.equal_ignore_ascii_case("left to right direction") {
      left_to_right = true
      continue
    }
    if text.equal_ignore_ascii_case("top to bottom direction") {
      left_to_right = false
      continue
    }
    let keyword = cursor.take_while(name_char).to_lower()
    let kind = match keyword {
      "entity" if cursor.consume_inline_space1() => Some(Entity)
      "relationship" if cursor.consume_inline_space1() => Some(Relationship)
      _ => None
    }
    if kind is Some(kind) {
      let (item, open) = declaration(cursor, kind, line)
      guard !names.contains(item.name) else {
        raise @tokenizer.SyntaxError(
          line,
          "duplicate Chen declaration \{item.name}",
        )
      }
      let ordinal = items.length()
      names[item.name] = ordinal
      items.push(item)
      if open {
        owners.push((ordinal, line))
      }
    } else {
      ignore(cursor.restore(0))
      if !read_specialization(cursor, names, items, links, line) {
        links.push(read_association(cursor, names, line))
      }
    }
  }
  if owners.last() is Some((_, line)) {
    raise @tokenizer.SyntaxError(line, "unclosed Chen body")
  }
  { items, links, left_to_right, }
}
