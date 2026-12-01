///|
const PAGE_MARGIN : Double = 5.0

///|
const TITLE_OFFSET : Double = 6.0

///|
priv struct Popup {
  x : Double
  y : Double
  size : Size
  labels : Array[String]
}

///|
priv struct Paint {
  writer : @svg.XmlWriter
  fonts : SaltFonts
  ink : String
  text : String
  control : String
  paper : String
  separator : String
  popups : Array[Popup]
}

///|
fn rectangle(
  writer : @svg.XmlWriter,
  class_name : String,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  fill : String,
  stroke : String,
  stroke_width~ : Double = 1.0,
  radius~ : Double = 0.0,
) -> Unit {
  writer.empty("rect", attributes=[
    ("class", class_name),
    ("x", x.to_string()),
    ("y", y.to_string()),
    ("width", width.max(0.0).to_string()),
    ("height", height.max(0.0).to_string()),
    ("fill", fill),
    ("stroke", stroke),
    ("stroke-width", stroke_width.to_string()),
    ("rx", radius.to_string()),
  ])
}

///|
fn line(
  writer : @svg.XmlWriter,
  class_name : String,
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  stroke : String,
  width~ : Double = 1.0,
  dash~ : String = "none",
) -> Unit {
  writer.empty("line", attributes=[
    ("class", class_name),
    ("x1", x1.to_string()),
    ("y1", y1.to_string()),
    ("x2", x2.to_string()),
    ("y2", y2.to_string()),
    ("stroke", stroke),
    ("stroke-width", width.to_string()),
    ("stroke-dasharray", dash),
  ])
}

///|
fn Paint::label(
  self : Paint,
  value : String,
  x : Double,
  y : Double,
  title~ : Bool = false,
) -> Unit {
  let font = if title { self.fonts.title } else { self.fonts.body }
  let mut baseline = y + (font.line_height - font.descent).to_double()
  for text in value.replace(old="\\n", new="\n").split("\n") {
    self.writer.text("text", text.to_owned(), attributes=[
      ("class", "salt-label"),
      ("x", x.to_string()),
      ("y", baseline.to_string()),
      ("fill", self.text),
      ("font-size", font.font_size.to_string()),
      ("xml:space", "preserve"),
    ])
    baseline += font.line_height.to_double()
  }
}

///|
fn Paint::circle(
  self : Paint,
  class_name : String,
  x : Double,
  y : Double,
  radius : Double,
  fill : String,
) -> Unit {
  self.writer.empty("circle", attributes=[
    ("class", class_name),
    ("cx", x.to_string()),
    ("cy", y.to_string()),
    ("r", radius.to_string()),
    ("fill", fill),
    ("stroke", self.ink),
    ("stroke-width", "1.5"),
  ])
}

///|
fn Paint::choice(
  self : Paint,
  label : String,
  checked : Bool,
  radio : Bool,
  x : Double,
  y : Double,
  size : Size,
) -> Unit {
  let left = x + CONTROL_PAD
  let top = y + (size.height - CHOICE_SIZE) / 2.0
  if radio {
    let radius = CHOICE_SIZE / 2.0
    self.circle("salt-radio", left + radius, top + radius, radius, "none")
    if checked {
      self.circle("salt-selection", left + radius, top + radius, 2.0, self.ink)
    }
  } else {
    rectangle(
      self.writer,
      "salt-checkbox",
      left,
      top,
      CHOICE_SIZE,
      CHOICE_SIZE,
      "none",
      self.ink,
      stroke_width=1.5,
    )
    if checked {
      let x = left + CELL_INSET
      let y = y + 6.0
      self.writer.empty("polygon", attributes=[
        ("class", "salt-selection"),
        ("fill", self.ink),
        ("stroke", self.ink),
        (
          "points",
          "\{x},\{y} \{x + 3.0},\{y + 3.0} \{x + 10.0},\{y - 6.0} \{x + 3.0},\{y + 1.0}",
        ),
      ])
    }
  }
  self.label(label, x + CHOICE_LABEL_OFFSET, y)
}

