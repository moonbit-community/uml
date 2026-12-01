///|
priv enum Node {
  Start
  Action(String)
  Gateway
}

///|
priv struct Positioned {
  node : Node
  mut row : Int32
  mut col : Int32
}

///|
priv struct Connection {
  source : Int32
  target : Int32
  line : Int32
}

///|
priv struct Builder {
  nodes : Array[Positioned]
  connections : Array[Connection]
  mut row : Int32
  mut col : Int32
  mut current : Int32
  mut rows : Int32
  mut cols : Int32
}

///|
priv struct Branch {
  entry : Int32
  line : Int32
  mut exit : Int32?
}

///|
fn Builder::add(self : Builder, node : Node, line : Int32) -> Int32 {
  // Insertion moves later columns on all rows, not just the current lane.
  for entry in self.nodes {
    if entry.col > self.col {
      entry.col += 1
    }
  }
  self.col += 1
  self.cols += 1
  let index = self.nodes.length()
  self.nodes.push({ node, row: self.row, col: self.col, })
  self.connections.push({ source: self.current, target: index, line, })
  self.current = index
  index
}

///|
fn Builder::resume_at(self : Builder, target : Int32) -> Unit {
  let anchor = self.nodes[target]
  for entry in self.nodes {
    if entry.row > anchor.row {
      entry.row += 1
    }
  }
  self.row = anchor.row + 1
  self.col = anchor.col
  self.current = target
  self.rows += 1
}

///|
fn Builder::jump(self : Builder, target : Int32, line : Int32) -> Unit {
  self.connections.push({ source: self.current, target, line, })
  self.resume_at(target)
}

///|
fn id_char(char : Char) -> Bool {
  @identifier.is_identifier_char(char) || char is ('.' | '@')
}

///|
fn valid_id(id : String) -> Bool {
  !id.is_empty() && id.iter().all(id_char)
}

///|
pub fn parse(lines : Array[String]) -> BpmDiagram raise @tokenizer.ParseError {
  let builder : Builder = {
    nodes: [{ node: Start, row: 0, col: 0, }],
    connections: [],
    row: 0,
    col: 0,
    current: 0,
    rows: 1,
    cols: 1,
  }
  let branches : Array[Branch] = []
  let ids : Map[String, Int32] = Map([])
  for index, raw in lines {
    let source = raw.trim().to_owned()
    let line = index + 1
    if source.is_empty() || source.has_prefix("'") {
      continue
    }
    if source.has_prefix(":") && source.has_suffix(";") {
      ignore(
        builder.add(Action(source[1:source.length() - 1].to_owned()), line),
      )
      continue
    }
    if source.has_suffix("<+>") {
      let head = source[:source.length() - 3]
      let id = if head.has_suffix(":") {
        head[:head.length() - 1].to_owned()
      } else {
        head.to_owned()
      }
      guard valid_id(id) else {
        raise @tokenizer.SyntaxError(line, "expected a BPM gateway id")
      }
      guard !ids.contains(id) else {
        raise @tokenizer.SyntaxError(line, "duplicate BPM gateway: \{id}")
      }
      ids[id] = builder.add(Gateway, line)
      continue
    }
    match @tokenizer.syntax_words(source) {
      [verb, id] if verb.equal_ignore_ascii_case("resume") ||
        verb.equal_ignore_ascii_case("goto") => {
        guard ids.get(id) is Some(target) else {
          raise @tokenizer.SyntaxError(line, "unknown BPM gateway: \{id}")
        }
        if verb.equal_ignore_ascii_case("goto") {
          builder.jump(target, line)
        } else {
          builder.resume_at(target)
        }
      }
      [first, second] if first.equal_ignore_ascii_case("new") &&
        second.equal_ignore_ascii_case("branch") =>
        branches.push({ entry: builder.add(Gateway, line), line, exit: None, })
      [only] if only.equal_ignore_ascii_case("else") => {
        guard branches.last() is Some(branch) else {
          raise @tokenizer.SyntaxError(line, "else without a BPM branch")
        }
        match branch.exit {
          None => branch.exit = Some(builder.add(Gateway, line))
          Some(exit) => builder.jump(exit, line)
        }
        builder.resume_at(branch.entry)
      }
      [first, second] if first.equal_ignore_ascii_case("end") &&
        second.equal_ignore_ascii_case("branch") => {
        guard branches.pop() is Some(branch) && branch.exit is Some(exit) else {
          raise @tokenizer.SyntaxError(
            line, "end branch requires a BPM branch with else",
          )
        }
        builder.jump(exit, line)
      }
      _ => raise @tokenizer.SyntaxError(line, "unsupported BPM command")
    }
  }
  if branches.last() is Some(branch) {
    raise @tokenizer.SyntaxError(branch.line, "unclosed BPM branch")
  }
  builder.grid()
}
