///|
/// The bold kind word the mbti family draws next to a node title instead of
/// the class circled letter.
fn mbti_spot_word(kind : @entity.EntityKind) -> String {
  match kind {
    @entity.EntityKind::Struct => "struct"
    @entity.EntityKind::FreeFunctions => "free"
    @entity.EntityKind::Interface => "trait"
    @entity.EntityKind::Enum => "enum"
    @entity.EntityKind::AbstractClass => "abstract"
    @entity.EntityKind::Exception => "suberror"
    _ => "type"
  }
}

///|
fn @entity.Entity::spot(
  self : @entity.Entity,
  family : @entity.EntityFamily,
  defaults : @style.EntityColors,
) -> (String, String) {
  match (family, self.kind) {
    (Mbti, kind) =>
      (
        mbti_spot_word(kind),
        match kind {
          @entity.EntityKind::Interface => defaults.spot_interface
          @entity.EntityKind::Enum => defaults.spot_enum
          @entity.EntityKind::AbstractClass => defaults.spot_abstract
          @entity.EntityKind::Exception => defaults.spot_annotation
          _ => defaults.spot_class
        },
      )
    _ =>
      match self.kind {
        @entity.EntityKind::AbstractClass => ("A", defaults.spot_abstract)
        @entity.EntityKind::Interface => ("I", defaults.spot_interface)
        @entity.EntityKind::Enum => ("E", defaults.spot_enum)
        @entity.EntityKind::Annotation => ("@", defaults.spot_annotation)
        _ => ("C", defaults.spot_class)
      }
  }
}

///|
/// Horizontal offset of the member text from the class rect's left edge.
/// PlantUML starts unadorned members (e.g. enum values) at x+5 with no
/// placeholder, while visibility-prefixed members reserve x+20 for the icon.
fn @entity.Member::member_text_x(self : @entity.Member) -> Int32 {
  if self.visibility is Unknown {
    5
  } else {
    20
  }
}

///|
fn @entity.Member::draw_visibility_icon(
  self : @entity.Member,
  graphic : @graphics.Graphic,
  x : Int32,
  baseline_y : Int32,
  defaults : @style.EntityColors,
) -> Unit {
  if self.visibility is Unknown {
    return
  }
  let (color, method_fill) = match self.visibility {
    Public =>
      (defaults.visibility_public_stroke, defaults.visibility_public_fill)
    Private =>
      (defaults.visibility_private_stroke, defaults.visibility_private_fill)
    Protected =>
      (defaults.visibility_protected_stroke, defaults.visibility_protected_fill)
    @entity.Package =>
      (defaults.visibility_package_stroke, defaults.visibility_package_fill)
    Unknown => (defaults.text, defaults.visibility_public_fill)
  }
  let fill : @graphics.Paint = if self.is_method {
    Color(method_fill)
  } else {
    None
  }
  let center_y = baseline_y - 4
  let shape : @graphics.Shape = match self.visibility {
    Public => Circle(center=class_point(x + 5, center_y), radius=3)
    Private =>
      Rectangle(
        origin=class_point(x + 2, center_y - 3),
        width=6,
        height=6,
        rx=None,
        ry=None,
      )
    Protected =>
      Path([
        MoveTo(class_point(x + 5, center_y - 4)),
        LineTo(class_point(x + 9, center_y)),
        LineTo(class_point(x + 5, center_y + 4)),
        LineTo(class_point(x + 1, center_y)),
        Close,
      ])
    @entity.Package =>
      Path([
        MoveTo(class_point(x + 5, center_y - 3)),
        LineTo(class_point(x + 9, center_y + 3)),
        LineTo(class_point(x + 1, center_y + 3)),
        Close,
      ])
    Unknown => return
  }
  graphic
  .with_style({
    ..Default::default(),
    fill,
    stroke: Color(color),
    stroke_width: Some(1),
  })
  .draw(shape)
}

///|
fn ClassTextMetrics::row_height(self : ClassTextMetrics) -> Int32 {
  self.regular.line_height.max(17)
}

///|
priv struct ClassHeaderLayout {
  width : Int32
  height : Int32
  circle_width : Int32
  circle_height : Int32
  /// Half width of the spot glyph: the circle radius for class diagrams, or
  /// half the measured kind word for the mbti family.
  spot_half_width : Int32
  title_width : Int32
  title_height : Int32
  title_text : String
  generic : String?
  generic_width : Int32
  generic_height : Int32
  stereotype_width : Int32
  stereotype_height : Int32
  stereotype : String?
  annotation_width : Int32
  annotation_height : Int32
  annotation : String?
}

///|
priv struct ClassHeaderPlacement {
  circle_center : (Int32, Int32)?
  title_x : Int32
  title_baseline : Int32
  stereotype_position : (Int32, Int32)?
  annotation_position : (Int32, Int32)?
}

///|
priv struct ClassBodyLayout {
  compartments : Array[ClassCompartment]?
  fields : Array[@entity.Member]
  methods : Array[@entity.Member]
  fields_height : Int32
  methods_height : Int32
  fields_collapsed : Bool
  methods_collapsed : Bool
  interactive : Bool
}

///|
/// Object headers have no class spot and keep the stereotype/name as one
/// centered stack.  Keeping this layout separate prevents class-only header
/// geometry from leaking into object diagrams.
priv struct ObjectHeaderLayout {
  width : Int32
  height : Int32
  title_width : Int32
  title_height : Int32
  stereotype_width : Int32
  stereotype_height : Int32
  stereotype : String?
}

///|
/// Object bodies are a single ordered list.  Separators remain in that list
/// so their position is preserved, while their height is accounted for
/// independently from member rows.
priv struct ObjectBodyLayout {
  compartments : Array[ClassCompartment]?
  entries : Array[@entity.Member]
  height : Int32
  has_visibility : Bool
}

///|
/// One ordered map row. `top` is relative to the map body, so SVG painting,
/// Graphviz ports, and fallback relation endpoints share the same geometry.
priv struct MapRowLayout {
  entry : @entity.MapEntry
  key : String
  top : Int32
  height : Int32
  port_id : String
}

///|
/// PlantUML's `TextBlockMap` sizes the two columns independently, then lets
/// linked rows span the resulting total width.
priv struct MapBodyLayout {
  rows : Array[MapRowLayout]
  key_column_width : Int32
  value_column_width : Int32
  width : Int32
  height : Int32
}

///|
fn body_section_height(
  entries : Array[@entity.Member],
  text_metrics : ClassTextMetrics,
) -> Int32 {
  if entries.is_empty() {
    8
  } else {
    let mut height = 7
    for entry in entries {
      height += entry.rendered_height(text_metrics)
    }
    height
  }
}

///|
fn member_rows_height(count : Int32, text_metrics : ClassTextMetrics) -> Int32 {
  7 + count * text_metrics.row_height()
}

///|
/// Measure a single header label (a stereotype or annotation) and return it
/// with its padded width and height.
///
/// Shared by the class and object header layouts; do not re-implement the
/// `(Some(display), width + padding, height)` triple locally.
fn measure_header_label(
  display : String,
  metrics : @metrics.FontMetrics,
  horizontal_padding : Int32,
) -> (String?, Int32, Int32) {
  let measured = metrics.entity_measure(display)
  (Some(display), measured.width + horizontal_padding, measured.height)
}

