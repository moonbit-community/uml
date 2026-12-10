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
  end : Int32
  milestone : Bool
  dependency : (Int32, Bool)?
  work : Array[(Int32, Int32)]
}

///|
fn ScheduleTask::start(self : ScheduleTask) -> Int32 {
  self.work[0].0
}

///|
pub struct GanttDiagram {
  priv tasks : Array[ScheduleTask]
  priv origin : Int32
  priv end : Int32
  priv dated : Bool
  priv footbox : Bool
  priv calendar : Calendar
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
  self.attempt(cursor => {
    guard cursor.gantt_token().equal_ignore_ascii_case(word) else {
      return None
    }
    Some(())
  })
  is Some(_)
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
  self.attempt(cursor => {
    guard cursor.skip_while(c => c == '-') > 0 && cursor.consume('>') else {
      return None
    }
    Some(())
  })
  is Some(_)
}

///|
fn read_task_clauses(
  task : Declaration,
  cursor : @tokenizer.Cursor,
  calendar : Calendar,
  line : Int32,
) -> Unit raise @tokenizer.ParseError {
  while true {
    match cursor.gantt_token().to_lower() {
      "lasts" => {
        let amount = unsigned_number(cursor.gantt_token())
        let scale = match cursor.gantt_token().to_lower() {
          "day" | "days" => 1
          "week" | "weeks" => calendar.days_in_week()
          _ =>
            raise @tokenizer.SyntaxError(
              line, "Gantt duration must use days or weeks",
            )
        }
        guard amount is Some(amount) &&
          amount > 0 &&
          scale > 0 &&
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
  calendar : Calendar,
  overrides : Array[TaskCalendarRule],
) -> GanttDiagram raise @tokenizer.ParseError {
  let origin = date.unwrap_or(Date::{ year: 1970, month: 1, day: 1, }.ordinal())
  let limit = origin + MAX_TIMELINE_DAYS
  let task_calendars : Map[Int32, Calendar] = Map([])
  for rule in overrides {
    let id = lookup_task(ids, rule.task, rule.line)
    let task_calendar = match task_calendars.get(id) {
      Some(task_calendar) => task_calendar
      None => {
        let task_calendar = Calendar::new()
        task_calendars[id] = task_calendar
        task_calendar
      }
    }
    task_calendar.apply(rule.subject, rule.opened)
  }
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
    let calendar = match task_calendars.get(index) {
      Some(task_calendar) => calendar.with_overrides(task_calendar)
      None => calendar
    }
    let mut start = origin
    let mut dependency = None
    if predecessors[index] is Some((source, at_end)) {
      let earlier = scheduled[source].unwrap()
      start = if at_end {
        earlier.end - (if task.milestone { 1 } else { 0 })
      } else {
        earlier.start()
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
      guard last <= limit &&
        calendar.rewind(last, origin, duration) is Some(first) else {
        raise @tokenizer.SyntaxError(
          task.line,
          "not enough working days before the Gantt task end",
        )
      }
      start = first
    }
    guard task.end is None || date is Some(_) else {
      raise @tokenizer.SyntaxError(
        task.line,
        "Gantt task dates need a project start",
      )
    }
    guard start >= origin && start < limit else {
      raise @tokenizer.SyntaxError(
        task.line,
        "Gantt task starts outside the supported project timeline",
      )
    }
    let stop = if task.milestone {
      start + 1
    } else if task.end is Some(stop) {
      stop
    } else {
      guard calendar.advance(start, limit, task.duration.unwrap_or(1))
        is Some(stop) else {
        raise @tokenizer.SyntaxError(
          task.line,
          "not enough working days within the supported Gantt timeline",
        )
      }
      stop
    }
    guard stop > start && stop <= limit else {
      raise @tokenizer.SyntaxError(
        task.line,
        "Gantt task falls outside the supported project timeline",
      )
    }
    let work = if task.milestone {
      [(start, stop)]
    } else {
      calendar.runs(start, stop, true)
    }
    guard !work.is_empty() else {
      raise @tokenizer.SyntaxError(
        task.line,
        "Gantt task dates contain no working days",
      )
    }
    if !task.milestone && task.end is Some(_) && task.duration is Some(duration) {
      let available = work.fold(init=0, (total, run) => total + run.1 - run.0)
      guard available == duration else {
        raise @tokenizer.SyntaxError(
          task.line,
          "Gantt task dates disagree with its working duration",
        )
      }
    }
    scheduled[index] = Some({
      label: task.label,
      end: stop,
      milestone: task.milestone,
      dependency,
      work,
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
  { tasks, origin, end, dated: date is Some(_), footbox, calendar, }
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
  let calendar = Calendar::new()
  let overrides : Array[TaskCalendarRule] = []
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
    } else if calendar.parse_line(overrides, cursor, line) {
      ()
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
        read_task_clauses(task, cursor, calendar, line)
      }
    }
    guard cursor.gantt_done() else {
      raise @tokenizer.SyntaxError(line, "unexpected input after Gantt command")
    }
  }
  schedule(declarations, ids, date, footbox, calendar, overrides)
}
