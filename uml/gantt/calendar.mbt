///|
let weekday_names : FixedArray[String] = [
  "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday",
]

///|
priv struct DateRule {
  first : Int32
  last : Int32
  opened : Bool
}

///|
priv struct Calendar {
  weekdays : Array[Bool?]
  dates : Array[DateRule]
}

///|
fn Calendar::new() -> Calendar {
  { weekdays: Array::make(DAYS_PER_WEEK, None), dates: [], }
}

///|
fn Calendar::with_overrides(self : Calendar, other : Calendar) -> Calendar {
  {
    weekdays: Array::makei(DAYS_PER_WEEK, day => {
      match other.weekdays[day] {
        Some(opened) => Some(opened)
        None => self.weekdays[day]
      }
    }),
    dates: [..self.dates, ..other.dates],
  }
}

///|
fn weekday_index(name : String) -> Int32? {
  for index, day in weekday_names {
    if name.equal_ignore_ascii_case(day) ||
      name.equal_ignore_ascii_case(day[:3].to_owned()) {
      return Some(index)
    }
  }
  None
}

///|
fn Calendar::is_open(self : Calendar, day : Int32) -> Bool {
  for index = self.dates.length() - 1; index >= 0; index = index - 1 {
    let rule = self.dates[index]
    if rule.first <= day && day <= rule.last {
      return rule.opened
    }
  }
  self.weekdays[day % DAYS_PER_WEEK].unwrap_or(true)
}

///|
fn Calendar::days_in_week(self : Calendar) -> Int32 {
  self.weekdays.iter().filter(day => day != Some(false)).count()
}

///|
fn Calendar::advance(
  self : Calendar,
  start : Int32,
  upper : Int32,
  effort : Int32,
) -> Int32? {
  let mut remaining = effort
  for day in start..<upper {
    if self.is_open(day) {
      remaining -= 1
      if remaining == 0 {
        return Some(day + 1)
      }
    }
  }
  None
}

///|
fn Calendar::rewind(
  self : Calendar,
  end : Int32,
  lower : Int32,
  effort : Int32,
) -> Int32? {
  let mut remaining = effort
  for day = end - 1; day >= lower; day = day - 1 {
    if self.is_open(day) {
      remaining -= 1
      if remaining == 0 {
        return Some(day)
      }
    }
  }
  None
}

///|
fn Calendar::runs(
  self : Calendar,
  start : Int32,
  end : Int32,
  open : Bool,
) -> Array[(Int32, Int32)] {
  let ranges = []
  let mut first = None
  for day in start..<end {
    if self.is_open(day) == open {
      if first is None {
        first = Some(day)
      }
    } else if first is Some(previous) {
      ranges.push((previous, day))
      first = None
    }
  }
  if first is Some(previous) {
    ranges.push((previous, end))
  }
  ranges
}

///|
fn calendar_status(
  cursor : @tokenizer.Cursor,
  line : Int32,
) -> Bool raise @tokenizer.ParseError {
  guard cursor.gantt_consume("is") || cursor.gantt_consume("are") else {
    raise @tokenizer.SyntaxError(
      line, "expected 'is' or 'are' in a Gantt calendar rule",
    )
  }
  match cursor.gantt_token().to_lower() {
    "open" | "opened" => true
    "close" | "closed" => false
    _ =>
      raise @tokenizer.SyntaxError(line, "expected an open or closed Gantt day")
  }
}

///|
priv enum CalendarSubject {
  Weekday(Int32)
  Dates(Int32, Int32)
}

///|
priv struct TaskCalendarRule {
  subject : CalendarSubject
  opened : Bool
  task : String
  line : Int32
}

///|
fn Calendar::apply(
  self : Calendar,
  subject : CalendarSubject,
  opened : Bool,
) -> Unit {
  match subject {
    Weekday(day) => self.weekdays[day] = Some(opened)
    Dates(first, last) => self.dates.push({ first, last, opened, })
  }
}

///|
fn Calendar::parse_line(
  self : Calendar,
  overrides : Array[TaskCalendarRule],
  cursor : @tokenizer.Cursor,
  line : Int32,
) -> Bool raise @tokenizer.ParseError {
  let saved = cursor.offset()
  let subject = cursor.gantt_token()
  let subject = if weekday_index(subject) is Some(day) {
    Weekday(day)
  } else {
    ignore(cursor.restore(saved))
    guard subject.get_char(0) is Some(first) && first.is_ascii_digit() else {
      return false
    }
    let first = cursor.gantt_date(line)
    let last = if cursor.gantt_consume("to") {
      cursor.gantt_date(line)
    } else {
      first
    }
    guard last >= first else {
      raise @tokenizer.SyntaxError(
        line, "Gantt calendar range ends before it starts",
      )
    }
    Dates(first, last)
  }
  let opened = calendar_status(cursor, line)
  if cursor.gantt_consume("for") {
    let task = cursor.gantt_label(line)
    if subject is Weekday(_) && !opened {
      // PlantUML applies weekday closures to the project even with a task qualifier.
      self.apply(subject, opened)
    } else {
      overrides.push({ subject, opened, task, line, })
    }
  } else {
    self.apply(subject, opened)
  }
  true
}
