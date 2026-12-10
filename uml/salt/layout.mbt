///|
const CELL_INSET : Double = 1.0

///|
const BUTTON_STROKE : Double = 2.5

///|
const CONTROL_PAD : Double = 2.0

///|
const FIELD_PAD : Double = 3.0

///|
const SLOT_CHAR_WIDTH : Double = 8.0

///|
const CHOICE_SIZE : Double = 10.0

///|
const CHOICE_LABEL_OFFSET : Double = 20.0

///|
const DROPLIST_ARROW_WIDTH : Double = 12.0

///|
priv struct SaltFonts {
  body : @metrics.FontMetrics
  title : @metrics.FontMetrics
}

///|
priv struct Size {
  width : Double
  height : Double
}

///|
priv struct ElementLayout {
  size : Size
  drawing : Drawing
}

///|
priv enum Drawing {
  Leaf(Widget)
  Group(GridLayout)
  TreeGroup(TreeLayout)
  MenuBar(Array[MenuItemLayout])
  TabBar(Array[NavigationLabel], Bool)
}

///|
const MENU_GAP : Double = 10.0

///|
const MENU_RULE_HEIGHT : Double = 5.0

///|
const TAB_INSET : Double = 2.0

///|
const TAB_TAIL : Double = 3.0

///|
const TAB_GAP : Double = 10.0

///|
const TREE_STEP : Double = 10.0

///|
const TREE_GUIDE_OFFSET : Double = 7.0

///|
const TREE_COLUMN_GAP : Double = 10.0

///|
priv struct TreeRowLayout {
  label : String
  inset : Double
  parent : Int32?
  top : Double
  height : Double
  cells : Array[ElementLayout]
}

///|
priv struct TreeLayout {
  frame : Frame
  size : Size
  cols : Array[Double]
  rows : Array[TreeRowLayout]
}

///|
fn navigation_label(label : String) -> (String, Bool) {
  if label.has_prefix("<b>") {
    let end = if label.has_suffix("</b>") {
      label.length() - 4
    } else {
      label.length()
    }
    (label[3:end].trim().to_owned(), true)
  } else if label.length() >= 4 &&
    label.has_prefix("**") &&
    label.has_suffix("**") {
    (label[2:label.length() - 2].trim().to_owned(), true)
  } else {
    (label, false)
  }
}

///|
priv struct NavigationLabel {
  text : String
  bold : Bool
  size : Size
  separator : Bool
}

///|
priv struct MenuItemLayout {
  label : NavigationLabel
  entries : Array[NavigationLabel]
}

///|
fn measure_navigation(
  label : String,
  font : @metrics.FontMetrics,
  menu~ : Bool = false,
) -> NavigationLabel {
  let (text, bold) = navigation_label(label)
  let separator = menu && label == "-"
  let size = if separator {
    { width: MENU_GAP, height: MENU_RULE_HEIGHT, }
  } else {
    text_size(text, if bold { font.with_face(700, Normal) } else { font })
  }
  { text, bold, size, separator, }
}

///|
fn measure_tree(tree : Tree, fonts : SaltFonts) -> TreeLayout {
  let gutter = if tree.rows.iter().any(row => row.depth > 0) {
    TREE_GUIDE_OFFSET
  } else {
    0.0
  }
  let count = tree.rows.fold(init=0, (max_cells, row) => {
    max_cells.max(row.cells.length())
  })
  let widths = Array::make(count, 0.0)
  let rows : Array[TreeRowLayout] = []
  let ancestors : Array[Int32] = []
  let mut label_width = 0.0
  let mut top = 0.0
  for index, row in tree.rows {
    let label = text_size(row.label, fonts.body)
    let inset = gutter + row.depth.to_double() * TREE_STEP
    label_width = label_width.max(inset + label.width)
    let cells = row.cells.map(widget => measure_widget(widget, fonts))
    let mut height = label.height
    for i, cell in cells {
      widths[i] = widths[i].max(cell.size.width)
      height = height.max(cell.size.height)
    }
    while ancestors.last() is Some(prior) && tree.rows[prior].depth >= row.depth {
      ignore(ancestors.pop())
    }
    rows.push({
      label: row.label,
      inset,
      parent: ancestors.last(),
      top,
      height,
      cells,
    })
    ancestors.push(index)
    top += height
  }
  let cols = [0.0, label_width + TREE_COLUMN_GAP / 2.0]
  for width in widths {
    cols.push(cols.last().unwrap() + width + TREE_COLUMN_GAP)
  }
  {
    frame: tree.frame,
    size: { width: cols.last().unwrap(), height: top, },
    cols,
    rows,
  }
}

///|
priv struct GridCell {
  element : ElementLayout
  row : Int32
  column : Int32
  span : Int32
}

///|
priv struct GridLayout {
  size : Size
  frame : Frame
  title : String
  cells : Array[GridCell]
  cols : Array[Double]
  rows : Array[Double]
  title_height : Double
}

