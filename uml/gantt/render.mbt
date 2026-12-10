///|
const DAY_WIDTH : Double = 16.0

///|
const TASK_INSET : Double = 2.0

///|
const EXTRA_WIDTH : Double = 20.0

///|
const LABEL_GAP : Double = 6.0

///|
const MILESTONE_RADIUS : Double = 5.0

///|
const CONNECTOR_INSET : Double = 8.0

///|
const ARROW_RADIUS : Double = 4.0

///|
const GANTT_FILL : String = "#E2E2F0"

///|
const GRID_COLOR : String = "#C0C0C0"

///|
const CLOSED_BACKGROUND : String = "#F1E5E5"

///|
const CLOSED_INK : String = "#989898"

///|
const PAUSE_INSET : Double = 3.0

///|
const RULER_FONT_SIZE : Int32 = 10

///|
const MONTH_FONT_SIZE : Int32 = 12

///|
const TASK_FONT_SIZE : Int32 = 11

///|
let weekdays : FixedArray[String] = ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]

///|
fn GanttDiagram::day_label(self : GanttDiagram, day : Int32) -> String {
  if !self.dated {
    return "Day \{day - self.origin + 1}"
  }
  let date = date_from_ordinal(day)
  "\{date.month_name()[:3]} \{date.day}"
}

///|
fn gantt_text(
  writer : @svg.XmlWriter,
  value : String,
  x : Double,
  top : Double,
  font : @metrics.FontMetrics,
  color : String,
  centered~ : Bool = false,
) -> Unit {
  writer.text("text", value, attributes=[
    ("x", x.to_string()),
    ("y", (top + font.ascent.to_double()).to_string()),
    ("text-anchor", if centered { "middle" } else { "start" }),
    ("fill", color),
    ("font-size", font.font_size.to_string()),
    ("font-weight", font.font_weight.to_string()),
    ("xml:space", "preserve"),
  ])
}

///|
fn rule(
  writer : @svg.XmlWriter,
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  color : String,
) -> Unit {
  writer.empty("line", attributes=[
    ("x1", x1.to_string()),
    ("x2", x2.to_string()),
    ("y1", y1.to_string()),
    ("y2", y2.to_string()),
    ("stroke", color),
  ])
}

///|
fn GanttDiagram::day_x(
  self : GanttDiagram,
  day : Int32,
  timeline_x : Double,
) -> Double {
  timeline_x + (day - self.origin).to_double() * DAY_WIDTH
}

///|
fn GanttDiagram::draw_ruler(
  self : GanttDiagram,
  writer : @svg.XmlWriter,
  timeline_x : Double,
  top : Double,
  small : @metrics.FontMetrics,
  month_font : @metrics.FontMetrics,
  ink : String,
  closed_ink : String,
  footer~ : Bool = false,
) -> Unit {
  let month_height = month_font.line_height.to_double() + 2.0
  let day_height = small.line_height.to_double() + 2.0
  let day_base = top + (if self.dated && !footer { month_height } else { 0.0 })
  writer.open("g", attributes=[
    ("class", if footer { "gantt-footer" } else { "gantt-ruler" }),
  ])
  for day in self.origin..<self.end {
    let x = self.day_x(day, timeline_x) + DAY_WIDTH / 2.0
    let day_ink = if self.calendar.is_open(day) { ink } else { closed_ink }
    if self.dated {
      let date = date_from_ordinal(day)
      gantt_text(
        writer,
        weekdays[day % DAYS_PER_WEEK],
        x,
        day_base,
        small,
        day_ink,
        centered=true,
      )
      gantt_text(
        writer,
        date.day.to_string(),
        x,
        day_base + day_height,
        small,
        day_ink,
        centered=true,
      )
    } else {
      gantt_text(
        writer,
        (day - self.origin + 1).to_string(),
        x,
        day_base,
        small,
        day_ink,
        centered=true,
      )
    }
  }
  if self.dated {
    let month_y = top + (if footer { 2.0 * day_height + 3.0 } else { 0.0 })
    let mut start = self.origin
    while start < self.end {
      let date = date_from_ordinal(start)
      let end = self.end.min(
        start + month_length(date.year, date.month) - date.day + 1,
      )
      let width = (end - start).to_double() * DAY_WIDTH
      let name = date.month_name()
      let full = "\{name} \{date.year}"
      let label = if month_font.measure(full).width.to_double() <= width {
        full
      } else if month_font.measure(name).width.to_double() <= width {
        name
      } else {
        name[:3].to_owned()
      }
      gantt_text(
        writer,
        label,
        self.day_x(start, timeline_x) + width / 2.0,
        month_y,
        month_font,
        ink,
        centered=true,
      )
      start = end
    }
  }
  writer.close()
}

