///|
const MAX_TIMELINE_DAYS : Int32 = 4096

///|
const DAYS_PER_WEEK : Int32 = 7

///|
priv enum Start {
  DateAt(Int32)
  TaskAt(String, Bool)
}

///|
priv struct Declaration {
  label : String
  mut start : (Start, Int32)?
  mut end : Int32?
  mut duration : Int32?
  mut milestone : Bool
  line : Int32
}

///|
priv struct ScheduleTask {
  label : String
  start : Int32
  end : Int32
  milestone : Bool
  dependency : (Int32, Bool)?
}

///|
pub struct GanttDiagram {
  priv tasks : Array[ScheduleTask]
  priv origin : Int32
  priv end : Int32
  priv dated : Bool
  priv footbox : Bool
}

///|
fn @tokenizer.Cursor::gantt_token(self : @tokenizer.Cursor) -> String {
  self.skip_inline_spaces()
  self.take_while(c => !c.is_whitespace())
}

///|
fn @tokenizer.Cursor::gantt_consume(
  self : @tokenizer.Cursor,
  word : String,
) -> Bool {
  let saved = self.offset()
  if self.gantt_token().equal_ignore_ascii_case(word) {
    true
  } else {
    ignore(self.restore(saved))
    false
  }
}

///|
fn @tokenizer.Cursor::gantt_date(
  self : @tokenizer.Cursor,
  line : Int32,
) -> Int32 raise @tokenizer.ParseError {
  let first = self.gantt_token()
  if numeric_date(first) is Some(date) {
    return date
  }
  let lower = first.to_lower()
  let day = lower.iter().take_while(Char::is_ascii_digit).collect()
  let digits = String::from_array(day)
  let suffix = lower[digits.length():]
  if ["st", "nd", "rd", "th"].contains(suffix.to_owned()) &&
    self.gantt_consume("of") {
    if named_month(self.gantt_token()) is Some(month) &&
      date_ordinal(self.gantt_token(), month, digits) is Some(date) {
      return date
    }
  }
  raise @tokenizer.SyntaxError(line, "expected a valid Gantt date")
}

///|
fn @tokenizer.Cursor::gantt_label(
  self : @tokenizer.Cursor,
  line : Int32,
) -> String raise @tokenizer.ParseError {
  self.skip_inline_spaces()
  guard self.consume('[') else {
    raise @tokenizer.SyntaxError(line, "expected a bracketed Gantt task")
  }
  let label = self.take_while(c => c != ']').trim().to_owned()
  guard self.consume(']') && !label.is_empty() else {
    raise @tokenizer.SyntaxError(
      line, "expected a nonempty, closed Gantt task name",
    )
  }
  label
}

///|
fn @tokenizer.Cursor::gantt_instant(
  self : @tokenizer.Cursor,
  line : Int32,
) -> Start raise @tokenizer.ParseError {
  ignore(self.gantt_consume("at") || self.gantt_consume("on"))
  ignore(self.gantt_consume("the"))
  self.skip_inline_spaces()
  if self.peek() == Some('[') {
    let label = self.gantt_label(line)
    guard self.consume_literal("'s") else {
      raise @tokenizer.SyntaxError(
        line, "expected 's start or 's end after a Gantt task",
      )
    }
    match self.gantt_token().to_lower() {
      "start" => TaskAt(label, false)
      "end" => TaskAt(label, true)
      _ =>
        raise @tokenizer.SyntaxError(line, "expected Gantt task start or end")
    }
  } else {
    DateAt(self.gantt_date(line))
  }
}

///|
fn @tokenizer.Cursor::gantt_done(self : @tokenizer.Cursor) -> Bool {
  self.skip_inline_spaces()
  self.is_eof() || self.peek() == Some('\'')
}

///|
fn @tokenizer.Cursor::gantt_arrow(self : @tokenizer.Cursor) -> Bool {
  self.skip_inline_spaces()
  let saved = self.offset()
  if self.skip_while(c => c == '-') > 0 && self.consume('>') {
    true
  } else {
    ignore(self.restore(saved))
    false
  }
}