///|
fn @entity.Entity::header_layout(
  self : @entity.Entity,
  text_metrics : ClassTextMetrics,
  family : @entity.EntityFamily,
) -> ClassHeaderLayout {
  let text_metrics = text_metrics.for_entity(self)
  let title_metrics = self.title_metrics(text_metrics)
  let title_text = if text_metrics.generic_old {
    self.generic.map_or(self.display, generic => {
      self.display + "<" + generic + ">"
    })
  } else {
    self.display
  }
  let title = title_metrics.entity_measure(title_text)
  let generic = if text_metrics.generic_old { None } else { self.generic }
  let (generic_width, generic_height) = generic.map_or((0, 0), value => {
    let measured = text_metrics.class_stereotype.entity_measure(value)
    (
      measured.width + 4 * CLASS_GENERIC_MARGIN,
      measured.height + 4 * CLASS_GENERIC_MARGIN,
    )
  })
  let title_width = title.width + 2 * CLASS_NAME_HORIZONTAL_MARGIN
  // The mbti family replaces the circled letter with the kind word (struct,
  // trait, ...) drawn in bold, so its spot slot spans the measured word.
  let spot_word = if family is Mbti {
    Some(mbti_spot_word(self.kind))
  } else {
    None
  }
  let spot_half_width = spot_word.map_or(CLASS_SPOT_RADIUS, word => {
    (text_metrics.class_spot.entity_measure(word).width + 1) / 2
  })
  let circle_width = if self.circle_hidden {
    0
  } else {
    2 * spot_half_width + CLASS_SPOT_LEFT_MARGIN + CLASS_SPOT_RIGHT_MARGIN
  }
  let circle_height = if self.circle_hidden {
    0
  } else {
    2 * CLASS_SPOT_RADIUS + 2 * CLASS_SPOT_VERTICAL_MARGIN
  }
  let (stereotype, stereotype_width, stereotype_height) = match
    self.stereotype {
    Some(value) if !self.stereotype_hidden =>
      measure_header_label(
        @tokenizer.display_stereotype(value),
        text_metrics.class_stereotype,
        2 * CLASS_STEREOTYPE_HORIZONTAL_MARGIN,
      )
    _ => (None, 0, 0)
  }
  let (annotation, annotation_width, annotation_height) = match
    self.annotation {
    Some(value) =>
      measure_header_label(
        value,
        text_metrics.class_stereotype,
        2 * CLASS_STEREOTYPE_HORIZONTAL_MARGIN,
      )
    None => (None, 0, 0)
  }
  {
    width: circle_width +
    title_width.max(stereotype_width).max(annotation_width) +
    generic_width,
    height: circle_height
    .max(generic_height)
    .max(
      stereotype_height +
      title.height +
      annotation_height +
      CLASS_HEADER_VERTICAL_PADDING,
    ),
    circle_width,
    circle_height,
    spot_half_width,
    title_width,
    title_height: title.height,
    title_text,
    generic,
    generic_width,
    generic_height,
    stereotype_width,
    stereotype_height,
    stereotype,
    annotation_width,
    annotation_height,
    annotation,
  }
}

///|
fn @entity.Entity::object_header_layout(
  self : @entity.Entity,
  text_metrics : ClassTextMetrics,
) -> ObjectHeaderLayout {
  let title = text_metrics.regular.entity_measure(self.display)
  let title_width = title.width + OBJECT_TEXT_HORIZONTAL_PADDING * 2
  let (stereotype, stereotype_width, stereotype_height) = match
    self.stereotype {
    Some(value) if !self.stereotype_hidden =>
      measure_header_label(
        @tokenizer.display_stereotype(value),
        text_metrics.class_stereotype,
        2 * OBJECT_TEXT_HORIZONTAL_PADDING,
      )
    _ => (None, 0, 0)
  }
  {
    width: title_width.max(stereotype_width),
    height: title.height + stereotype_height + OBJECT_HEADER_VERTICAL_PADDING,
    title_width,
    title_height: title.height,
    stereotype_width,
    stereotype_height,
    stereotype,
  }
}

///|
fn @entity.Entity::object_body_layout(
  self : @entity.Entity,
  text_metrics : ClassTextMetrics,
) -> ObjectBodyLayout {
  let entries : Array[@entity.Member] = []
  let mut member_count = 0
  let mut members_height = 0
  let mut separator_count = 0
  let mut previous_separator = false
  for entry in self.members {
    guard self.entry_visible(entry) else { continue }
    if entry.separator is Some(_) {
      // PlantUML does not render leading, trailing, or repeated separators as
      // empty rows.  Filtering them here keeps the SVG and node size aligned.
      guard member_count > 0 && !previous_separator else { continue }
      entries.push(entry)
      separator_count += 1
      previous_separator = true
    } else {
      entries.push(entry)
      member_count += 1
      members_height += entry.rendered_height(text_metrics)
      previous_separator = false
    }
  }
  let has_visibility = self.members.any(entry => {
    self.entry_visible(entry) &&
    entry.separator is None &&
    !(entry.visibility is Unknown)
  })
  let height = if member_count == 0 {
    OBJECT_EMPTY_BODY_HEIGHT
  } else {
    OBJECT_BODY_BOTTOM_PADDING +
    members_height +
    separator_count * OBJECT_SEPARATOR_HEIGHT
  }
  let compartments = self.custom_compartments(text_metrics)
  let height = compartments.map_or(height, sections => {
    let mut height = 0
    for section in sections {
      height += section.height
    }
    height
  })
  { compartments, entries, height, has_visibility, }
}

///|
fn stable_port_identifier(value : String) -> String {
  let output = StringBuilder()
  output.write_string("p")
  for char in value {
    output.write_char('_')
    output.write_string(char.to_int().to_string(radix=16))
  }
  output.to_string()
}

///|
fn @entity.MapEntry::display_key(self : @entity.MapEntry) -> String {
  let chars = self.key.to_array()
  guard chars.length() > 0 else { return self.key }
  match chars[0] {
    '+' | '-' | '#' | '~' => self.key[1:].trim_start().to_owned()
    _ => self.key
  }
}

///|
fn @entity.MapEntry::port_id(self : @entity.MapEntry) -> String {
  stable_port_identifier(self.key)
}

///|
fn @entity.Entity::map_body_layout(
  self : @entity.Entity,
  text_metrics : ClassTextMetrics,
) -> MapBodyLayout {
  let rows : Array[MapRowLayout] = []
  let mut key_column_width = 0
  let mut value_column_width = 0
  let mut top = 0
  for entry in self.map_entries {
    let key = entry.display_key()
    let key_metrics = text_metrics.regular.entity_measure(key)
    let key_block_width = key_metrics.width + MAP_CELL_HORIZONTAL_PADDING * 2
    let (value_block_width, value_height) = match entry.content {
      MapValue(value) => {
        let metrics = text_metrics.regular.entity_measure(value)
        (
          metrics.width + MAP_CELL_HORIZONTAL_PADDING * 2,
          metrics.height + MAP_CELL_VERTICAL_PADDING * 2,
        )
      }
      MapLink(..) => (MAP_LINK_VALUE_DIAMETER, MAP_LINK_VALUE_DIAMETER)
    }
    let height = (key_metrics.height + MAP_CELL_VERTICAL_PADDING * 2).max(
      value_height,
    )
    rows.push({ entry, key, top, height, port_id: entry.port_id(), })
    key_column_width = key_column_width.max(key_block_width)
    value_column_width = value_column_width.max(value_block_width)
    top += height
  }
  {
    rows,
    key_column_width,
    value_column_width,
    width: key_column_width + value_column_width,
    height: top,
  }
}

