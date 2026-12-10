///|
/// Normalize a PlantUML label while preserving its internal markup.
pub fn normalize_label(value : String) -> String? {
  let value = value.trim().to_owned()
  if value.length() == 0 {
    None
  } else {
    Some(value)
  }
}

///|
/// Preserve the remaining escapes after the first escaped newline.
pub fn display_lines_with_first_escaped_newline(value : String) -> Iter[String] {
  value.replace(old="\\n", new="\n").split("\n").map(StringView::to_owned)
}

///|
/// Normalize a PlantUML stereotype token.
pub fn normalize_stereotype(value : String) -> String? {
  let value = value.trim().to_owned()
  if value.has_prefix("<<") && value.has_suffix(">>") && value.length() > 4 {
    Some(value)
  } else {
    None
  }
}

///|
/// Render a parsed stereotype with PlantUML's default guillemets.
pub fn display_stereotype(value : String) -> String {
  if value.has_prefix("<<") && value.has_suffix(">>") && value.length() >= 4 {
    return "«" + value[2:value.length() - 2].to_owned() + "»"
  }
  value
}