///|
fn Paint::leaf(
  self : Paint,
  widget : Widget,
  size : Size,
  available : Size,
  x : Double,
  y : Double,
) -> Unit {
  let writer = self.writer
  match widget {
    Label(text) => self.label(text, x, y)
    Button(text) => {
      let offset = 2.0 * BUTTON_STROKE
      rectangle(
        writer,
        "salt-button",
        x + BUTTON_STROKE,
        y + BUTTON_STROKE,
        size.width - offset,
        size.height - offset,
        self.control,
        self.ink,
        stroke_width=BUTTON_STROKE,
        radius=5.0,
      )
      let text = text.trim().to_owned()
      let width = text_size(text, self.fonts.body).width
      self.label(
        text,
        x + (size.width - width) / 2.0,
        y + BUTTON_STROKE + CONTROL_PAD,
      )
    }
    Field(text) => {
      let left = x + CELL_INSET
      let right = x + size.width - CONTROL_PAD
      let bottom = y + size.height - CONTROL_PAD
      self.label(text.trim().to_owned(), x + FIELD_PAD, y)
      line(writer, "salt-field", left, bottom, right, bottom, self.ink)
      for end in [left, right] {
        line(
          writer,
          "salt-field-tick",
          end,
          bottom - CONTROL_PAD - CELL_INSET,
          end,
          bottom - CELL_INSET,
          self.ink,
        )
      }
    }
    Checkbox(label, checked) => self.choice(label, checked, false, x, y, size)
    Radio(label, checked) => self.choice(label, checked, true, x, y, size)
    DropList(label, options) => {
      let width = size.width - CELL_INSET
      let height = size.height - CELL_INSET
      rectangle(
        writer,
        "salt-droplist",
        x,
        y,
        width,
        height,
        self.control,
        self.ink,
      )
      self.label(label.trim().to_owned(), x + CONTROL_PAD, y + CONTROL_PAD)
      let divider = x + size.width - DROPLIST_ARROW_WIDTH
      line(
        writer,
        "salt-droplist-divider",
        divider,
        y,
        divider,
        y + height,
        self.ink,
      )
      let point = divider + DROPLIST_ARROW_WIDTH / 2.0
      let center = y + height / 2.0
      writer.empty("polygon", attributes=[
        ("class", "salt-droplist-arrow"),
        ("fill", self.ink),
        (
          "points",
          "\{point - 3.0},\{center - 2.0} \{point + 3.0},\{center - 2.0} \{point},\{center + 2.0}",
        ),
      ])
      if !options.is_empty() {
        let mut popup_width = width
        let mut popup_height = 0.0
        for item in options {
          let measured = text_size(item, self.fonts.body)
          popup_width = popup_width.max(measured.width)
          popup_height += measured.height
        }
        self.popups.push({
          x,
          y: y + height,
          size: { width: popup_width, height: popup_height, },
          labels: options,
        })
      }
    }
    Separator(style) => {
      let center = y + available.height / 2.0
      let right = x + available.width
      if style == '=' {
        for yy in [center - CELL_INSET, center + CELL_INSET] {
          line(writer, "salt-separator", x, yy, right, yy, self.separator)
        }
      } else {
        line(
          writer,
          "salt-separator",
          x,
          center,
          right,
          center,
          self.separator,
          width=if style == '~' { 1.5 } else { 1.0 },
          dash=if style == '.' { "1 2" } else { "none" },
        )
      }
    }
    Spacer => ()
    Nested(_) => abort("nested Salt grid was not laid out")
  }
}

