///|
const FILE_FONT_SIZE : Int32 = 14

///|
const NOTE_FONT_SIZE : Int32 = 13

///|
// FEntry draws siblings on consecutive rows and indents every directory level.
const ENTRY_INDENT : Double = 21.0

///|
const ENTRY_GAP : Double = 2.0

///|
const DOCUMENT_MARGIN : Double = 10.0

///|
const NOTE_LEFT : Double = 6.0

///|
const NOTE_RIGHT : Double = 15.0

///|
const NOTE_VERTICAL : Double = 5.0

///|
const NOTE_FOLD : Double = 10.0

///|
const NOTE_DEFAULT_BORDER : Double = 0.5

///|
// AtomEmoji maps a 36-unit icon into font-size units using this divisor.
const ICON_FONT_DIVISOR : Double = 24.0

///|
const ICON_UNITS : Double = 36.0

///|
const ICON_DESCENT : Double = 3.0

///|
priv struct FilesPaint {
  file_font : @metrics.FontMetrics
  note_font : @metrics.FontMetrics
  file_color : String
  note_color : String
  note_fill : String
  note_line : String
  note_border : Double
}

///|
fn FilesPaint::new(
  style : @style.DocumentStyle,
  context : @style.RenderContext,
) -> FilesPaint {
  let file_size = style.font_size_value(fallback=FILE_FONT_SIZE)
  let note_size = style.property_font_size(
    "NoteFontSize",
    fallback=NOTE_FONT_SIZE,
  )
  let note_border = match style.property("NoteBorderThickness") {
    Some(value) =>
      @string.parse_double(value) catch {
        _ => NOTE_DEFAULT_BORDER
      }
    None => NOTE_DEFAULT_BORDER
  }
  {
    file_font: style.font_metrics(context, font_size=file_size),
    note_font: style.font_metrics_for(
      context,
      style.property_font_family("NoteFontName"),
      font_size=note_size,
    ),
    file_color: style.diagram_text_color(),
    note_color: style.property_font_color("NoteFontColor"),
    note_fill: style.property_color(
      "NoteBackgroundColor",
      style.defaults().note,
    ),
    note_line: style.property_color(
      "NoteBorderColor",
      style.diagram_line_color(),
    ),
    note_border: note_border.max(0.0),
  }
}

///|
fn files_class(name : String) -> @graphics.Metadata {
  { ..@graphics.Metadata::default(), class_name: Some("files-" + name), }
}

///|
fn files_fill(fill : String) -> @graphics.DrawingStyle {
  { ..@graphics.DrawingStyle::default(), fill: Color(fill), }
}

///|
fn draw_file_icon(
  output : @graphics.Graphic,
  folder : Bool,
  factor : Double,
) -> Unit {
  let p = (x, y) => @graphics.Point::{ x: x * factor, y: y * factor, }
  if folder {
    output
    .with_style(files_fill("#226699"))
    .draw(
      Path([
        MoveTo(p(0.0, 7.0)),
        QuadraticTo(p(0.0, 3.0), p(4.0, 3.0)),
        LineTo(p(11.0, 3.0)),
        QuadraticTo(p(15.0, 3.0), p(17.0, 8.0)),
        LineTo(p(28.0, 8.0)),
        QuadraticTo(p(32.0, 8.0), p(32.0, 12.0)),
        LineTo(p(32.0, 33.0)),
        LineTo(p(4.0, 33.0)),
        QuadraticTo(p(0.0, 33.0), p(0.0, 29.0)),
        Close,
      ]),
    )
    output
    .with_style(files_fill("#55ACEE"))
    .draw(
      Path([
        MoveTo(p(0.0, 29.0)),
        QuadraticTo(p(2.0, 32.0), p(3.0, 27.0)),
        LineTo(p(4.0, 21.0)),
        QuadraticTo(p(5.0, 17.0), p(9.0, 17.0)),
        LineTo(p(17.0, 17.0)),
        QuadraticTo(p(20.0, 17.0), p(22.0, 13.0)),
        QuadraticTo(p(23.0, 12.0), p(26.0, 12.0)),
        LineTo(p(32.0, 12.0)),
        QuadraticTo(p(ICON_UNITS, 12.0), p(ICON_UNITS, 16.0)),
        LineTo(p(34.0, 29.0)),
        QuadraticTo(p(34.0, 33.0), p(30.0, 33.0)),
        LineTo(p(4.0, 33.0)),
        QuadraticTo(p(0.0, 33.0), p(0.0, 29.0)),
        Close,
      ]),
    )
  } else {
    output
    .with_style(files_fill("#CCD6DD"))
    .draw(
      Path([
        MoveTo(p(7.0, 0.0)),
        LineTo(p(22.0, 0.0)),
        LineTo(p(33.0, 11.0)),
        LineTo(p(33.0, 32.0)),
        QuadraticTo(p(33.0, ICON_UNITS), p(29.0, ICON_UNITS)),
        LineTo(p(7.0, ICON_UNITS)),
        QuadraticTo(p(3.0, ICON_UNITS), p(3.0, 32.0)),
        LineTo(p(3.0, 4.0)),
        QuadraticTo(p(3.0, 0.0), p(7.0, 0.0)),
        Close,
      ]),
    )
    output
    .with_style(files_fill("#E1E8ED"))
    .draw(Polygon([p(22.0, 0.0), p(22.0, 11.0), p(33.0, 11.0)]))
    let lines = output.with_style({
      ..@graphics.DrawingStyle::default(),
      stroke: Color("#99AAB5"),
      stroke_width: Some(2.0 * factor),
    })
    for y in [8.0, 12.0, 16.0, 20.0, 24.0, 28.0] {
      lines.draw(Line(p(8.0, y), p(if y < 16.0 { 16.0 } else { 28.0 }, y)))
    }
  }
}

