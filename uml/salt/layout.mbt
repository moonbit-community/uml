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
  let widths = text.replace(old="\\n", new="\n").split("\n")
  let mut width = 0.0
  let mut height = 0.0
  for line in widths {
    width = width.max(font.measure(line.to_owned()).width.to_double())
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
  let font = fonts.body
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
    Nested(_) => abort("nested Salt grid was not measured")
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