///|
fn MapBodyLayout::row(self : MapBodyLayout, key : String) -> MapRowLayout? {
  for row in self.rows {
    if row.entry.key == key {
      return Some(row)
    }
  }
  None
}

///|
priv struct EntityNodePort {
  name : String
  top : Int32
  height : Int32
  score : Int32
}

///|
fn member_port_score(text : String, name : String) -> Int32 {
  guard text.contains(name) else { return 0 }
  let chars = text.to_array()
  let word = name.to_array()
  for start in 0..<(chars.length() - word.length() + 1) {
    let mut equal = true
    for offset in 0..<word.length() {
      if chars[start + offset] != word[offset] {
        equal = false
        break
      }
    }
    guard equal else { continue }
    let end = start + word.length()
    if (start == 0 || !@identifier.is_identifier_char(chars[start - 1])) &&
      (end == chars.length() || !@identifier.is_identifier_char(chars[end])) {
      return 100
    }
  }
  50
}

///|
/// Java MethodsOrFieldsArea elects the longest referenced short name for each
/// row, then Ports keeps the strongest word-boundary match for each name.
fn @entity.Entity::node_ports(
  self : @entity.Entity,
  requested : Array[String],
  text_metrics : ClassTextMetrics,
  family : @entity.EntityFamily,
) -> Array[EntityNodePort] {
  let text_metrics = text_metrics.for_entity(self)
  let capability = self.render_capability(family)
  if capability.ports is MapEntryPorts {
    let header = self.object_header_layout(text_metrics)
    return self.map_body_layout(text_metrics).rows.map(row => {
      name: row.entry.key,
      top: header.height + row.top,
      height: row.height,
      score: 100,
    })
  }
  guard capability.ports is MemberPorts && !requested.is_empty() else {
    return []
  }
  let names = requested.copy()
  names.sort_by((left, right) => {
    let length = right.length() - left.length()
    if length == 0 {
      left.compare(right)
    } else {
      length
    }
  })
  let rows : Array[(@entity.Member, Int32)] = []
  if capability.body is OrderedMembers {
    let mut top = self.object_header_layout(text_metrics).height
    let body = self.object_body_layout(text_metrics)
    if body.compartments is Some(sections) {
      for section in sections {
        let mut row_top = top + section.content_top
        for item in section.items {
          if item is MemberRow(entry, _) {
            rows.push((entry, row_top))
          }
          row_top += item.height()
        }
        top += section.height
      }
    } else {
      for entry in body.entries {
        if entry.separator is Some(_) {
          top += OBJECT_SEPARATOR_HEIGHT
        } else {
          rows.push((entry, top))
          top += entry.rendered_height(text_metrics)
        }
      }
    }
  } else {
    let header = self.header_layout(text_metrics, family)
    let body = self.body_layout(text_metrics, family)
    if body.compartments is Some(sections) {
      let mut top = header.height
      for section in sections {
        let mut row_top = top + section.content_top
        for item in section.items {
          if item is MemberRow(entry, _) {
            rows.push((entry, row_top))
          }
          row_top += item.height()
        }
        top += section.height
      }
    } else {
      if !body.fields_collapsed {
        let mut top = header.height
        for entry in body.fields {
          rows.push((entry, top))
          top += entry.rendered_height(text_metrics)
        }
      }
      if !body.methods_collapsed {
        let mut top = header.height + body.fields_height
        for entry in body.methods {
          rows.push((entry, top))
          top += entry.rendered_height(text_metrics)
        }
      }
    }
  }
  let elected : Map[String, EntityNodePort] = Map([])
  for row in rows {
    let (entry, top) = row
    for name in names {
      let score = member_port_score(entry.display, name)
      guard score > 0 else { continue }
      if elected.get(name).map_or(true, previous => previous.score < score) {
        elected[name] = {
          name,
          top,
          height: entry.rendered_height(text_metrics),
          score,
        }
      }
      break
    }
  }
  let ports = elected.values().to_array()
  ports.sort_by((left, right) => left.top - right.top)
  ports
}

///|
fn graphviz_entity_port(
  ports : Array[EntityNodePort],
  name : String?,
) -> @cgraph.Port? {
  guard name is Some(name) && ports.any(port => port.name == name) else {
    return None
  }
  Some({ name: Some(stable_port_identifier(name)), compass: None, })
}

///|
/// The same measured row positions supply node dimensions and the invisible
/// Graphviz HTML table, matching SvekNode.appendLabelHtmlSpecialForLink.
fn graphviz_entity_port_label(
  ports : Array[EntityNodePort],
  width : Int32,
  height : Int32,
) -> String {
  let output = StringBuilder()
  output <+
    "<<TABLE BORDER=\"0\" CELLBORDER=\"0\" CELLSPACING=\"0\" CELLPADDING=\"0\">"
  let mut top = 0
  for port in ports {
    if port.top > top {
      output <+
        "<TR><TD FIXEDSIZE=\"TRUE\" WIDTH=\"\{width}\" HEIGHT=\"\{port.top - top}\"></TD></TR>"
    }
    output <+
      "<TR><TD FIXEDSIZE=\"TRUE\" PORT=\"\{stable_port_identifier(port.name)}\" WIDTH=\"\{width}\" HEIGHT=\"\{port.height}\"></TD></TR>"
    top = port.top + port.height
  }
  if height > top {
    output <+
      "<TR><TD FIXEDSIZE=\"TRUE\" WIDTH=\"\{width}\" HEIGHT=\"\{height - top}\"></TD></TR>"
  }
  output <+ "</TABLE>>"
  output.to_string()
}

///|
/// Resolve a map entry port in local node coordinates for the non-Graphviz
/// fallback. Like PlantUML's dynamic record port, a row may attach on either
/// horizontal side depending on the other endpoint.
fn @entity.Entity::map_port_endpoint(
  self : @entity.Entity,
  port : String?,
  text_metrics : ClassTextMetrics,
  x : Int32,
  y : Int32,
  width : Int32,
  target_x : Int32,
) -> (Int32, Int32)? {
  guard self.kind is Map else { return None }
  guard port is Some(key) else { return None }
  guard self.map_body_layout(text_metrics).row(key) is Some(row) else {
    return None
  }
  let center_x = x + width / 2
  let port_x = if target_x < center_x { x } else { x + width }
  let port_y = y +
    self.object_header_layout(text_metrics).height +
    row.top +
    row.height / 2
  Some((port_x, port_y))
}

