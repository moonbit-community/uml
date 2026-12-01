///|
priv enum SeriesKind {
  Bar
  Line
}

///|
priv struct Series {
  kind : SeriesKind
  name : String
  values : Array[Double?]
  color : String?
  connect : Bool
}

///|
priv enum Legend {
  Left
  Right
  Top
  Bottom
}

///|
priv struct AxisRange {
  low : Double
  high : Double
}

///|
pub struct ChartDiagram {
  priv mut title : String
  priv mut category_title : String
  priv mut value_title : String
  priv mut categories : Array[String]
  priv mut range : AxisRange?
  priv mut category_grid : Bool
  priv mut value_grid : Bool
  priv mut legend : Legend?
  priv series : Array[Series]
}

///|
fn number(value : String, line : Int32) -> Double raise @tokenizer.ParseError {
  let result = @string.parse_double(value) catch {
    _ => raise @tokenizer.SyntaxError(line, "expected a chart number")
  }
  guard !result.is_nan() && !result.is_inf() else {
    raise @tokenizer.SyntaxError(line, "chart numbers must be finite")
  }
  result
}

///|
fn read_list(
  cursor : @tokenizer.Cursor,
  line : Int32,
) -> Array[String] raise @tokenizer.ParseError {
  guard cursor.consume('[') else {
    raise @tokenizer.SyntaxError(line, "expected a chart list")
  }
  let values = []
  cursor.skip_inline_spaces()
  if cursor.consume(']') {
    return values
  }
  while true {
    cursor.skip_inline_spaces()
    let value = if cursor.peek() == Some('"') {
      guard cursor.take_quoted_value() is Some(value) else {
        raise @tokenizer.SyntaxError(line, "unclosed chart label")
      }
      value
    } else {
      cursor.take_while(c => c != ',' && c != ']').trim().to_owned()
    }
    values.push(value)
    cursor.skip_inline_spaces()
    if cursor.consume(']') {
      break
    }
    guard cursor.consume(',') else {
      raise @tokenizer.SyntaxError(line, "expected ',' or ']' in chart list")
    }
  }
  values
}

///|
fn read_title(
  cursor : @tokenizer.Cursor,
  line : Int32,
) -> String raise @tokenizer.ParseError {
  if cursor.peek() != Some('"') {
    return ""
  }
  guard cursor.take_quoted_value() is Some(title) else {
    raise @tokenizer.SyntaxError(line, "unclosed chart title")
  }
  cursor.skip_inline_spaces()
  title
}

///|
fn read_grid(
  cursor : @tokenizer.Cursor,
  line : Int32,
) -> Bool raise @tokenizer.ParseError {
  let suffix = cursor.take_rest_trimmed().to_lower()
  match suffix {
    "" => false
    "grid" => true
    _ => raise @tokenizer.SyntaxError(line, "unsupported chart axis option")
  }
}

///|
fn read_axis_number(
  cursor : @tokenizer.Cursor,
  line : Int32,
) -> Double raise @tokenizer.ParseError {
  let start = cursor.offset()
  ignore(cursor.consume('-'))
  ignore(cursor.skip_while(c => c.is_ascii_digit() || c == '.'))
  number(cursor.slice(start, cursor.offset()), line)
}

///|
fn read_series(
  cursor : @tokenizer.Cursor,
  command : String,
  line : Int32,
  index : Int32,
) -> Series raise @tokenizer.ParseError {
  let title = read_title(cursor, line)
  let values = []
  for token in read_list(cursor, line) {
    values.push(if token.is_empty() { None } else { Some(number(token, line)) })
  }
  let mut color = None
  let mut connect = false
  for flag in @tokenizer.syntax_words(cursor.take_rest_trimmed()) {
    if flag.has_prefix("#") &&
      flag.length() > 1 &&
      color is None &&
      flag[1:]
      .to_owned()
      .iter()
      .all(c => c.is_ascii_digit() || c.is_ascii_alphabetic()) {
      color = Some(flag)
    } else if command == "line" && flag.equal_ignore_ascii_case("connect") {
      connect = true
    } else {
      raise @tokenizer.SyntaxError(line, "unsupported chart series option")
    }
  }
  {
    kind: if command == "bar" {
      Bar
    } else {
      Line
    },
    name: if title.is_empty() {
      command + index.to_string()
    } else {
      title
    },
    values,
    color,
    connect,
  }
}

///|
pub fn parse(lines : Array[String]) -> ChartDiagram raise @tokenizer.ParseError {
  let diagram : ChartDiagram = {
    title: "",
    category_title: "",
    value_title: "",
    categories: [],
    range: None,
    category_grid: false,
    value_grid: false,
    legend: None,
    series: [],
  }
  for index, raw in lines {
    let line = index + 1
    let source = @tokenizer.strip_line_comment(raw)
    if source.is_empty() {
      continue
    }
    let cursor = @tokenizer.Cursor::new(source)
    let command = cursor
      .take_while(c => !c.is_whitespace() && c != ':')
      .to_lower()
    cursor.skip_inline_spaces()
    match command {
      "h-axis" | "x-axis" => {
        diagram.category_title = read_title(cursor, line)
        if cursor.peek() == Some('[') {
          diagram.categories = read_list(cursor, line)
        }
        diagram.category_grid = read_grid(cursor, line)
      }
      "v-axis" | "y-axis" => {
        diagram.value_title = read_title(cursor, line)
        if cursor.peek() is Some(c) &&
          (c.is_ascii_digit() || c == '-' || c == '.') {
          let low = read_axis_number(cursor, line)
          cursor.skip_inline_spaces()
          guard cursor.consume_literal("-->") || cursor.consume_literal("->") else {
            raise @tokenizer.SyntaxError(
              line, "expected an arrow between chart bounds",
            )
          }
          cursor.skip_inline_spaces()
          let high = read_axis_number(cursor, line)
          guard low < high && !(high - low).is_inf() else {
            raise @tokenizer.SyntaxError(
              line, "chart bounds must define a finite increasing range",
            )
          }
          diagram.range = Some({ low, high, })
        }
        diagram.value_grid = read_grid(cursor, line)
      }
      "bar" | "line" =>
        diagram.series.push(
          read_series(cursor, command, line, diagram.series.length()),
        )
      "title" => {
        ignore(cursor.consume(':'))
        cursor.skip_inline_spaces()
        diagram.title = if cursor.peek() == Some('"') {
          read_title(cursor, line)
        } else {
          cursor.take_rest_trimmed()
        }
        guard cursor.is_eof() else {
          raise @tokenizer.SyntaxError(
            line, "unexpected text after chart title",
          )
        }
      }
      "legend" =>
        diagram.legend = Some(
          match cursor.take_rest_trimmed().to_lower() {
            "left" => Left
            "right" => Right
            "top" => Top
            "bottom" => Bottom
            _ =>
              raise @tokenizer.SyntaxError(
                line, "unsupported chart legend position",
              )
          },
        )
      "stackmode" if cursor
        .take_rest_trimmed()
        .equal_ignore_ascii_case("grouped") => ()
      _ =>
        raise @tokenizer.SyntaxError(
          line,
          "unsupported chart command: \{command}",
        )
    }
  }
  diagram
}
