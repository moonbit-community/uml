///|
priv struct Date {
  year : Int32
  month : Int32
  day : Int32
}

///|
let month_names : FixedArray[String] = [
  "January", "February", "March", "April", "May", "June", "July", "August", "September",
  "October", "November", "December",
]

///|
fn month_length(year : Int32, month : Int32) -> Int32 {
  match month {
    2 =>
      if year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) {
        29
      } else {
        28
      }
    4 | 6 | 9 | 11 => 30
    _ => 31
  }
}

///|
fn year_start(year : Int32) -> Int32 {
  let previous = year - 1
  previous * 365 + previous / 4 - previous / 100 + previous / 400
}

///|
fn Date::ordinal(self : Date) -> Int32 {
  let mut ordinal = year_start(self.year) + self.day - 1
  for month in 1..<self.month {
    ordinal += month_length(self.year, month)
  }
  ordinal
}

///|
fn date_from_ordinal(ordinal : Int32) -> Date {
  let cycle = ordinal / 146097
  let mut year = cycle * 400 + 1
  while year_start(year + 1) <= ordinal {
    year += 1
  }
  let mut month = 1
  let mut day = ordinal - year_start(year) + 1
  while day > month_length(year, month) {
    day -= month_length(year, month)
    month += 1
  }
  { year, month, day, }
}

///|
fn unsigned_number(raw : String) -> Int32? {
  guard !raw.is_empty() && raw.iter().all(Char::is_ascii_digit) else {
    return None
  }
  Some(@string.parse_int(raw)) catch {
    _ => None
  }
}

///|
fn date_ordinal(year : String, month : Int32, day : String) -> Int32? {
  guard unsigned_number(year) is Some(year) &&
    1 <= year &&
    year <= 9999 &&
    1 <= month &&
    month <= 12 &&
    unsigned_number(day) is Some(day) &&
    1 <= day &&
    day <= month_length(year, month) else {
    return None
  }
  Some(Date::{ year, month, day, }.ordinal())
}

///|
fn numeric_date(raw : String) -> Int32? {
  let delimiter = if raw.contains("/") { "/" } else { "-" }
  guard raw.split(delimiter).to_array() is [year, month, day] &&
    unsigned_number(month.to_owned()) is Some(month) else {
    return None
  }
  date_ordinal(year.to_owned(), month, day.to_owned())
}

///|
fn named_month(raw : String) -> Int32? {
  for index, name in month_names {
    if raw.equal_ignore_ascii_case(name) ||
      raw.equal_ignore_ascii_case(name[:3].to_owned()) {
      return Some(index + 1)
    }
  }
  None
}

///|
fn Date::month_name(self : Date) -> String {
  month_names[self.month - 1]
}