///|
/// One ordered JSON row inside the body. `top` is relative to the body so the
/// SVG painter, Graphviz node size, and fallback endpoints share one geometry.
priv struct JsonRowLayout {
  key : String?
  value : String?
  top : Int32
  hline : Bool
  hline_from : Int32
  hline_width : Int32
  value_x : Int32
}

///|
/// Vertical divider of one JSON object body, spanning the object's rows.
priv struct JsonDividerLayout {
  x : Int32
  top : Int32
  height : Int32
}

///|
priv struct JsonBodyLayout {
  rows : Array[JsonRowLayout]
  dividers : Array[JsonDividerLayout]
  width : Int32
  height : Int32
}

///|
priv struct JsonNodeSize {
  key_column_width : Int32
  width : Int32
  height : Int32
}

///|
/// `TextBlockCucaJSon` measures each object's key and value columns
/// independently; nested compounds participate with their own full width.
fn measure_json_node(
  node : @bodierjson.JsonNode,
  text_metrics : ClassTextMetrics,
) -> JsonNodeSize {
  match node {
    JsonObject(members) => {
      let mut key_column_width = 0
      let mut value_column_width = 0
      let mut height = 0
      for entry in members {
        let key = text_metrics.regular.entity_measure(entry.key)
        let value_size = measure_json_node(entry.value, text_metrics)
        key_column_width = key_column_width.max(
          key.width + MAP_CELL_HORIZONTAL_PADDING * 2,
        )
        value_column_width = value_column_width.max(value_size.width)
        height += (key.height + MAP_CELL_VERTICAL_PADDING * 2).max(
          value_size.height,
        )
      }
      {
        key_column_width,
        width: key_column_width + value_column_width,
        height,
      }
    }
    JsonArray(elements) => {
      let mut width = 0
      let mut height = 0
      for element in elements {
        let size = measure_json_node(element, text_metrics)
        width = width.max(size.width)
        height += size.height
      }
      { key_column_width: 0, width, height, }
    }
    _ => {
      let scalar = text_metrics.regular.entity_measure(node.display())
      {
        key_column_width: 0,
        width: scalar.width + MAP_CELL_HORIZONTAL_PADDING * 2,
        height: scalar.height + MAP_CELL_VERTICAL_PADDING * 2,
      }
    }
  }
}

///|
/// Flatten a JSON node into ordered body rows. Rows carry their absolute body
/// offsets; nested compounds append their own rows below the member row and
/// emit their own divider. Object hlines precede every row, array hlines
/// precede all but the first element, and both span the enclosing value
/// column (`hline_width`) like `TextBlockJson.drawU`.
fn build_json_rows(
  node : @bodierjson.JsonNode,
  text_metrics : ClassTextMetrics,
  rows : Array[JsonRowLayout],
  dividers : Array[JsonDividerLayout],
  origin_x : Int32,
  hline_width : Int32,
  top : Int32,
) -> Unit {
  match node {
    JsonObject(members) => {
      let size = measure_json_node(node, text_metrics)
      dividers.push({
        x: origin_x + size.key_column_width,
        top,
        height: size.height,
      })
      let mut current_top = top
      for entry in members {
        let key = text_metrics.regular.entity_measure(entry.key)
        let value_size = measure_json_node(entry.value, text_metrics)
        let row_height = (key.height + MAP_CELL_VERTICAL_PADDING * 2).max(
          value_size.height,
        )
        rows.push({
          key: Some(entry.key),
          value: match entry.value {
            JsonObject(_) | JsonArray(_) => None
            _ => Some(entry.value.display())
          },
          top: current_top,
          hline: true,
          hline_from: origin_x,
          hline_width,
          value_x: origin_x + size.key_column_width,
        })
        match entry.value {
          JsonObject(_) | JsonArray(_) =>
            build_json_rows(
              entry.value,
              text_metrics,
              rows,
              dividers,
              origin_x + size.key_column_width,
              hline_width - size.key_column_width,
              current_top,
            )
          _ => ()
        }
        current_top += row_height
      }
    }
    JsonArray(elements) => {
      let mut current_top = top
      for index, element in elements {
        let element_size = measure_json_node(element, text_metrics)
        rows.push({
          key: None,
          value: match element {
            JsonObject(_) | JsonArray(_) => None
            _ => Some(element.display())
          },
          top: current_top,
          hline: index > 0,
          hline_from: origin_x,
          hline_width,
          value_x: origin_x,
        })
        match element {
          JsonObject(_) | JsonArray(_) =>
            build_json_rows(
              element, text_metrics, rows, dividers, origin_x, hline_width, current_top,
            )
          _ => ()
        }
        current_top += element_size.height
      }
    }
    _ =>
      rows.push({
        key: None,
        value: Some(node.display()),
        top,
        hline: false,
        hline_from: origin_x,
        hline_width,
        value_x: origin_x,
      })
  }
}

///|
fn @entity.Entity::json_body_layout(
  self : @entity.Entity,
  text_metrics : ClassTextMetrics,
) -> JsonBodyLayout {
  match self.json_tree {
    Some(tree) => {
      let rows : Array[JsonRowLayout] = []
      let dividers : Array[JsonDividerLayout] = []
      let size = measure_json_node(tree, text_metrics)
      build_json_rows(tree, text_metrics, rows, dividers, 0, size.width, 0)
      { rows, dividers, width: size.width, height: size.height, }
    }
    None => { rows: [], dividers: [], width: 0, height: 0, }
  }
}

///|
/// `EntityImageJson` stacks the stereotype without margins and wraps the
/// title with a 2px vertical margin on both sides. The width and centering
/// come from the object header contract.
fn @entity.Entity::json_header_layout(
  self : @entity.Entity,
  text_metrics : ClassTextMetrics,
) -> ObjectHeaderLayout {
  let header = self.object_header_layout(text_metrics)
  { ..header, height: header.height + 2, }
}

///|
fn ObjectHeaderLayout::json_placement(
  self : ObjectHeaderLayout,
  rect_width : Int32,
) -> (Int32, Int32, (Int32, Int32)?) {
  let (title_x, title_baseline, stereotype_position) = self.placement(
    rect_width,
  )
  (title_x, title_baseline + 2, stereotype_position)
}

///|
fn ObjectHeaderLayout::placement(
  self : ObjectHeaderLayout,
  rect_width : Int32,
) -> (Int32, Int32, (Int32, Int32)?) {
  let content_width = self.title_width.max(self.stereotype_width)
  let content_x = ((rect_width - content_width).to_double() / 2.0)
    .max(0.0)
    .round()
    .to_int()
  let title_x = content_x +
    ((content_width - self.title_width).to_double() / 2.0).round().to_int() +
    OBJECT_TEXT_HORIZONTAL_PADDING
  let title_baseline = self.stereotype_height +
    self.title_height -
    OBJECT_TEXT_BASELINE_BOTTOM_GAP
  let stereotype_position = self.stereotype.map(_ => {
    (
      content_x +
      ((content_width - self.stereotype_width).to_double() / 2.0)
      .round()
      .to_int() +
      OBJECT_TEXT_HORIZONTAL_PADDING,
      self.stereotype_height - OBJECT_TEXT_BASELINE_BOTTOM_GAP,
    )
  })
  (title_x, title_baseline, stereotype_position)
}

