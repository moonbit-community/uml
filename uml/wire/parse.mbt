///|
priv struct Point {
  x : Double
  y : Double
}

///|
priv struct Offset {
  relative : Double
  fixed : Double
}

///|
priv enum Instruction {
  Place(Int32)
  NewColumn
  Goto(Point)
  Move(Point)
  Print(String)
}

///|
priv struct Component {
  name : String
  path : String
  width : Double
  height : Double
  color : String?
  instructions : Array[Instruction]
}

///|
priv struct Link {
  source : Int32
  target : Int32
  port : (Offset, Offset)?
  vertical : Bool
  bus : Bool
  backward : Bool
  forward : Bool
  color : String?
  label : String
}

///|
priv struct Spot {
  component : Int32
  port : (Offset, Offset)?
  color : String?
}

///|
pub struct WireDiagram {
  priv components : Array[Component]
  priv links : Array[Link]
  priv spots : Array[Spot]
}

///|
fn name_char(c : Char) -> Bool {
  c.is_ascii_alphabetic() || c.is_ascii_digit() || c == '_'
}

///|
fn wire_indent(prefix : String) -> Int32 {
  prefix.replace(old="    ", new="\t").length()
}

///|
fn require(
  cursor : @tokenizer.Cursor,
  char : Char,
  line : Int32,
) -> Unit raise @tokenizer.ParseError {
  cursor.skip_inline_spaces()
  guard cursor.consume(char) else {
    raise @tokenizer.SyntaxError(line, "expected '\{char}' in Wire command")
  }
  cursor.skip_inline_spaces()
}

///|
fn integer(
  cursor : @tokenizer.Cursor,
  line : Int32,
  signed~ : Bool,
) -> Double raise @tokenizer.ParseError {
  let start = cursor.offset()
  if signed {
    ignore(cursor.consume('-') || cursor.consume('+'))
  }
  ignore(cursor.skip_while(Char::is_ascii_digit))
  let raw = cursor.slice(start, cursor.offset())
  let value = @string.parse_int(raw) catch {
    _ =>
      raise @tokenizer.SyntaxError(line, "expected an integer in Wire command")
  }
  value.to_double()
}

///|
fn read_color(
  cursor : @tokenizer.Cursor,
  line : Int32,
) -> String? raise @tokenizer.ParseError {
  cursor.skip_inline_spaces()
  guard cursor.consume('#') else { return None }
  let name = cursor.take_while(name_char)
  guard !name.is_empty() else {
    raise @tokenizer.SyntaxError(line, "expected a Wire color")
  }
  cursor.skip_inline_spaces()
  Some("#" + name)
}

///|
fn end_command(
  cursor : @tokenizer.Cursor,
  line : Int32,
) -> Unit raise @tokenizer.ParseError {
  cursor.skip_inline_spaces()
  guard cursor.is_eof() else {
    raise @tokenizer.SyntaxError(line, "unexpected text after Wire command")
  }
}

///|
fn read_offset(
  cursor : @tokenizer.Cursor,
  line : Int32,
) -> Offset raise @tokenizer.ParseError {
  let value = integer(cursor, line, signed=true)
  if cursor.consume('%') {
    let fixed = if cursor.peek() is Some('+' | '-') {
      integer(cursor, line, signed=true)
    } else {
      0.0
    }
    { relative: value / 100.0, fixed, }
  } else {
    { relative: 0.0, fixed: value, }
  }
}

///|
fn read_port(
  cursor : @tokenizer.Cursor,
  line : Int32,
) -> (Offset, Offset)? raise @tokenizer.ParseError {
  if !cursor.consume('(') {
    return None
  }
  cursor.skip_inline_spaces()
  let x = read_offset(cursor, line)
  require(cursor, ',', line)
  let y = read_offset(cursor, line)
  require(cursor, ')', line)
  Some((x, y))
}

///|
fn find_component(
  components : Map[String, Int32],
  name : String,
  line : Int32,
) -> Int32 raise @tokenizer.ParseError {
  guard components.get(name) is Some(index) else {
    raise @tokenizer.SyntaxError(line, "unknown Wire component: \{name}")
  }
  index
}

