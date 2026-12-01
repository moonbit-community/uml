///|
test "Chart renders grouped bars, line segments, grid and an explicit legend" {
  let source =
    #|@startchart
    #|legend right
    #|h-axis [One, Two, Three] grid
    #|bar "Plan & target" [8, , 4] #3366CC
    #|bar "Actual" [0, 2, 3] #DC3912
    #|line "Trend" [1, , 2] connect
    #|@endchart
  let document = @api.parse(source)
  assert_true(document.kind() is @api.Chart)
  let svg = render_text_tool(document)
  for
    token in [
      "chart-axis", "chart-grid", "chart-line", "chart-bar", "chart-legend", "Plan &amp; target",
    ] {
    assert_true(svg.contains(token))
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
test "Chart reports bad data on the original source line" {
  let prefix = "preamble\n@startchart\nh-axis [One]\n"
  try @api.parse(prefix + "bar [NaN]\n@endchart") catch {
    @tokenizer.SyntaxError(line, _) =>
      assert_eq(line, prefix.split("\n").count())
    error => raise error
  } noraise {
    _ => fail("expected a non-finite chart value diagnostic")
  }
}
