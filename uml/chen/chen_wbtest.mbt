///|
test "Chen connects aliased declarations and attributes to their lexical owners" {
  let diagram = parse([
    "entity \"Student\" as STUDENT {", "\"Registration number\" as Number <<key>>",
    "Name {", "Given", "}", "}", "entity COURSE {", "Number", "}", "relationship \"enrolls in\" as ENROLLMENT {",
    "Term", "}", "ENROLLMENT -N- STUDENT", "ENROLLMENT =(1, M)= COURSE",
  ])
  let diagram_edges = diagram.links.map(link => {
    (
      diagram.items[link.source].name,
      diagram.items[link.target].name,
      link.label,
    )
  })
  assert_eq(diagram_edges, [
    ("Number", "STUDENT", None),
    ("Name", "STUDENT", None),
    ("Given", "Name", None),
    ("Number", "COURSE", None),
    ("Term", "ENROLLMENT", None),
    ("ENROLLMENT", "STUDENT", Some("N")),
    ("ENROLLMENT", "COURSE", Some("(1, M)")),
  ])
  assert_eq(diagram.items[0].label, "Student")
  assert_true(diagram.items[1].decorations.contains("<<key>>"))
  assert_true(diagram.links.last().unwrap().total)
}

///|
test "Chen SVG shows entity, relationship, attribute, and cardinality shapes" {
  let diagram = parse([
    "left to right direction", "entity \"A & B\" as A <<weak>> {", "ID <<key>>",
    "Score <<derived>>", "}", "relationship R <<identifying>> {", "Label <<multi>>",
    "}", "R -1- A",
  ])
  assert_true(diagram.left_to_right)
  let context = @style.RenderContext::new(
    @heuristic.measurer(),
    graphviz_context=@graphviz_heuristic.context(),
  )
  let svg = diagram.render_svg(context)
  for
    token in [
      "class=\"chen-entity\"", "class=\"chen-relationship\"", "class=\"chen-attribute\"",
      "class=\"chen-link\"", "class=\"chen-cardinality\"", "A &amp; B", "<polygon",
      "<ellipse", "text-decoration=\"underline\"", "stroke-dasharray=\"10 10\"",
    ] {
    assert_true(svg.contains(token))
  }
}

///|
test "Chen rejects invalid attribute scopes and unknown associations" {
  for source in [["Name"], ["entity A {", "}", "A -1- Unknown"]] {
    try parse(source) catch {
      @tokenizer.SyntaxError(line, _) => assert_eq(line, source.length())
    } noraise {
      _ => fail("expected a Chen parse diagnostic")
    }
  }
}