///|
fn read_task_clauses(
  task : Declaration,
  cursor : @tokenizer.Cursor,
  line : Int32,
) -> Unit raise @tokenizer.ParseError {
  while true {
    match cursor.gantt_token().to_lower() {
      "lasts" => {
        let amount = unsigned_number(cursor.gantt_token())
        let scale = match cursor.gantt_token().to_lower() {
          "day" | "days" => 1
          "week" | "weeks" => DAYS_PER_WEEK
          _ =>
            raise @tokenizer.SyntaxError(
              line, "Gantt duration must use days or weeks",
            )
        }
        guard amount is Some(amount) &&
          amount > 0 &&
          amount <= MAX_TIMELINE_DAYS / scale else {
          raise @tokenizer.SyntaxError(
            line, "Gantt duration is outside the supported range",
          )
        }
        task.duration = Some(amount * scale)
      }
      "starts" => task.start = Some((cursor.gantt_instant(line), line))
      "ends" => {
        guard cursor.gantt_instant(line) is DateAt(day) else {
          raise @tokenizer.SyntaxError(
            line, "Gantt ends requires an explicit date",
          )
        }
        task.end = Some(day + 1)
      }
      "happens" => {
        task.milestone = true
        task.start = Some((cursor.gantt_instant(line), line))
      }
      _ => raise @tokenizer.SyntaxError(line, "unsupported Gantt task clause")
    }
    if cursor.gantt_done() {
      break
    }
    guard cursor.gantt_consume("and") else {
      raise @tokenizer.SyntaxError(
        line, "expected 'and' before another Gantt task clause",
      )
    }
  }
}

///|
fn schedule(
  declarations : Array[Declaration],
  ids : Map[String, Int32],
  date : Int32?,
  footbox : Bool,
) -> GanttDiagram raise @tokenizer.ParseError {
  let origin = date.unwrap_or(0)
  let orders : Array[Array[Int32]] = Array::makei(declarations.length(), _ => [])
  let predecessors : Array[(Int32, Bool)?] = Array::make(
    declarations.length(),
    None,
  )
  let ready : Array[Int32] = []
  for index, task in declarations {
    if task.start is Some((TaskAt(id, end), line)) {
      guard ids.get(id) is Some(source) else {
        raise @tokenizer.SyntaxError(line, "unknown Gantt dependency: \{id}")
      }
      predecessors[index] = Some((source, end))
      orders[source].push(index)
    } else {
      ready.push(index)
    }
  }
  let scheduled : Array[ScheduleTask?] = Array::make(
    declarations.length(),
    None,
  )
  let mut head = 0
  let mut end = origin + 1
  while head < ready.length() {
    let index = ready[head]
    head += 1
    let task = declarations[index]
    let mut start = origin
    let mut dependency = None
    if predecessors[index] is Some((source, at_end)) {
      let earlier = scheduled[source].unwrap()
      start = if at_end {
        earlier.end - (if task.milestone { 1 } else { 0 })
      } else {
        earlier.start
      }
      if !task.milestone {
        dependency = Some((source, at_end))
      }
    } else if task.start is Some((DateAt(day), line)) {
      guard date is Some(_) else {
        raise @tokenizer.SyntaxError(
          line, "Gantt task dates need a project start",
        )
      }
      start = day
    } else if task.end is Some(last) && task.duration is Some(duration) {
      start = last - duration
    }
    guard task.end is None || date is Some(_) else {
      raise @tokenizer.SyntaxError(
        task.line,
        "Gantt task dates need a project start",
      )
    }
    let stop = if task.milestone {
      start + 1
    } else {
      task.end.unwrap_or(start + task.duration.unwrap_or(1))
    }
    guard start >= origin && stop > start && stop - origin <= MAX_TIMELINE_DAYS else {
      raise @tokenizer.SyntaxError(
        task.line,
        "Gantt task falls outside the supported project timeline",
      )
    }
    if !task.milestone &&
      task.end is Some(_) &&
      task.duration is Some(duration) &&
      stop - start != duration {
      raise @tokenizer.SyntaxError(
        task.line,
        "Gantt task dates disagree with its duration",
      )
    }
    scheduled[index] = Some({
      label: task.label,
      start,
      end: stop,
      milestone: task.milestone,
      dependency,
    })
    end = end.max(stop)
    ready.append(orders[index])
  }
  let tasks = []
  for index, task in scheduled {
    guard task is Some(task) else {
      raise @tokenizer.SyntaxError(
        declarations[index].line,
        "cyclic Gantt task dependency",
      )
    }
    tasks.push(task)
  }
  { tasks, origin, end, dated: date is Some(_), footbox, }
}