///|
fn @entity.Entity::title_metrics(
  self : @entity.Entity,
  text_metrics : ClassTextMetrics,
) -> @metrics.FontMetrics {
  match self.kind {
    @entity.EntityKind::AbstractClass | @entity.EntityKind::Interface =>
      text_metrics.italic
    _ => text_metrics.regular
  }
}

///|
/// Positions the circled character, stereotype, and name within the final
/// class width using PlantUML HeaderLayout's surplus-width split.
fn ClassHeaderLayout::placement(
  self : ClassHeaderLayout,
  rect_width : Int32,
) -> ClassHeaderPlacement {
  let content_width = self.title_width
    .max(self.stereotype_width)
    .max(self.annotation_width)
  let circle_width = self.circle_width.to_double()
  let surplus = (rect_width.to_double() -
  circle_width -
  content_width.to_double() -
  self.generic_width.to_double()).max(0.0)
  let h2 = (circle_width / 4.0).min(surplus * 0.1)
  let h1 = (surplus - h2) / 2.0
  let circle_center = if self.circle_width == 0 {
    None
  } else {
    Some(
      (
        (h1 +
        CLASS_SPOT_LEFT_MARGIN.to_double() +
        self.spot_half_width.to_double())
        .round()
        .to_int(),
        ((self.height - self.circle_height).to_double() / 2.0 +
        CLASS_SPOT_VERTICAL_MARGIN.to_double() +
        CLASS_SPOT_RADIUS.to_double())
        .round()
        .to_int(),
      ),
    )
  }
  let content_x = circle_width + h1 + h2
  let vertical_surplus = (self.height -
    self.stereotype_height -
    self.title_height -
    self.annotation_height).to_double() /
    2.0
  let title_x = (content_x +
    (content_width - self.title_width).to_double() / 2.0 +
    CLASS_NAME_HORIZONTAL_MARGIN.to_double())
    .round()
    .to_int()
  let title_baseline = (vertical_surplus +
    self.stereotype_height.to_double() +
    self.title_height.to_double() -
    CLASS_TEXT_BASELINE_BOTTOM_GAP.to_double())
    .round()
    .to_int()
  let stereotype_position = self.stereotype.map(_ => {
    (
      (content_x +
      (content_width - self.stereotype_width).to_double() / 2.0 +
      CLASS_STEREOTYPE_HORIZONTAL_MARGIN.to_double())
      .round()
      .to_int(),
      (vertical_surplus +
      self.stereotype_height.to_double() -
      CLASS_TEXT_BASELINE_BOTTOM_GAP.to_double())
      .round()
      .to_int(),
    )
  })
  let annotation_position = self.annotation.map(_ => {
    (
      (content_x +
      (content_width - self.annotation_width).to_double() / 2.0 +
      CLASS_STEREOTYPE_HORIZONTAL_MARGIN.to_double())
      .round()
      .to_int(),
      (vertical_surplus +
      self.stereotype_height.to_double() +
      self.title_height.to_double() +
      self.annotation_height.to_double() -
      CLASS_TEXT_BASELINE_BOTTOM_GAP.to_double())
      .round()
      .to_int(),
    )
  })
  {
    circle_center,
    title_x,
    title_baseline,
    stereotype_position,
    annotation_position,
  }
}

///|
/// The fields and methods portions of the class body. MethodsOrFieldsArea
/// always contributes its separator and vertical margins for the class
/// family, even when that portion has no visible members; the mbti family
/// collapses an empty portion so its type skeletons keep no spare strip.
fn @entity.Entity::body_layout(
  self : @entity.Entity,
  text_metrics : ClassTextMetrics,
  family : @entity.EntityFamily,
) -> ClassBodyLayout {
  let text_metrics = text_metrics.for_entity(self)
  let visible = self.members.filter(entry => {
    self.entry_visible(entry) && entry.separator is None
  })
  let fields = visible.filter(entry => !entry.is_method)
  let methods = visible.filter(entry => entry.is_method)
  let skeleton = family is Mbti
  let state = if family.capability().class_members_collapsible {
    text_metrics.member_interaction.map(interaction => {
      interaction.states
      .get(self.qualified_code)
      .unwrap_or(
        if skeleton {
          interaction.mbti_defaults.member_state()
        } else {
          { fields_expanded: false, methods_expanded: false, }
        },
      )
    })
  } else {
    None
  }
  let fields_collapsed = state.map_or(false, state => !state.fields_expanded)
  let methods_collapsed = state.map_or(false, state => {
    !(if skeleton { state.methods_expanded } else { state.fields_expanded })
  })
  let section_height = (entries : Array[@entity.Member], collapsed : Bool) => {
    if skeleton && entries.is_empty() {
      0
    } else if collapsed {
      if skeleton {
        member_rows_height(1, text_metrics)
      } else {
        0
      }
    } else {
      body_section_height(entries, text_metrics)
    }
  }
  let compartments = if !(family is Mbti) && !fields_collapsed {
    self.custom_compartments(text_metrics)
  } else {
    None
  }
  let mut custom_height = 0
  if compartments is Some(sections) {
    for section in sections {
      custom_height += section.height
    }
  }
  {
    compartments,
    fields,
    methods,
    fields_collapsed,
    methods_collapsed,
    interactive: state is Some(_),
    fields_height: if compartments is Some(_) {
      custom_height
    } else {
      section_height(fields, fields_collapsed)
    },
    methods_height: if compartments is Some(_) {
      0
    } else {
      section_height(methods, methods_collapsed)
    },
  }
}

///|
fn @entity.Entity::entry_visible(
  self : @entity.Entity,
  entry : @entity.Member,
) -> Bool {
  !entry.is_hidden &&
  !(entry.is_method && self.methods_hidden) &&
  !(!entry.is_method && entry.separator is None && self.fields_hidden)
}

///|
priv struct ClassTextMetrics {
  text_context : @style.RenderContext
  style : @style.DocumentStyle
  regular : @metrics.FontMetrics
  italic : @metrics.FontMetrics
  class_stereotype : @metrics.FontMetrics
  class_stereotype_font_family : String
  /// Bold 12px font of the class spot; the mbti family measures its kind word
  /// (struct, trait, ...) with it.
  class_spot : @metrics.FontMetrics
  usecase_regular : @metrics.FontMetrics
  usecase_italic : @metrics.FontMetrics
  actor_regular : @metrics.FontMetrics
  actor_italic : @metrics.FontMetrics
  usecase_font_family : String
  actor_font_family : String
  relation_label_regular : @metrics.FontMetrics
  relation_end_regular : @metrics.FontMetrics
  relation_end_font_family : String
  arrow_regular : @metrics.FontMetrics
  note : @metrics.FontMetrics
  actor_style : String
  component_style : String
  generic_old : Bool
  minimum_class_width : Int32
  member_interaction : MemberInteraction?
}

///|
priv enum ActorAppearance {
  Stickman
  Awesome
  Hollow
}

///|
priv struct NodeGeometry {
  width : Int32
  height : Int32
  shape : @entity.NodeShape
}

