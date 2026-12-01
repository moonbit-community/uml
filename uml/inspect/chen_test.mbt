///|
test "Chen routes entity and relationship diagrams through both SVG APIs" {
  let source =
    #|@startchen
    #|entity "Student & visitor" as STUDENT {
    #|  Number <<key>>
    #|}
    #|relationship Enrolls {
    #|  Term
    #|}
    #|Enrolls -N- STUDENT
    #|@endchen
  let document = @api.parse(source)
  assert_true(document.kind() is @api.Chen)
  let svg = render_text_tool(document)
  for
    marker in [
      "chen-entity", "chen-relationship", "chen-attribute", "chen-cardinality", "Student &amp; visitor",
    ] {
    assert_true(svg.contains(marker))
  }
  assert_eq(
    svg,
    @api.render_embedded_svg(
      source,
      measurer=text_measurer,
      graphviz_context~,
      member_states=Map([]),
    ),
  )
}