///|
fn read_link(
  cursor : @tokenizer.Cursor,
  name : String,
  components : Map[String, Int32],
  line : Int32,
) -> Link raise @tokenizer.ParseError {
  let port = read_port(cursor, line)
  cursor.skip_inline_spaces()
  let backward = cursor.consume('<')
  let style = cursor.take_while(c => c == '-' || c == '=')
  guard style.length() >= 1 && style.length() <= 2 else {
    raise @tokenizer.SyntaxError(line, "expected a Wire connector")
  }
  let forward = cursor.consume('>')
  cursor.skip_inline_spaces()
  let target_name = cursor.take_while(c => name_char(c) || c == '.')
  let color = read_color(cursor, line)
  let label = if cursor.consume(':') { cursor.take_rest_trimmed() } else { "" }
  end_command(cursor, line)
  let source = find_component(components, name, line)
  let target = find_component(components, target_name, line)
  {
    source,
    target,
    port,
    vertical: style == "--" || style == "==",
    bus: !style.contains("-"),
    backward,
    forward,
    color,
    label,
  }
}

///|
pub fn parse(lines : Array[String]) -> WireDiagram raise @tokenizer.ParseError {
  let diagram : WireDiagram = {
    components: [
      {
        name: "",
        path: "",
        width: 0.0,
        height: 0.0,
        color: None,
        instructions: [],
      },
    ],
    links: [],
    spots: [],
  }
  let names : Map[String, Int32] = Map([])
  let lineage : Array[Int32] = [0]
  for index, raw in lines {
    let line = index + 1
    let cursor = @tokenizer.Cursor::new(
      @tokenizer.strip_line_comment_preserving_indent(raw),
    )
    let prefix = cursor.take_while(c => c == ' ' || c == '\t')
    if cursor.is_eof() {
      continue
    }
    let level = wire_indent(prefix)
    let marker = cursor.peek()
    let command = cursor.take_while(c => name_char(c) || c == '.')
    cursor.skip_inline_spaces()
    if command == "spot" && cursor.peek().map_or(false, name_char) {
      let name = cursor.take_while(c => name_char(c) || c == '.')
      let port = read_port(cursor, line)
      let color = read_color(cursor, line)
      end_command(cursor, line)
      diagram.spots.push({
        component: find_component(names, name, line),
        port,
        color,
      })
      continue
    }
    if marker != Some('*') &&
      marker != Some('-') &&
      !(["print", "goto", "move"].contains(command) &&
      cursor.peek() == Some('(')) {
      diagram.links.push(read_link(cursor, command, names, line))
      continue
    }
    guard lineage.get(level) is Some(parent_index) else {
      raise @tokenizer.SyntaxError(
        line, "Wire indentation has no parent component",
      )
    }
    let parent = diagram.components[parent_index]
    if cursor.consume('*') {
      cursor.skip_inline_spaces()
      let name = cursor.take_while(name_char)
      guard !name.is_empty() else {
        raise @tokenizer.SyntaxError(line, "expected a Wire component name")
      }
      cursor.skip_inline_spaces()
      let (width, height) = if cursor.consume('[') {
        let width = integer(cursor, line, signed=false)
        guard cursor.consume('x') || cursor.consume('*') else {
          raise @tokenizer.SyntaxError(
            line, "expected a Wire dimension separator",
          )
        }
        let height = integer(cursor, line, signed=false)
        require(cursor, ']', line)
        (width, height)
      } else {
        (0.0, 0.0)
      }
      let color = read_color(cursor, line)
      end_command(cursor, line)
      let path = if parent.path.is_empty() {
        name
      } else {
        parent.path + "." + name
      }
      guard !names.contains(path) else {
        raise @tokenizer.SyntaxError(line, "duplicate Wire component: \{path}")
      }
      let child = diagram.components.length()
      names[path] = child
      diagram.components.push({
        name,
        path,
        width,
        height,
        color,
        instructions: [],
      })
      parent.instructions.push(Place(child))
      while lineage.length() > level + 1 {
        ignore(lineage.pop())
      }
      lineage.push(child)
    } else if cursor.skip_while(c => c == '-') > 0 {
      end_command(cursor, line)
      parent.instructions.push(NewColumn)
    } else {
      require(cursor, '(', line)
      if command == "print" {
        guard cursor.take_quoted_value() is Some(label) else {
          raise @tokenizer.SyntaxError(line, "expected quoted Wire print text")
        }
        require(cursor, ')', line)
        parent.instructions.push(Print(label))
      } else {
        let x = integer(cursor, line, signed=command == "move")
        require(cursor, ',', line)
        let y = integer(cursor, line, signed=command == "move")
        require(cursor, ')', line)
        parent.instructions.push(
          if command == "move" {
            Move({ x, y, })
          } else {
            Goto({ x, y, })
          },
        )
      }
      end_command(cursor, line)
    }
  }
  diagram
}