///|
fn text_size(text : String, font : @metrics.FontMetrics) -> Size {
  let mut width = 0.0
  let mut height = 0.0
  for line in @tokenizer.display_lines_with_first_escaped_newline(text) {
    width = width.max(font.measure(line).width.to_double())
    height += font.line_height.to_double()
  }
  { width, height, }
}

///|
fn padded_text(text : String, font : @metrics.FontMetrics) -> Size {
  let size = text_size(text.trim().to_owned(), font)
  {
    ..size,
    width: size.width.max(text.char_length().to_double() * SLOT_CHAR_WIDTH),
  }
}

///|
fn measure_widget(widget : Widget, fonts : SaltFonts) -> ElementLayout {
  if widget is Nested(grid) {
    let layout = measure_grid(grid, fonts)
    return { size: layout.size, drawing: Group(layout), }
  }
  if widget is Tree(tree) {
    let layout = measure_tree(tree, fonts)
    return { size: layout.size, drawing: TreeGroup(layout), }
  }
  let font = fonts.body
  if widget is Menu(items) {
    let items : Array[MenuItemLayout] = items.map(item => {
      let label = measure_navigation(item.label, font, menu=true)
      let entries = item.entries.map(entry => {
        measure_navigation(entry, font, menu=true)
      })
      { label, entries, }
    })
    let mut width = 0.0
    let mut height = 0.0
    for item in items {
      width += item.label.size.width + MENU_GAP
      height = height.max(item.label.size.height)
    }
    return { size: { width, height, }, drawing: MenuBar(items), }
  }
  if widget is Tabs(labels, vertical) {
    let labels = labels.map(label => measure_navigation(label, font))
    let mut width = 0.0
    let mut height = 0.0
    for label in labels {
      let size = label.size
      if vertical {
        width = width.max(size.width)
        height += size.height + TAB_INSET + TAB_TAIL + TAB_GAP
      } else {
        width += size.width + TAB_INSET + TAB_TAIL + TAB_GAP
        height = height.max(size.height)
      }
    }
    return { size: { width, height, }, drawing: TabBar(labels, vertical), }
  }
  let size : Size = match widget {
    Label(text) => text_size(text, font)
    Button(text) => {
      let text = padded_text(text, font)
      let padding = 2.0 * (BUTTON_STROKE + CONTROL_PAD)
      { width: text.width + padding, height: text.height + padding, }
    }
    Field(text) => {
      let text = padded_text(text, font)
      {
        width: text.width + 2.0 * FIELD_PAD,
        height: text.height + CONTROL_PAD,
      }
    }
    Checkbox(text, _) | Radio(text, _) => {
      let text = text_size(text, font)
      {
        width: text.width + CHOICE_LABEL_OFFSET,
        height: text.height.max(CHOICE_SIZE),
      }
    }
    DropList(text, _) => {
      let text = padded_text(text, font)
      {
        width: text.width + 2.0 * CONTROL_PAD + DROPLIST_ARROW_WIDTH,
        height: text.height + 2.0 * CONTROL_PAD,
      }
    }
    Separator(_) => { width: 10.0, height: 6.0, }
    Spacer => text_size(".", font)
    Nested(_) | Tree(_) | Menu(_) | Tabs(_, _) =>
      abort("Salt layout was not measured")
  }
  { size, drawing: Leaf(widget), }
}

///|
fn measure_grid(grid : Grid, fonts : SaltFonts) -> GridLayout {
  let cells = []
  let row_count = grid.rows.length().max(1)
  let heights = Array::make(row_count, 0.0)
  let mut column_count = 1
  for row_index, row in grid.rows {
    let mut column = 0
    for cell in row {
      let element = measure_widget(cell.widget, fonts)
      heights[row_index] = heights[row_index].max(
        element.size.height + 2.0 * CELL_INSET,
      )
      cells.push({ element, row: row_index, column, span: cell.span, })
      column += cell.span
    }
    column_count = column_count.max(column)
  }
  let width_cells = cells.copy()
  width_cells.sort_by((a, b) => {
    if a.span == b.span {
      a.column.compare(b.column)
    } else {
      a.span.compare(b.span)
    }
  })
  let cols = Array::make(column_count + 1, 0.0)
  for cell in width_cells {
    let end = cell.column + cell.span
    let deficit = cell.element.size.width +
      2.0 * CELL_INSET -
      (cols[end] - cols[cell.column])
    if deficit > 0.0 {
      for index in end..<cols.length() {
        cols[index] += deficit
      }
    }
  }
  let title = if grid.title.is_empty() {
    { width: 0.0, height: 0.0, }
  } else {
    text_size(grid.title, fonts.title)
  }
  let half_title = title.height / 2.0
  let rows = [half_title]
  for index, height in heights {
    let extra = if index == 0 { half_title } else { 0.0 }
    rows.push(rows.last().unwrap() + height + extra)
  }
  let size : Size = {
    width: cols
    .last()
    .unwrap()
    .max(if title.width > 0.0 { title.width + 6.0 } else { 0.0 }),
    height: rows.last().unwrap() + title.height,
  }
  {
    size,
    frame: grid.frame,
    title: grid.title,
    cells,
    cols,
    rows,
    title_height: title.height,
  }
}
