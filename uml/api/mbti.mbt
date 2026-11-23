///|
/// Render an MBTI interface body (without `@startuml '.mbti` / `@enduml`)
/// to standalone SVG.
pub fn render_mbti_svg(
  source : String,
  measurer~ : @metrics.Measurer,
  graphviz_context~ : @graphviz_text.Context,
  standalone_alias~ : Bool = false,
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
  options~ : @entity.MbtiOptions = @entity.MbtiOptions::default(),
) -> String raise {
  Diagram::Mbti(@parser.parse_mbti_body(source, standalone_alias~, options~)).render_svg(
    measurer~,
    graphviz_context~,
    color_scheme~,
  )
}

///|
/// Render a bare MBTI interface for a host that handles member toggles.
/// See `Document::render_embedded_svg` for the host contract.
pub fn render_mbti_embedded_svg(
  source : String,
  measurer~ : @metrics.Measurer,
  graphviz_context~ : @graphviz_text.Context,
  member_states~ : Map[String, @entity.ClassMemberState],
  standalone_alias~ : Bool = false,
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
  options~ : @entity.MbtiOptions = @entity.MbtiOptions::default(),
  render_options~ : @entity.MbtiRenderOptions = @entity.MbtiRenderOptions::default(),
) -> String raise {
  let document : Document = {
    diagram: Mbti(@parser.parse_mbti_body(source, standalone_alias~, options~)),
  }
  document.render_embedded_svg(
    measurer~,
    graphviz_context~,
    member_states~,
    color_scheme~,
    mbti_render_options=render_options,
  )
}