///|
const TEXT_BLOCK_ELLIPSE_MARGIN : Double = 6.0

///|
const CLASS_NAME_HORIZONTAL_MARGIN : Int32 = 3

///|
const CLASS_STEREOTYPE_HORIZONTAL_MARGIN : Int32 = 1

///|
const CLASS_STEREOTYPE_FONT_SIZE : Int32 = 12

///|
const CLASS_HEADER_VERTICAL_PADDING : Int32 = 10

///|
const CLASS_SPOT_RADIUS : Int32 = 11

///|
const CLASS_SPOT_LEFT_MARGIN : Int32 = 4

///|
const CLASS_SPOT_RIGHT_MARGIN : Int32 = 0

///|
const CLASS_SPOT_VERTICAL_MARGIN : Int32 = 5

///|
/// Font size of the class spot, matching the `.class-spot` CSS rule.
const CLASS_SPOT_FONT_SIZE : Int32 = 12

///|
const CLASS_TEXT_BASELINE_BOTTOM_GAP : Int32 = 3

///|
/// Object image tokens mirror PlantUML's object style padding and body rows.
const OBJECT_TEXT_HORIZONTAL_PADDING : Int32 = 5

///|
const OBJECT_HEADER_VERTICAL_PADDING : Int32 = 2

///|
const OBJECT_TEXT_BASELINE_BOTTOM_GAP : Int32 = 3

///|
const OBJECT_BODY_BOTTOM_PADDING : Int32 = 7

///|
const OBJECT_EMPTY_BODY_HEIGHT : Int32 = 16

///|
const OBJECT_SEPARATOR_HEIGHT : Int32 = 7

///|
const OBJECT_ROUND_CORNER : Double = 2.5

///|
/// `TextBlockMap` wraps cell text with a 5px horizontal and 2px vertical
/// margin. Linked entries use its 7px point block for the second column.
const MAP_CELL_HORIZONTAL_PADDING : Int32 = 5

///|
const MAP_CELL_VERTICAL_PADDING : Int32 = 2

///|
const MAP_LINK_VALUE_DIAMETER : Int32 = 7

///|
const USECASE_BODY_HORIZONTAL_MARGIN : Int32 = 12

///|
const ACTOR_FIGURE_WIDTH : Int32 = 29

///|
const ACTOR_FIGURE_HEIGHT : Int32 = 62

///|
const ACTOR_AWESOME_WIDTH : Int32 = 57

///|
const ACTOR_AWESOME_HEIGHT : Int32 = 62

///|
const ACTOR_HOLLOW_WIDTH : Int32 = 28

///|
const ACTOR_HOLLOW_HEIGHT : Int32 = 35

///|
const COMPONENT_TAB_WIDTH : Int32 = 15

///|
const COMPONENT_TAB_HEIGHT : Int32 = 10

///|
const COMPONENT_TAB_INSET : Int32 = 5

///|
const COMPONENT_TAB_MARK_WIDTH : Int32 = 4

///|
const COMPONENT_TAB_MARK_HEIGHT : Int32 = 2

///|
const COMPONENT_TAB_MARK_LEFT_OFFSET : Int32 = 2

///|
const COMPONENT_TAB_MARK_TOP_OFFSET : Int32 = 2

///|
const COMPONENT_TAB_MARK_GAP : Int32 = 4

///|
/// `EntityImageLollipopInterface` is a fixed 10x10 circle image with the
/// interface name centered below the circle.
const LOLLIPOP_SIZE : Int32 = 10

///|
/// `EntityImageAssociationPoint` is a fixed 4x4 filled circle.
const ASSOCIATION_POINT_SIZE : Int32 = 4

///|
/// `EntityImagePort`: a fixed 12x12 square with the name above or below.
const PORT_SIZE : Int32 = 12

///|
const USECASE_RELATION_LABEL_FONT_SIZE : Int32 = 13

///|
const NOTE_FONT_SIZE : Int32 = 13

///|
const NOTE_LEFT_PADDING : Int32 = 6

///|
const NOTE_RIGHT_PADDING : Int32 = 15

///|
const NOTE_VERTICAL_PADDING : Int32 = 5

///|
/// PlantUML SvekResult canvas margins: the drawn content is shifted so its
/// top-left corner sits at (6, 6) and the canvas extends 15px beyond the
/// content's bottom-right corner.
const SVG_MARGIN_LEFT : Int32 = 6

///|
const SVG_MARGIN_TOP : Int32 = 6

///|
const SVG_MARGIN_RIGHT : Int32 = 15

///|
const SVG_MARGIN_BOTTOM : Int32 = 15

///|
const RELATION_LABEL_FONT_SIZE : Int32 = 12

///|
/// Class relation endpoint labels use PlantUML's cardinality font role.
const RELATION_END_FONT_SIZE : Int32 = PLANTUML_RELATION_LABEL_FONT_SIZE

///|
fn ClassTextMetrics::new(
  text_context : @style.RenderContext,
  style : @style.DocumentStyle,
  role~ : String = "Class",
) -> ClassTextMetrics {
  let default_size = if style.font_size is None {
    14
  } else {
    style.font_size_value()
  }
  let font_size = style.property_font_size(
    role + "FontSize",
    fallback=default_size,
  )
  let family = style.property_font_family(role + "FontName")
  let face = style.property(role + "FontStyle").unwrap_or("").to_lower()
  let weight = if face.contains("bold") { 700 } else { 400 }
  let usecase_font_size = @entity.usecase_font_size(style, fallback=font_size)
  let actor_font_size = @entity.actor_font_size(style, fallback=font_size)
  let usecase_font_family = @entity.usecase_font_family(style)
  let actor_font_family = @entity.actor_font_family(style)
  let class_stereotype_font_family = @entity.class_stereotype_font_family(style)
  let class_stereotype_font_size = @entity.class_stereotype_font_size(
    style,
    fallback=CLASS_STEREOTYPE_FONT_SIZE,
  )
  {
    text_context,
    style,
    regular: style.font_metrics_for(
      text_context,
      family,
      font_size~,
      font_weight=weight,
      font_style=if face.contains("italic") { Italic } else { Normal },
    ),
    italic: style.font_metrics_for(
      text_context,
      family,
      font_size~,
      font_weight=weight,
      font_style=Italic,
    ),
    class_stereotype: style.font_metrics_for(
      text_context,
      class_stereotype_font_family,
      font_size=class_stereotype_font_size,
      font_style=Italic,
    ),
    class_stereotype_font_family,
    class_spot: style.font_metrics(
      text_context,
      font_size=CLASS_SPOT_FONT_SIZE,
      font_weight=700,
    ),
    usecase_regular: style.font_metrics_for(
      text_context,
      usecase_font_family,
      font_size=usecase_font_size,
    ),
    usecase_italic: style.font_metrics_for(
      text_context,
      usecase_font_family,
      font_size=usecase_font_size,
      font_style=Italic,
    ),
    actor_regular: style.font_metrics_for(
      text_context,
      actor_font_family,
      font_size=actor_font_size,
    ),
    actor_italic: style.font_metrics_for(
      text_context,
      actor_font_family,
      font_size=actor_font_size,
      font_style=Italic,
    ),
    usecase_font_family,
    actor_font_family,
    relation_label_regular: style.font_metrics(
      text_context,
      font_size=RELATION_LABEL_FONT_SIZE,
    ),
    relation_end_regular: style.font_metrics(
      text_context,
      font_size=RELATION_END_FONT_SIZE,
    ),
    relation_end_font_family: style.font_family(),
    arrow_regular: style.font_metrics_for(
      text_context,
      @entity.arrow_font_family(style),
      font_size=@entity.arrow_font_size(
        style,
        fallback=USECASE_RELATION_LABEL_FONT_SIZE,
      ),
    ),
    note: style.font_metrics(text_context, font_size=NOTE_FONT_SIZE),
    actor_style: @entity.actor_style(style),
    generic_old: style
    .property("GenericDisplay")
    .map_or(false, value => value.equal_ignore_ascii_case("old")),
    minimum_class_width: style
    .property("MinClassWidth")
    .map_or(0, value => @string.parse_int(value) catch { _ => 0 }),
    component_style: style
    .property("ComponentStyle")
    .unwrap_or("uml2")
    .to_lower(),
    member_interaction: None,
  }
}