///|
priv struct Row {
  left : Double
  right : Double
  top : Double
  label_x : Double
}

///|
fn GanttDiagram::draw_links(
  self : GanttDiagram,
  writer : @svg.XmlWriter,
  geometry : Array[Row],
  shape_height : Double,
  ink : String,
) -> Unit {
  for index, task in self.tasks {
    guard task.dependency is Some((source, at_end)) else { continue }
    let from = geometry[source]
    let to = geometry[index]
    let x = if at_end {
      from.right - CONNECTOR_INSET
    } else {
      from.left - CONNECTOR_INSET
    }
    let y = if from.top <= to.top { from.top + shape_height } else { from.top }
    let tip = to.left - TASK_INSET
    let center = to.top + shape_height / 2.0
    let back = tip - ARROW_RADIUS
    writer.open("g", attributes=[
      ("class", "gantt-dependency"),
      ("data-from", self.tasks[source].label),
      ("data-to", task.label),
    ])
    writer.empty("path", attributes=[
      ("d", "M\{x},\{y} V\{center} H\{tip}"),
      ("stroke", ink),
      ("stroke-width", "1.5"),
      ("fill", "none"),
    ])
    writer.empty("polygon", attributes=[
      (
        "points",
        "\{back},\{center - ARROW_RADIUS} \{tip},\{center} \{back},\{center + ARROW_RADIUS}",
      ),
      ("stroke", ink),
      ("fill", ink),
    ])
    writer.close()
  }
}