///|
fn files_text_run(
  font : @metrics.FontMetrics,
  text : String,
  position : @graphics.Point,
  measured : @metrics.TextMetrics,
) -> @graphics.TextRun {
  {
    text,
    position,
    advance: if measured.advance_width > 0.0 {
      Some(measured.advance_width)
    } else {
      None
    },
    anchor: Start,
    font_size: font.font_size.to_double(),
    font_family: Some(font.font_family),
    strike: false,
  }
}

///|
fn draw_entry(
  output : @graphics.Graphic,
  name : String,
  folder : Bool,
  paint : FilesPaint,
) -> @graphics.Size {
  let font = paint.file_font
  let measured = font.measure(name)
  let factor = font.font_size.to_double() / ICON_FONT_DIVISOR
  let icon_size = ICON_UNITS * factor
  let icon_baseline = icon_size - ICON_DESCENT * factor
  let baseline = measured.baseline.to_double().max(icon_baseline)
  output.group(files_class(if folder { "folder" } else { "file" }), row => {
    draw_file_icon(
      row.translated(0.0, baseline - icon_baseline),
      folder,
      factor,
    )
    row
    .with_style(files_fill(paint.file_color))
    .draw(
      Text(files_text_run(font, name, { x: icon_size, y: baseline, }, measured)),
    )
  })
  {
    width: icon_size + measured.width.to_double(),
    height: baseline +
    (icon_size - icon_baseline).max(
      (measured.height - measured.baseline).to_double(),
    ),
  }
}

///|
fn draw_files_note(
  output : @graphics.Graphic,
  lines : Array[String],
  paint : FilesPaint,
) -> @graphics.Size {
  let font = paint.note_font
  let mut text_y = NOTE_VERTICAL
  let mut text_width = 0.0
  let runs = []
  for line in lines {
    let measured = font.measure(line)
    text_width = text_width.max(measured.width.to_double())
    runs.push(
      files_text_run(
        font,
        line,
        { x: NOTE_LEFT, y: text_y + measured.baseline.to_double(), },
        measured,
      ),
    )
    text_y += measured.height.to_double()
  }
  let width = text_width + NOTE_LEFT + NOTE_RIGHT
  let height = text_y + NOTE_VERTICAL
  let fold_x = width - NOTE_FOLD
  let border : @graphics.DrawingStyle = {
    ..files_fill(paint.note_fill),
    stroke: Color(paint.note_line),
    stroke_width: Some(paint.note_border),
  }
  output.group(files_class("note"), group => {
    group
    .with_style(border)
    .draw(
      Path([
        MoveTo({ x: 0.0, y: 0.0, }),
        LineTo({ x: 0.0, y: height, }),
        LineTo({ x: width, y: height, }),
        LineTo({ x: width, y: NOTE_FOLD, }),
        LineTo({ x: fold_x, y: 0.0, }),
        Close,
      ]),
    )
    group
    .with_style(border)
    .draw(
      Path([
        MoveTo({ x: fold_x, y: 0.0, }),
        LineTo({ x: fold_x, y: NOTE_FOLD, }),
        LineTo({ x: width, y: NOTE_FOLD, }),
        Close,
      ]),
      metadata=files_class("note-fold"),
    )
    let text_output = group.with_style(files_fill(paint.note_color))
    for run in runs {
      text_output.draw(Text(run))
    }
  })
  { width, height, }
}

///|
fn push_rows(
  stack : Array[(Entry, Double)],
  entries : Array[Entry],
  x : Double,
) -> Unit {
  for index = entries.length() - 1; index >= 0; index = index - 1 {
    stack.push((entries[index], x))
  }
}

///|
pub fn FilesDiagram::render_svg(
  self : FilesDiagram,
  context : @style.RenderContext,
  color_scheme~ : @style.ColorScheme,
) -> String {
  let style = self.style.with_color_scheme(color_scheme)
  let paint = FilesPaint::new(style, context)
  let commands = []
  let output = @graphics.Graphic::new(command => commands.push(command))
  let mut width = DOCUMENT_MARGIN
  let mut y = DOCUMENT_MARGIN
  let stack = []
  push_rows(stack, self.root.entries, DOCUMENT_MARGIN)
  while stack.pop() is Some((entry, x)) {
    let row = output.translated(x, y)
    let size = match entry {
      Folder(name, children) => {
        push_rows(stack, children.entries, x + ENTRY_INDENT)
        draw_entry(row, name, true, paint)
      }
      File(name) => draw_entry(row, name, false, paint)
      Note(lines) => draw_files_note(row, lines, paint)
    }
    width = width.max(x + size.width)
    y += size.height + ENTRY_GAP
  }
  let width = (width + DOCUMENT_MARGIN).ceil().to_int()
  let height = (y + DOCUMENT_MARGIN).ceil().to_int()
  let document = @svg.SvgDocument::empty(width, height, "Files diagram")
  let writer = document.writer()
  writer.empty(
    "rect",
    attributes=@svg.background_rect_attributes(
      width,
      height,
      style.canvas_color(),
    ),
  )
  writer.open("g", attributes=[("xml:space", "preserve")])
  for command in commands {
    writer.draw_command(command)
  }
  writer.close()
  document.to_string()
}