///|
fn actor_appearance(style : String) -> ActorAppearance {
  match style {
    "awesome" => Awesome
    "hollow" => Hollow
    _ => Stickman
  }
}

///|
fn actor_figure_geometry(
  appearance : ActorAppearance,
  business~ : Bool,
) -> (Int32, Int32) {
  if business {
    return (ACTOR_FIGURE_WIDTH, ACTOR_FIGURE_HEIGHT)
  }
  match appearance {
    Awesome => (ACTOR_AWESOME_WIDTH, ACTOR_AWESOME_HEIGHT)
    Hollow => (ACTOR_HOLLOW_WIDTH, ACTOR_HOLLOW_HEIGHT)
    Stickman => (ACTOR_FIGURE_WIDTH, ACTOR_FIGURE_HEIGHT)
  }
}

///|
fn @entity.Entity::class_node_size(
  self : @entity.Entity,
  text_metrics : ClassTextMetrics,
  family : @entity.EntityFamily,
) -> (Int32, Int32) {
  let header = self.header_layout(text_metrics, family)
  let body = self.body_layout(text_metrics, family)
  let mut width = header.width.max(text_metrics.minimum_class_width)
  if body.compartments is Some(sections) {
    for section in sections {
      width = width.max(section.width)
    }
    return (width, header.height + body.fields_height)
  }
  let visible = (if body.fields_collapsed { [] } else { body.fields }) +
    (if body.methods_collapsed { [] } else { body.methods })
  for entry in visible {
    let metrics = if entry.is_abstract {
      text_metrics.italic
    } else {
      text_metrics.regular
    }
    width = width.max(
      metrics.entity_measure(entry.display).width + entry.member_text_x() + 5,
    )
  }
  (width, header.height + body.fields_height + body.methods_height)
}

///|
fn @entity.Entity::object_node_size(
  self : @entity.Entity,
  text_metrics : ClassTextMetrics,
) -> (Int32, Int32) {
  let header = self.object_header_layout(text_metrics)
  let body = self.object_body_layout(text_metrics)
  if body.compartments is Some(sections) {
    let mut width = header.width
    for section in sections {
      width = width.max(section.width)
    }
    return (width, header.height + body.height)
  }
  let text_x = if body.has_visibility { 20 } else { 5 }
  let mut width = header.width
  for entry in body.entries {
    guard entry.separator is None else { continue }
    let text_width = text_metrics.regular.entity_measure(entry.display).width
    width = width.max(text_width + text_x + OBJECT_TEXT_HORIZONTAL_PADDING)
  }
  (width, header.height + body.height)
}

///|
fn @entity.Entity::map_node_size(
  self : @entity.Entity,
  text_metrics : ClassTextMetrics,
) -> (Int32, Int32) {
  let header = self.object_header_layout(text_metrics)
  let body = self.map_body_layout(text_metrics)
  (header.width.max(body.width), header.height + body.height)
}

///|
fn @entity.Entity::json_node_size(
  self : @entity.Entity,
  text_metrics : ClassTextMetrics,
) -> (Int32, Int32) {
  let header = self.json_header_layout(text_metrics)
  let body = self.json_body_layout(text_metrics)
  (header.width.max(body.width), header.height + body.height)
}

///|
fn @entity.Entity::usecase_content_layout(
  self : @entity.Entity,
  text_metrics : ClassTextMetrics,
) -> (Int32, Int32, String?) {
  let title = text_metrics.usecase_regular.entity_measure(self.display)
  // BodyEnhanced1 uses TextBlockUtils.withMargin(block, 6, 0), which adds
  // 6px to both horizontal sides. Its UEmpty footprint participates in sizing.
  let title_width = title.width + USECASE_BODY_HORIZONTAL_MARGIN
  match self.stereotype {
    Some(stereotype) if !self.stereotype_hidden => {
      let display = @tokenizer.display_stereotype(stereotype)
      let stereotype_metrics = text_metrics.usecase_italic.entity_measure(
        display,
      )
      (
        title_width.max(stereotype_metrics.width),
        title.height + stereotype_metrics.height,
        Some(display),
      )
    }
    _ => (title_width, title.height, None)
  }
}

///|
/// Matches TextBlockInEllipse: calculate the smallest ellipse containing the
/// text footprint, then expand it by UEllipse.bigger(6).
fn text_block_in_ellipse_geometry(
  width : Int32,
  height : Int32,
) -> (Int32, Int32) {
  let width = width.max(1).to_double()
  let height = height.max(1).to_double()
  let alpha = (height / width).max(0.2).min(0.8)
  let radius = (width * width + height / alpha * (height / alpha)).sqrt() / 2.0
  (
    (2.0 * radius + TEXT_BLOCK_ELLIPSE_MARGIN).ceil().to_int(),
    (2.0 * radius * alpha + TEXT_BLOCK_ELLIPSE_MARGIN).ceil().to_int(),
  )
}

///|
const BUSINESS_MARK_ELLIPSE_SCALE : Double = 0.99

///|
const BUSINESS_MARK_USECASE_ANGLE : Double = 20.0 * @math.PI / 180.0

///|
const BUSINESS_MARK_ACTOR_ANGLE : Double = 21.0 * @math.PI / 64.0

///|
fn ellipse_point_at_angle(
  center_x : Int32,
  center_y : Int32,
  radius_x : Double,
  radius_y : Double,
  angle : Double,
) -> (Double, Double) {
  (
    center_x.to_double() + radius_x * @math.cos(angle),
    center_y.to_double() + radius_y * @math.sin(angle),
  )
}