///|
pub fn GanttDiagram::render_svg(
  self : GanttDiagram,
  context : @style.RenderContext,
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
) -> String {
  let small = @metrics.FontMetrics::from_defaults(
    context.measurer,
    font_size=RULER_FONT_SIZE,
    line_height=RULER_FONT_SIZE,
  )
  let month = @metrics.FontMetrics::from_defaults(
    context.measurer,
    font_size=MONTH_FONT_SIZE,
    line_height=MONTH_FONT_SIZE,
    font_weight=700,
  )
  let task_font = @metrics.FontMetrics::from_defaults(
    context.measurer,
    font_size=TASK_FONT_SIZE,
  )
  let body = task_font.line_height.to_double()
  let row_height = body + 2.0 * TASK_INSET
  let header = if self.dated {
    month.line_height.to_double() + 2.0 * small.line_height.to_double() + 7.0
  } else {
    small.line_height.to_double() + 6.0
  }
  let footer = if self.footbox { header + 1.0 } else { 0.0 }
  let last_row = header + self.tasks.length().to_double() * row_height
  let timeline_x = 0.0
  let right = self.day_x(self.end, timeline_x)
  let mut bounds = right
  let geometry : Array[Row] = []
  let outgoing : Set[Int32] = Set([])
  for task in self.tasks {
    if task.dependency is Some((source, _)) {
      outgoing.insert(source)
    }
  }
  for index, task in self.tasks {
    let top = header + index.to_double() * row_height + TASK_INSET
    let left = self.day_x(task.start(), timeline_x) + TASK_INSET
    let right = self.day_x(task.work.last().unwrap().1, timeline_x) - TASK_INSET
    let label_width = task_font.measure(task.label).width.to_double()
    let label_x = if task.milestone {
      self.day_x(task.start(), timeline_x) +
      DAY_WIDTH / 2.0 +
      MILESTONE_RADIUS +
      TASK_INSET
    } else if right - left + 2.0 * TASK_INSET > label_width + 2.0 * LABEL_GAP {
      left + LABEL_GAP - TASK_INSET
    } else {
      right + (if outgoing.contains(index) { 12.0 } else { 4.0 })
    }
    bounds = bounds.max(label_x + label_width)
    geometry.push({ left, right, top, label_x, })
  }
  let doc = @svg.SvgDocument::new(
    (bounds + EXTRA_WIDTH).ceil().to_int() + 1,
    (last_row + footer).ceil().to_int() + 1,
    "Gantt diagram",
    color_scheme.canvas,
    "sans-serif",
    "\{RULER_FONT_SIZE}px",
  )
  let writer = doc.writer()
  let default_paint = color_scheme.line == @style.ColorScheme::default().line
  let grid = if default_paint { GRID_COLOR } else { color_scheme.line }
  let closed_fill = if default_paint {
    CLOSED_BACKGROUND
  } else {
    color_scheme.note
  }
  let closed_ink = if default_paint { CLOSED_INK } else { color_scheme.line }
  for (from, to) in self.calendar.runs(self.origin, self.end, false) {
    writer.empty("rect", attributes=[
      ("class", "gantt-closed-days"),
      ("data-start", self.day_label(from)),
      ("data-end", self.day_label(to - 1)),
      ("x", self.day_x(from, timeline_x).to_string()),
      ("y", header.to_string()),
      (
        "width",
        (self.day_x(to, timeline_x) - self.day_x(from, timeline_x)).to_string(),
      ),
      ("height", (last_row - header).to_string()),
      ("fill", closed_fill),
    ])
  }
  self.draw_ruler(
    writer,
    timeline_x,
    0.0,
    small,
    month,
    color_scheme.text,
    closed_ink,
  )
  for day in self.origin..<=self.end {
    let x = self.day_x(day, timeline_x)
    rule(writer, x, header, x, last_row, grid)
  }
  rule(writer, timeline_x, header, right, header, grid)
  rule(writer, timeline_x, last_row, right, last_row, grid)
  self.draw_links(writer, geometry, body, color_scheme.line)
  for index, task in self.tasks {
    let row = geometry[index]
    if task.milestone {
      let x = self.day_x(task.start(), timeline_x) + DAY_WIDTH / 2.0
      let y = row.top + body / 2.0
      let r = MILESTONE_RADIUS
      writer.empty("polygon", attributes=[
        ("class", "gantt-milestone"),
        ("points", "\{x},\{y - r} \{x + r},\{y} \{x},\{y + r} \{x - r},\{y}"),
        ("fill", color_scheme.text),
      ])
    } else {
      let fill = if color_scheme.node == @style.ColorScheme::default().node {
        GANTT_FILL
      } else {
        color_scheme.node
      }
      let mut previous = None
      for segment, (from, to) in task.work {
        let left = self.day_x(from, timeline_x) +
          (if segment == 0 { TASK_INSET } else { 0.0 })
        let right = self.day_x(to, timeline_x) -
          (if segment + 1 == task.work.length() { TASK_INSET } else { 0.0 })
        if previous is Some(previous) && previous + 2.0 * PAUSE_INSET < left {
          for y in [row.top, row.top + body] {
            writer.empty("line", attributes=[
              ("class", "gantt-task-pause"),
              ("x1", (previous + PAUSE_INSET).to_string()),
              ("x2", (left - PAUSE_INSET).to_string()),
              ("y1", y.to_string()),
              ("y2", y.to_string()),
              ("stroke", color_scheme.line),
              ("stroke-dasharray", "2 3"),
            ])
          }
        }
        writer.empty("rect", attributes=[
          ("class", "gantt-task"),
          ("data-start", self.day_label(from)),
          ("data-end", self.day_label(to - 1)),
          ("x", left.to_string()),
          ("y", row.top.to_string()),
          ("width", (right - left).to_string()),
          ("height", body.to_string()),
          ("fill", fill),
          ("stroke", color_scheme.line),
        ])
        previous = Some(right)
      }
    }
    gantt_text(
      writer,
      task.label,
      row.label_x,
      row.top,
      task_font,
      color_scheme.text,
    )
  }
  if self.footbox {
    self.draw_ruler(
      writer,
      timeline_x,
      last_row,
      small,
      month,
      color_scheme.text,
      closed_ink,
      footer=true,
    )
  }
  doc.to_string()
}
