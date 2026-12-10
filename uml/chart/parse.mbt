///|
priv enum SeriesKind {
  Bar
  Line
  Area
  Scatter
}

///|
priv enum Marker {
  Circle
  Square
  Triangle
}

///|
priv struct Series {
  kind : SeriesKind
  name : String
  values : Array[Double?]
  x_values : Array[Double]?
  color : String?
  secondary : Bool
  connect : Bool
  labels : Bool
  marker : Marker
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
priv struct ValueAxis {
  title : String
  range : AxisRange?
  grid : Bool
}

///|
pub struct ChartDiagram {
  priv mut title : String
  priv mut category_title : String
  priv mut categories : Array[String]
  priv mut x_range : AxisRange?
  priv mut category_grid : Bool
  priv mut primary : ValueAxis
  priv mut secondary : ValueAxis?
  priv mut stacked : Bool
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
fn read_pairs(
  cursor : @tokenizer.Cursor,
  line : Int32,
) -> (Array[Double], Array[Double?]) raise @tokenizer.ParseError {
  let xs = []
  let ys = []
  while true {
    cursor.skip_inline_spaces()
    guard cursor.consume('(') else {
      raise @tokenizer.SyntaxError(line, "expected an (x,y) coordinate pair")
    }
    let x = cursor.take_while(c => c != ',' && c != ')' && c != ']')
    guard cursor.consume(',') else {
      raise @tokenizer.SyntaxError(
        line, "expected ',' in chart coordinate pair",
      )
    }
    let y = cursor.take_while(c => c != ')' && c != ']')
    guard cursor.consume(')') else {
      raise @tokenizer.SyntaxError(
        line, "expected ')' in chart coordinate pair",
      )
    }
    xs.push(number(x.trim().to_owned(), line))
    ys.push(Some(number(y.trim().to_owned(), line)))
    cursor.skip_inline_spaces()
    if cursor.consume(']') {
      return (xs, ys)
    }
    guard cursor.consume(',') else {
      raise @tokenizer.SyntaxError(
        line, "expected ',' or ']' after chart coordinate pair",
      )
    }
  }
  (xs, ys)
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
fn read_range(
  cursor : @tokenizer.Cursor,
  line : Int32,
) -> AxisRange? raise @tokenizer.ParseError {
  guard cursor.peek() is Some(c) && (c.is_ascii_digit() || c == '-' || c == '.') else {
    return None
  }
  let low = read_axis_number(cursor, line)
  cursor.skip_inline_spaces()
  guard cursor.consume_literal("-->") || cursor.consume_literal("->") else {
    raise @tokenizer.SyntaxError(line, "expected an arrow between chart bounds")
  }
  cursor.skip_inline_spaces()
  let high = read_axis_number(cursor, line)
  guard low < high && !(high - low).is_inf() else {
    raise @tokenizer.SyntaxError(
      line, "chart bounds must define a finite increasing range",
    )
  }
  cursor.skip_inline_spaces()
  Some({ low, high, })
}

///|
fn read_marker(
  name : String,
  line : Int32,
) -> Marker raise @tokenizer.ParseError {
  match name.to_lower() {
    "circle" => Circle
    "square" => Square
    "triangle" => Triangle
    _ => raise @tokenizer.SyntaxError(line, "unsupported chart scatter marker")
  }
}

///|
fn read_series(
  cursor : @tokenizer.Cursor,
  command : String,
  line : Int32,
  index : Int32,
) -> Series raise @tokenizer.ParseError {
  let kind : SeriesKind = match command {
    "bar" => Bar
    "line" => Line
    "area" => Area
    _ => Scatter
  }
  let mut marker = Circle
  if kind is Scatter && cursor.consume_literal("<<") {
    let name = cursor.take_while(c => c != '>')
    guard cursor.consume_literal(">>") else {
      raise @tokenizer.SyntaxError(line, "unclosed chart scatter marker")
    }
    marker = read_marker(name, line)
    cursor.skip_inline_spaces()
  }
  let title = read_title(cursor, line)
  let start = cursor.offset()
  guard cursor.consume('[') else {
    raise @tokenizer.SyntaxError(line, "expected a chart list")
  }
  cursor.skip_inline_spaces()
  let (values, x_values) = if cursor.peek() == Some('(') {
    guard kind is (Line | Scatter) else {
      raise @tokenizer.SyntaxError(
        line, "chart coordinate pairs require line or scatter",
      )
    }
    let (xs, ys) = read_pairs(cursor, line)
    (ys, Some(xs))
  } else {
    ignore(cursor.restore(start))
    let ys = []
    for token in read_list(cursor, line) {
      ys.push(if token.is_empty() { None } else { Some(number(token, line)) })
    }
    (ys, None)
  }
  let mut color = None
  let mut connect = false
  let mut secondary = false
  let mut labels = false
  for flag in @tokenizer.syntax_words(cursor.take_rest_trimmed()) {
    let lower = flag.to_lower()
    if flag.has_prefix("#") &&
      flag.length() > 1 &&
      color is None &&
      flag[1:]
      .to_owned()
      .iter()
      .all(c => c.is_ascii_digit() || c.is_ascii_alphabetic()) {
      color = Some(flag)
    } else if kind is Line && lower == "connect" {
      connect = true
    } else if !(kind is Bar) && (lower == "v2" || lower == "y2") {
      secondary = true
    } else if !(kind is Line) && lower == "labels" {
      labels = true
    } else if kind is Scatter &&
      flag.has_prefix("<<") &&
      flag.has_suffix(">>") &&
      flag.length() > 4 {
      marker = read_marker(flag[2:flag.length() - 2].to_owned(), line)
    } else {
      raise @tokenizer.SyntaxError(line, "unsupported chart series option")
    }
  }
  {
    kind,
    name: if title.is_empty() {
      command + index.to_string()
    } else {
      title
    },
    values,
    x_values,
    color,
    secondary,
    connect,
    labels,
    marker,
  }
}

///|
fn ChartDiagram::add_series(
  self : ChartDiagram,
  series : Series,
  line : Int32,
) -> Unit raise @tokenizer.ParseError {
  if self.series.get(0) is Some(first) &&
    (first.x_values is Some(_)) != (series.x_values is Some(_)) {
    raise @tokenizer.SyntaxError(
      line, "all chart series must use the same coordinate format",
    )
  }
  if series.x_values is Some(xs) {
    guard self.categories.is_empty() else {
      raise @tokenizer.SyntaxError(
        line, "chart coordinate pairs require a numeric horizontal axis",
      )
    }
    if self.x_range is Some(range) &&
      xs.any(x => x < range.low || x > range.high) {
      raise @tokenizer.SyntaxError(
        line, "chart coordinate is outside the horizontal axis range",
      )
    }
  }
  self.series.push(series)
}

///|
pub fn parse(lines : Array[String]) -> ChartDiagram raise @tokenizer.ParseError {
  let diagram : ChartDiagram = {
    title: "",
    category_title: "",
    categories: [],
    x_range: None,
    category_grid: false,
    primary: { title: "", range: None, grid: false, },
    secondary: None,
    stacked: false,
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
          let categories = read_list(cursor, line)
          if !categories.is_empty() && diagram.has_pairs() {
            raise @tokenizer.SyntaxError(
              line, "chart coordinate pairs require a numeric horizontal axis",
            )
          }
          diagram.categories = categories
        } else if read_range(cursor, line) is Some(range) {
          if diagram.has_pairs() && diagram.x_range is None {
            raise @tokenizer.SyntaxError(
              line, "horizontal axis range must precede coordinate pair data",
            )
          }
          if diagram.series.any(s => {
              s.x_values is Some(xs) &&
              xs.any(x => x < range.low || x > range.high)
            }) {
            raise @tokenizer.SyntaxError(
              line, "chart coordinate is outside the horizontal axis range",
            )
          }
          diagram.x_range = Some(range)
        }
        diagram.category_grid = read_grid(cursor, line)
      }
      "v-axis" | "y-axis" | "v2-axis" | "y2-axis" => {
        let title = read_title(cursor, line)
        let range = read_range(cursor, line)
        let grid = read_grid(cursor, line)
        if command == "v2-axis" || command == "y2-axis" {
          let old = diagram.secondary.unwrap_or({
            title: "",
            range: None,
            grid: false,
          })
          diagram.secondary = Some({
            title,
            range: if range is None {
              old.range
            } else {
              range
            },
            grid,
          })
        } else {
          diagram.primary = {
            title,
            range: if range is None {
              diagram.primary.range
            } else {
              range
            },
            grid,
          }
        }
      }
      "bar" | "line" | "area" | "scatter" =>
        diagram.add_series(
          read_series(cursor, command, line, diagram.series.length()),
          line,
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
      "stackmode" =>
        diagram.stacked = match cursor.take_rest_trimmed().to_lower() {
          "grouped" => false
          "stacked" => true
          _ =>
            raise @tokenizer.SyntaxError(line, "unsupported chart stack mode")
        }
      _ =>
        raise @tokenizer.SyntaxError(
          line,
          "unsupported chart command: \{command}",
        )
    }
  }
  diagram
}