///|
/// Mirrors EntityImageUseCase.specialBusiness: a short chord along the
/// ellipse's upper-right perimeter, leaving the display text unobscured.
fn usecase_business_mark(
  x : Int32,
  y : Int32,
  width : Int32,
  height : Int32,
) -> ((Double, Double), (Double, Double)) {
  let radius_x = width.to_double() / 2.0
  let radius_y = height.to_double() / 2.0
  let rotation = @math.PI / 4.0
  let z = radius_x *
    @math.cos(BUSINESS_MARK_USECASE_ANGLE) *
    @math.cos(rotation) -
    radius_y * @math.sin(BUSINESS_MARK_USECASE_ANGLE) * @math.sin(rotation)
  let a = radius_x * @math.cos(rotation)
  let b = radius_y * @math.sin(rotation)
  let other_cosine = (2.0 * a * z / (a * a + b * b) -
    @math.cos(BUSINESS_MARK_USECASE_ANGLE))
    .max(-1.0)
    .min(1.0)
  let other_angle = -@math.acos(other_cosine)
  let center_x = x + width / 2
  let center_y = y + height / 2
  let mark_radius_x = radius_x * BUSINESS_MARK_ELLIPSE_SCALE
  let mark_radius_y = radius_y * BUSINESS_MARK_ELLIPSE_SCALE
  (
    ellipse_point_at_angle(
      center_x,
      center_y,
      mark_radius_x,
      mark_radius_y,
      -BUSINESS_MARK_USECASE_ANGLE,
    ),
    ellipse_point_at_angle(
      center_x,
      center_y,
      mark_radius_x,
      mark_radius_y,
      -other_angle,
    ),
  )
}

///|
/// Mirrors ActorStickMan.specialBusiness with chord endpoints on the head.
fn actor_business_mark(
  center_x : Int32,
  center_y : Int32,
  radius : Int32,
) -> ((Double, Double), (Double, Double)) {
  let radius = radius.to_double()
  (
    ellipse_point_at_angle(
      center_x,
      center_y,
      radius,
      radius,
      @math.PI / 4.0 + BUSINESS_MARK_ACTOR_ANGLE,
    ),
    ellipse_point_at_angle(
      center_x,
      center_y,
      radius,
      radius,
      @math.PI / 4.0 - BUSINESS_MARK_ACTOR_ANGLE,
    ),
  )
}

///|
fn @entity.Entity::actor_content_layout(
  self : @entity.Entity,
  text_metrics : ClassTextMetrics,
) -> (Int32, Int32, String?) {
  let title = text_metrics.actor_regular.entity_measure(self.display)
  let (figure_width, figure_height) = actor_figure_geometry(
    actor_appearance(text_metrics.actor_style),
    business=self.kind is @entity.EntityKind::BusinessActor,
  )
  match self.stereotype {
    Some(stereotype) if !self.stereotype_hidden => {
      let display = @tokenizer.display_stereotype(stereotype)
      let stereotype_metrics = text_metrics.actor_italic.entity_measure(display)
      (
        title.width.max(stereotype_metrics.width).max(figure_width),
        stereotype_metrics.height + figure_height + title.height,
        Some(display),
      )
    }
    _ => (title.width.max(figure_width), figure_height + title.height, None)
  }
}

///|
fn @entity.Entity::component_geometry(
  self : @entity.Entity,
  text_metrics : ClassTextMetrics,
) -> NodeGeometry {
  let text = self.description_text_layout(text_metrics)
  let (left, right, top, bottom) = component_margins(
    text_metrics.component_style,
  )
  {
    width: text.block_width + left + right,
    height: text.block_height + top + bottom,
    shape: Box,
  }
}

///|
fn @entity.Entity::node_geometry(
  self : @entity.Entity,
  text_metrics : ClassTextMetrics,
  family : @entity.EntityFamily,
) -> NodeGeometry {
  let text_metrics = text_metrics.for_entity(self)
  let capability = self.render_capability(family)
  match (capability.header, capability.body, capability.renderer) {
    (ObjectHeader, OrderedMembers, ObjectRenderer) => {
      let (width, height) = self.object_node_size(text_metrics)
      { width, height, shape: capability.shape, }
    }
    (ObjectHeader, JsonData, JsonRenderer) => {
      let (width, height) = self.json_node_size(text_metrics)
      { width, height, shape: capability.shape, }
    }
    (ObjectHeader, MapEntries, MapRenderer) => {
      let (width, height) = self.map_node_size(text_metrics)
      { width, height, shape: capability.shape, }
    }
    (DescriptionHeader, NoBody, UsecaseRenderer) => {
      let (content_width, content_height, _) = self.usecase_content_layout(
        text_metrics,
      )
      let (width, height) = text_block_in_ellipse_geometry(
        content_width, content_height,
      )
      { width, height, shape: capability.shape, }
    }
    (DescriptionHeader, NoBody, ActorRenderer) => {
      let (width, height, _) = self.actor_content_layout(text_metrics)
      { width, height, shape: capability.shape, }
    }
    (DescriptionHeader, NoBody, ComponentRenderer) =>
      self.component_geometry(text_metrics)
    (DescriptionHeader, NoBody, DescriptionRenderer) => {
      let (width, height) = self.description_layout(text_metrics).dimension()
      {
        width,
        height,
        shape: if self.description_symbol() is CircleSymbol {
          InterfaceCircle
        } else {
          capability.shape
        },
      }
    }
    (DescriptionHeader, NoBody, PortRenderer) =>
      { width: PORT_SIZE, height: PORT_SIZE, shape: Box, }
    (DescriptionHeader, NoBody, LollipopRenderer) =>
      { width: LOLLIPOP_SIZE, height: LOLLIPOP_SIZE, shape: Circle, }
    (DescriptionHeader, NoBody, DiamondRenderer) =>
      {
        width: ASSOCIATION_DIAMOND_SIZE,
        height: ASSOCIATION_DIAMOND_SIZE,
        shape: Rhombus,
      }
    (DescriptionHeader, NoBody, PointRenderer) =>
      {
        width: ASSOCIATION_POINT_SIZE,
        height: ASSOCIATION_POINT_SIZE,
        shape: Circle,
      }
    (ClassHeader, ClassCompartments, ClassRenderer) => {
      let (width, height) = self.class_node_size(text_metrics, family)
      { width, height, shape: capability.shape, }
    }
    _ => panic()
  }
}

///|
/// USymbolComponent1/USymbolRectangle use equal ten-pixel margins;
/// USymbolComponent2 reserves the icon at the top right.
fn component_margins(style : String) -> (Int32, Int32, Int32, Int32) {
  match style {
    "uml1" | "rectangle" => (10, 10, 10, 10)
    _ => (15, 25, 20, 10)
  }
}

///|
/// EntityImageAssociation.SIZE is the half diagonal of the diamond.
const ASSOCIATION_DIAMOND_SIZE : Int32 = 24

///|
const CLASS_GENERIC_MARGIN : Int32 = 1

///|
const CLASS_GENERIC_OVERHANG : Int32 = 4

///|
fn ClassHeaderLayout::generic_rect(
  self : ClassHeaderLayout,
  width : Int32,
) -> (Int32, Int32, Int32, Int32) {
  (
    width - self.generic_width + CLASS_GENERIC_OVERHANG + CLASS_GENERIC_MARGIN,
    -CLASS_GENERIC_OVERHANG + CLASS_GENERIC_MARGIN,
    self.generic_width - 2 * CLASS_GENERIC_MARGIN,
    self.generic_height - 2 * CLASS_GENERIC_MARGIN,
  )
}
