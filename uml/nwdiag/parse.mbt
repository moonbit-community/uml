///|
priv struct Network {
  name : String
  visible : Bool
  mut address : String?
  mut description : String?
}

///|
priv struct Membership {
  row : Int32
  mut address : String
}

///|
priv struct Host {
  name : String
  mut description : String?
  memberships : Array[Membership]
}

///|
pub struct NwdiagDiagram {
  priv networks : Array[Network]
  priv attachment_order : Array[Host]
}

///|
fn name_char(c : Char) -> Bool {
  @identifier.is_identifier_char(c) || c == '-' || c == '.'
}

///|
fn read_value(
  cursor : @tokenizer.Cursor,
  line : Int32,
  attribute~ : Bool,
) -> String raise @tokenizer.ParseError {
  cursor.skip_inline_spaces()
  if cursor.peek() == Some('"') {
    guard cursor.take_quoted_value() is Some(value) else {
      raise @tokenizer.SyntaxError(line, "unterminated quoted value")
    }
    return value
  }
  let value = if attribute {
    cursor.take_while(c => c != ',' && c != ']' && !c.is_whitespace())
  } else {
    cursor.take_rest_trimmed()
  }
  guard !value.is_empty() else {
    raise @tokenizer.SyntaxError(line, "expected a property value")
  }
  value
}

///|
fn host_properties(
  cursor : @tokenizer.Cursor,
  line : Int32,
) -> Map[String, String] raise @tokenizer.ParseError {
  let properties : Map[String, String] = Map([])
  if cursor.consume('[') {
    while true {
      cursor.skip_inline_spaces()
      if cursor.consume(']') {
        break
      }
      let key = cursor.take_while(@identifier.is_identifier_char)
      cursor.skip_inline_spaces()
      guard !key.is_empty() && cursor.consume('=') else {
        raise @tokenizer.SyntaxError(line, "expected a host property or ']'")
      }
      properties[key] = read_value(cursor, line, attribute=true)
      cursor.skip_inline_spaces()
      ignore(cursor.consume(','))
    }
  }
  cursor.skip_inline_spaces()
  guard cursor.is_eof() else {
    raise @tokenizer.SyntaxError(line, "unexpected text after host declaration")
  }
  properties
}

///|
fn Host::connect(self : Host, row : Int32, address : String) -> Unit {
  if self.memberships.last() is Some(connection) && connection.row == row {
    if !address.is_empty() {
      connection.address = address
    }
  } else {
    self.memberships.push({ row, address, })
  }
}

///|
pub fn parse(
  lines : Array[String],
) -> NwdiagDiagram raise @tokenizer.ParseError {
  let networks : Array[Network] = []
  let hosts : Map[String, Host] = Map([])
  let declared : Array[Host] = []
  let attachment_order : Array[Host] = []
  let queued : Set[String] = Set([])
  let mut current : Int32? = None
  for index, raw in lines {
    let line = index + 1
    let source = @tokenizer.strip_line_comment(raw)
    guard !source.is_empty() && !source.has_prefix("//") else { continue }
    if source == "}" {
      current = None
      continue
    }
    if source == "{" || source == "nwdiag" {
      continue
    }
    let cursor = @tokenizer.Cursor::new(
      source.trim_end(chars=";").trim_end().to_owned(),
    )
    let name = cursor.take_while(name_char)
    cursor.skip_inline_spaces()
    if name == "nwdiag" && cursor.remaining() == "{" {
      continue
    }
    if name == "group" && cursor.remaining().has_suffix("{") {
      raise @tokenizer.SyntaxError(line, "nwdiag groups are not supported")
    }
    if name == "network" && cursor.remaining().has_suffix("{") {
      guard current is None else {
        raise @tokenizer.SyntaxError(line, "cannot nest networks")
      }
      let network_name = cursor.take_while(name_char)
      cursor.skip_inline_spaces()
      guard cursor.consume('{') && cursor.is_eof() else {
        raise @tokenizer.SyntaxError(line, "expected 'network NAME {'")
      }
      if networks.is_empty() && !declared.is_empty() {
        networks.push({
          name: "",
          visible: false,
          address: None,
          description: None,
        })
        // Implicit attachments don't enter the placement queue until finalization.
        for host in declared {
          host.connect(0, "")
        }
      }
      current = Some(networks.length())
      networks.push({
        name: network_name,
        visible: true,
        address: None,
        description: None,
      })
      continue
    }
    if cursor.consume('=') {
      guard current is Some(row) else {
        raise @tokenizer.SyntaxError(line, "property outside a network")
      }
      let value = read_value(cursor, line, attribute=false)
      cursor.skip_inline_spaces()
      guard cursor.is_eof() else {
        raise @tokenizer.SyntaxError(
          line, "unexpected text after network property",
        )
      }
      match name.to_lower() {
        "address" => networks[row].address = Some(value)
        "description" => networks[row].description = Some(value)
        _ =>
          raise @tokenizer.SyntaxError(
            line,
            "unsupported network property: " + name,
          )
      }
      continue
    }
    guard !name.is_empty() else {
      raise @tokenizer.SyntaxError(
        line, "expected a network or host declaration",
      )
    }
    let properties = host_properties(cursor, line)
    let host = match hosts.get(name) {
      Some(host) => host
      None => {
        let host = { name, description: None, memberships: [], }
        hosts[name] = host
        declared.push(host)
        host
      }
    }
    if properties.get("description") is Some(text) {
      host.description = Some(text)
    }
    let address = properties.get("address").unwrap_or("")
    if current is Some(row) {
      host.connect(row, address)
      if !queued.contains(name) {
        queued.insert(name)
        attachment_order.push(host)
      }
    } else if !address.is_empty() {
      for connection in host.memberships {
        if connection.address.is_empty() {
          connection.address = address
          break
        }
      }
    }
  }
  if networks.is_empty() {
    networks.push({
      name: "",
      visible: false,
      address: None,
      description: None,
    })
  }
  for host in declared {
    if host.memberships.is_empty() {
      host.connect(0, "")
    }
    if !queued.contains(host.name) {
      attachment_order.push(host)
    }
  }
  { networks, attachment_order, }
}