///|
fn lookup_task(
  ids : Map[String, Int32],
  name : String,
  line : Int32,
) -> Int32 raise @tokenizer.ParseError {
  guard ids.get(name) is Some(index) else {
    raise @tokenizer.SyntaxError(line, "unknown Gantt task: \{name}")
  }
  index
}

///|
pub fn parse(lines : Array[String]) -> GanttDiagram raise @tokenizer.ParseError {
  let declarations : Array[Declaration] = []
  let ids : Map[String, Int32] = Map([])
  let mut date = None
  let mut footbox = true
  for index, raw in lines {
    let line = index + 1
    let cursor = @tokenizer.Cursor::new(raw.trim().to_owned())
    if cursor.gantt_done() {
      continue
    }
    if cursor.gantt_consume("project") {
      guard declarations.is_empty() && cursor.gantt_consume("starts") else {
        raise @tokenizer.SyntaxError(
          line, "project start must precede Gantt task definitions",
        )
      }
      guard cursor.gantt_instant(line) is DateAt(value) else {
        raise @tokenizer.SyntaxError(
          line, "expected an explicit Gantt project start",
        )
      }
      date = Some(value)
    } else if cursor.gantt_consume("printscale") {
      guard cursor.gantt_consume("daily") else {
        raise @tokenizer.SyntaxError(line, "only daily printscale is supported")
      }
    } else if cursor.gantt_consume("hide") {
      guard cursor.gantt_consume("footbox") else {
        raise @tokenizer.SyntaxError(line, "unsupported Gantt hide command")
      }
      footbox = false
    } else if cursor.gantt_consume("show") {
      guard cursor.gantt_consume("footbox") else {
        raise @tokenizer.SyntaxError(line, "unsupported Gantt show command")
      }
      footbox = true
    } else {
      let then = cursor.gantt_consume("then")
      let label = cursor.gantt_label(line)
      if !then && cursor.gantt_arrow() {
        ignore(lookup_task(ids, label, line))
        let to = cursor.gantt_label(line)
        declarations[lookup_task(ids, to, line)].start = Some(
          (TaskAt(label, true), line),
        )
      } else {
        let task_id = if cursor.gantt_consume("as") {
          Some(cursor.gantt_label(line))
        } else {
          None
        }
        let task = if ids.get(label) is Some(existing) {
          guard task_id is None && !then else {
            raise @tokenizer.SyntaxError(
              line, "cannot redefine a Gantt task alias or sequence",
            )
          }
          declarations[existing]
        } else {
          let start = if then {
            guard declarations.last() is Some(previous) else {
              raise @tokenizer.SyntaxError(
                line, "Gantt then needs a preceding task",
              )
            }
            Some((TaskAt(previous.label, true), line))
          } else {
            None
          }
          let task = {
            label,
            line,
            start,
            end: None,
            duration: None,
            milestone: false,
          }
          let id = declarations.length()
          if task_id is Some(task_id) {
            guard ids.get(task_id) is None else {
              raise @tokenizer.SyntaxError(
                line,
                "duplicate Gantt task alias: \{task_id}",
              )
            }
            ids[task_id] = id
          }
          ids[label] = id
          declarations.push(task)
          task
        }
        read_task_clauses(task, cursor, line)
      }
    }
    guard cursor.gantt_done() else {
      raise @tokenizer.SyntaxError(line, "unexpected input after Gantt command")
    }
  }
  schedule(declarations, ids, date, footbox)
}
