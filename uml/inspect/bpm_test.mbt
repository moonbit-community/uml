///|
test "BPM routes branch grids through both SVG APIs" {
  let source = "@startbpm\n:Request & review;\nnew branch\n:Approve;\nelse\n:Reject;\nend branch\n:Reply;\n@endbpm"
  let document = @api.parse(source)
  assert_true(document.kind() is @api.Bpm)
  let svg = render_text_tool(document)
  for
    marker in [
      "bpm-start", "bpm-action", "bpm-connector", "Request &amp; review", "Reject",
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

///|
test "BPM reports an unmatched branch instruction on the original line" {
  let prefix = "preamble\n@startbpm\n:Start;\n"
  try @api.parse(prefix + "end branch\n@endbpm") catch {
    @tokenizer.SyntaxError(line, _) =>
      assert_eq(line, prefix.split("\n").count())
    error => raise error
  } noraise {
    _ => fail("expected an unmatched branch diagnostic")
  }
}
