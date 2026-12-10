///|
test "Gantt renders scheduled tasks, dependencies and milestones in both APIs" {
  let source =
    #|@startgantt
    #|Project starts 2026-04-27
    #|[Build & test] as [build] lasts 2 days
    #|[Review] starts at [build]'s end and lasts 3 days
    #|[Launch] happens at [Review]'s end
    #|@endgantt
  let document = @api.parse(source)
  assert_true(document.kind() is @api.Gantt)
  let svg = render_text_tool(document)
  for
    marker in [
      "gantt-task", "gantt-ruler", "gantt-dependency", "gantt-milestone", "Build &amp; test",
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
test "Gantt keeps original source lines for date errors" {
  let prefix = "preamble\n@startgantt\n"
  try @api.parse(prefix + "Project starts 2026-02-30\n@endgantt") catch {
    @tokenizer.SyntaxError(line, _) =>
      assert_eq(line, prefix.split("\n").count())
    error => raise error
  } noraise {
    _ => fail("expected an impossible date diagnostic")
  }
}

///|
test "Project markers are an alias for Gantt and close the marked block" {
  let body = "Project starts 2026-04-27\n[Build] lasts 2 days"
  let gantt = @api.parse("@startgantt\n" + body + "\n@endgantt")
  let project = @api.parse(
    "preamble\n  @STARTPROJECT\r\n" +
    body +
    "\n@ENDPROJECT\r\nnot part of the chart",
  )
  assert_true(project.kind() is @api.Gantt)
  assert_eq(render_text_tool(project), render_text_tool(gantt))
}
