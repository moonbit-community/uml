///|
const PAGE_MARGIN : Double = 5.0

///|
const TITLE_OFFSET : Double = 6.0

///|
priv struct Popup {
  x : Double
  y : Double
  size : Size
  labels : Array[NavigationLabel]
  menu : Bool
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
  menu_background : String
  menu_active : String
  tree_guides : String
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
  bold~ : Bool = false,
) -> Unit {
  let base = if title { self.fonts.title } else { self.fonts.body }
  let font = if bold { base.with_face(700, Normal) } else { base }
  let mut baseline = y + (font.line_height - font.descent).to_double()
  for text in @tokenizer.display_lines_with_first_escaped_newline(value) {
    self.writer.text("text", text, attributes=[
      ("class", "salt-label"),
      ("x", x.to_string()),
      ("y", baseline.to_string()),
      ("fill", self.text),
      ("font-size", font.font_size.to_string()),
      ("font-weight", font.font_weight.to_string()),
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
fn Paint::add_popup(
  self : Paint,
  x : Double,
  y : Double,
  min_width : Double,
  labels : Array[NavigationLabel],
  menu : Bool,
) -> Unit {
  guard !labels.is_empty() else { return }
  let mut width = min_width
  let mut height = 0.0
  for label in labels {
    width = width.max(label.size.width)
    height += label.size.height
  }
  self.popups.push({ x, y, size: { width, height, }, labels, menu, })
}

///|
fn Paint::menu_bar(
  self : Paint,
  items : Array[MenuItemLayout],
  available : Size,
  x : Double,
  y : Double,
) -> Unit {
  let writer = self.writer
  rectangle(
    writer,
    "salt-menu",
    x,
    y,
    available.width,
    available.height,
    self.menu_background,
    self.ink,
  )
  let mut left = x
  for item in items {
    let is_open = !item.entries.is_empty()
    let { text: label, bold, size, .. } = item.label
    writer.open("g", attributes=[
      ("class", "salt-menu-item"),
      ("data-selected", (is_open || bold).to_string()),
    ])
    if is_open {
      rectangle(
        writer,
        "salt-menu-selection",
        left,
        y,
        size.width,
        size.height,
        self.menu_active,
        self.ink,
      )
    }
    self.label(label, left, y, bold~)
    writer.close()
    self.add_popup(left, y + size.height, 0.0, item.entries, true)
    left += size.width + MENU_GAP
  }
}

///|
fn Paint::tab_bar(
  self : Paint,
  labels : Array[NavigationLabel],
  vertical : Bool,
  size : Size,
  x : Double,
  y : Double,
) -> Unit {
  let writer = self.writer
  writer.open("g", attributes=[
    ("class", "salt-tabs"),
    ("data-orientation", if vertical { "vertical" } else { "horizontal" }),
  ])
  let mut left = x
  let mut top = y
  for { text: label, bold: selected, size: label_size, .. } in labels {
    writer.open("g", attributes=[
      ("class", "salt-tab"),
      ("data-selected", selected.to_string()),
    ])
    if vertical {
      let right = x + size.width
      let bottom = top + label_size.height + TAB_INSET + TAB_TAIL
      self.label(label, x, top + TAB_INSET, bold=selected)
      line(writer, "salt-tab-edge", x, top, right, top, self.ink)
      line(writer, "salt-tab-edge", x, top, x, bottom, self.ink)
      line(writer, "salt-tab-edge", x, bottom, right, bottom, self.ink)
      line(
        writer,
        "salt-tab-gap",
        right,
        bottom,
        right,
        bottom + TAB_GAP,
        self.ink,
      )
      top = bottom + TAB_GAP
    } else {
      let right = left + label_size.width + TAB_INSET + TAB_TAIL
      let bottom = y + label_size.height
      self.label(label, left + TAB_INSET, y, bold=selected)
      line(writer, "salt-tab-edge", left, y, right, y, self.ink)
      line(writer, "salt-tab-edge", left, y, left, bottom, self.ink)
      line(writer, "salt-tab-edge", right, y, right, bottom, self.ink)
      line(
        writer,
        "salt-tab-gap",
        right,
        bottom,
        right + TAB_GAP,
        bottom,
        self.ink,
      )
      left = right + TAB_GAP
    }
    writer.close()
  }
  writer.close()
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
      let labels : Array[NavigationLabel] = options.map(text => {
        text,
        bold: false,
        size: text_size(text, self.fonts.body),
        separator: false,
      })
      self.add_popup(x, y + height, width, labels, false)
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
    Nested(_) | Tree(_) | Menu(_) | Tabs(_, _) =>
      abort("Salt widget was not laid out")
  }
}

///|
fn Paint::element(
  self : Paint,
  element : ElementLayout,
  available : Size,
  x : Double,
  y : Double,
) -> Unit {
  match element.drawing {
    Group(grid) => self.grid(grid, x, y)
    TreeGroup(tree) => self.tree_table(tree, x, y)
    MenuBar(items) => self.menu_bar(items, available, x, y)
    TabBar(labels, vertical) =>
      self.tab_bar(labels, vertical, element.size, x, y)
    Leaf(widget) => self.leaf(widget, element.size, available, x, y)
  }
}

///|
fn Paint::tree_table(
  self : Paint,
  tree : TreeLayout,
  x : Double,
  y : Double,
) -> Unit {
  let writer = self.writer
  writer.open("g", attributes=[("class", "salt-tree-table")])
  for index, row in tree.rows {
    let top = y + row.top
    let point = top + row.height / 2.0
    let marker_x = x + row.inset - TREE_GUIDE_OFFSET
    writer.open("g", attributes=[("class", "salt-tree-row")])
    if row.label != "." {
      self.label(row.label, x + row.inset, top)
    }
    for col, cell in row.cells {
      let left = x + tree.cols[col + 1] + TREE_COLUMN_GAP / 2.0
      let available : Size = {
        width: tree.cols[col + 2] - tree.cols[col + 1] - TREE_COLUMN_GAP,
        height: row.height,
      }
      self.element(cell, available, left, top)
    }
    if tree.rows.get(index + 1) is Some(next) && next.parent == Some(index) {
      rectangle(
        writer,
        "salt-tree-node",
        marker_x,
        point - 1.0,
        2.0,
        2.0,
        "none",
        self.tree_guides,
      )
    }
    if row.parent is Some(parent) {
      let ancestor = tree.rows[parent]
      let xx = x + ancestor.inset - TREE_GUIDE_OFFSET + 1.0
      let yy = y + ancestor.top + ancestor.height / 2.0 + 2.0
      line(writer, "salt-tree-guide", xx, yy, xx, point, self.tree_guides)
      line(
        writer,
        "salt-tree-guide",
        xx,
        point,
        marker_x - 1.0,
        point,
        self.tree_guides,
      )
    }
    writer.close()
  }
  if tree.frame is (Outline | Titled) {
    rectangle(
      writer,
      "salt-tree-frame",
      x,
      y,
      tree.size.width,
      tree.size.height,
      "none",
      self.tree_guides,
    )
  }
  if tree.frame is (Horizontal | Full) {
    line(
      writer,
      "salt-tree-rule",
      x,
      y,
      x + tree.size.width,
      y,
      self.tree_guides,
    )
    for row in tree.rows {
      let yy = y + row.top + row.height
      line(
        writer,
        "salt-tree-rule",
        x,
        yy,
        x + tree.size.width,
        yy,
        self.tree_guides,
      )
    }
  }
  if tree.frame is (Vertical | Full) {
    for col in tree.cols {
      let xx = x + col
      line(
        writer,
        "salt-tree-rule",
        xx,
        y,
        xx,
        y + tree.size.height,
        self.tree_guides,
      )
    }
  }
  writer.close()
}

///|
fn Paint::grid(self : Paint, grid : GridLayout, x : Double, y : Double) -> Unit {
  for cell in grid.cells {
    let xx = grid.cols[cell.column]
    let yy = grid.rows[cell.row]
    let extra = if cell.row == 0 { grid.title_height / 2.0 } else { 0.0 }
    let cell_x = x + xx + CELL_INSET
    let cell_y = y + yy + CELL_INSET + extra
    let available : Size = {
      width: grid.cols[cell.column + cell.span] - xx - CELL_INSET,
      height: grid.rows[cell.row + 1] - yy - CELL_INSET,
    }
    self.element(cell.element, available, cell_x, cell_y)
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
    menu_background: if color_scheme.node == colors.node {
      "#DDDDDD"
    } else {
      color_scheme.node
    },
    menu_active: if color_scheme.node == colors.node {
      "#BBBBBB"
    } else {
      color_scheme.note
    },
    tree_guides: if color_scheme.line == colors.line {
      "#888888"
    } else {
      color_scheme.line
    },
    popups: [],
  }
  let root = measure_widget(self.root, fonts)
  paint.element(root, root.size, PAGE_MARGIN, PAGE_MARGIN)
  let mut width = root.size.width + PAGE_MARGIN
  let mut height = root.size.height + PAGE_MARGIN
  for popup in paint.popups {
    rectangle(
      paint.writer,
      if popup.menu {
        "salt-menu-popup"
      } else {
        "salt-droplist-popup"
      },
      popup.x,
      popup.y,
      popup.size.width,
      popup.size.height,
      if popup.menu {
        paint.menu_background
      } else {
        paint.control
      },
      paint.ink,
    )
    let mut y = popup.y
    for label in popup.labels {
      if label.separator {
        let yy = y + label.size.height / 2.0
        line(
          paint.writer,
          "salt-menu-separator",
          popup.x,
          yy,
          popup.x + popup.size.width,
          yy,
          paint.ink,
        )
      } else {
        paint.label(label.text, popup.x, y, bold=label.bold)
      }
      y += label.size.height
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