///|
fn Paint::grid(self : Paint, grid : GridLayout, x : Double, y : Double) -> Unit {
  for cell in grid.cells {
    let xx = grid.cols[cell.column]
    let yy = grid.rows[cell.row]
    let extra = if cell.row == 0 { grid.title_height / 2.0 } else { 0.0 }
    let cell_x = x + xx + CELL_INSET
    let cell_y = y + yy + CELL_INSET + extra
    match cell.element.drawing {
      Group(child) => self.grid(child, cell_x, cell_y)
      Leaf(widget) => {
        let available : Size = {
          width: grid.cols[cell.column + cell.span] - xx - CELL_INSET,
          height: grid.rows[cell.row + 1] - yy - CELL_INSET,
        }
        self.leaf(widget, cell.element.size, available, cell_x, cell_y)
      }
    }
  }
  let writer = self.writer
  let outer = grid.frame is (Outline | Titled | Full)
  let first_row = grid.rows[0]
  let last_row = grid.rows.last().unwrap()
  if outer {
    rectangle(
      writer,
      "salt-frame",
      x,
      y + first_row,
      grid.size.width,
      last_row - first_row,
      "none",
      self.ink,
    )
  }
  let horizontal = grid.frame is (Horizontal | Full)
  let vertical = grid.frame is (Vertical | Full)
  let seen_h : Set[(Int32, Int32)] = Set([])
  let seen_v : Set[(Int32, Int32)] = Set([])
  for cell in grid.cells {
    if horizontal {
      for boundary in [cell.row, cell.row + 1] {
        if outer && (boundary == 0 || boundary + 1 == grid.rows.length()) {
          continue
        }
        for column in cell.column..<(cell.column + cell.span) {
          let key = (boundary, column)
          if seen_h.contains(key) {
            continue
          }
          seen_h.insert(key)
          let yy = y + grid.rows[boundary]
          line(
            writer,
            "salt-grid-row",
            x + grid.cols[column],
            yy,
            x + grid.cols[column + 1],
            yy,
            self.ink,
          )
        }
      }
    }
    if vertical {
      for boundary in [cell.column, cell.column + cell.span] {
        if outer && (boundary == 0 || boundary + 1 == grid.cols.length()) {
          continue
        }
        let key = (cell.row, boundary)
        if seen_v.contains(key) {
          continue
        }
        seen_v.insert(key)
        let xx = x + grid.cols[boundary]
        line(
          writer,
          "salt-grid-column",
          xx,
          y + grid.rows[cell.row],
          xx,
          y + grid.rows[cell.row + 1],
          self.ink,
        )
      }
    }
  }
  if !grid.title.is_empty() {
    let dimensions = text_size(grid.title, self.fonts.title)
    rectangle(
      writer,
      "salt-title-background",
      x + TITLE_OFFSET,
      y,
      dimensions.width,
      dimensions.height,
      self.paper,
      self.paper,
    )
    self.label(grid.title, x + TITLE_OFFSET, y, title=true)
  }
}

///|
pub fn SaltDiagram::render_svg(
  self : SaltDiagram,
  context : @style.RenderContext,
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
) -> String {
  let body = @metrics.FontMetrics::from_defaults(
    context.measurer,
    font_family="sans-serif",
    font_size=12,
    line_height=12,
  )
  let fonts : SaltFonts = { body, title: body.with_size(10), }
  let colors = @style.ColorScheme::default()
  let paint : Paint = {
    writer: @svg.XmlWriter::new(),
    fonts,
    ink: if color_scheme.line == colors.line {
      colors.text
    } else {
      color_scheme.line
    },
    text: color_scheme.text,
    control: if color_scheme.node == colors.node {
      "#EEEEEE"
    } else {
      color_scheme.node
    },
    paper: if color_scheme.canvas != "transparent" {
      color_scheme.canvas
    } else if color_scheme.node == colors.node {
      "white"
    } else {
      color_scheme.node
    },
    separator: if color_scheme.line == colors.line {
      "#AAAAAA"
    } else {
      color_scheme.line
    },
    popups: [],
  }
  let grid = measure_grid(self.root, fonts)
  paint.grid(grid, PAGE_MARGIN, PAGE_MARGIN)
  let mut width = grid.size.width + PAGE_MARGIN
  let mut height = grid.size.height + PAGE_MARGIN
  for popup in paint.popups {
    rectangle(
      paint.writer,
      "salt-droplist-popup",
      popup.x,
      popup.y,
      popup.size.width,
      popup.size.height,
      paint.control,
      paint.ink,
    )
    let mut y = popup.y
    for label in popup.labels {
      paint.label(label, popup.x, y)
      y += text_size(label, fonts.body).height
    }
    width = width.max(popup.x + popup.size.width)
    height = height.max(popup.y + popup.size.height)
  }
  let doc = @svg.SvgDocument::new(
    (width + PAGE_MARGIN).ceil().to_int() + 1,
    (height + PAGE_MARGIN).ceil().to_int() + 1,
    "Salt diagram",
    color_scheme.canvas,
    body.font_family,
    "\{body.font_size}px",
  )
  doc.writer().raw(paint.writer.to_string())
  doc.to_string()
}
