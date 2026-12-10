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
test "Chen parses simple subclasses, specialization groups and unions" {
  let diagram = parse([
    "entity \"Person\" as P {}", "entity Staff {}", "entity Student {}", "entity Member {}",
    "entity Department {}", "Staff -<- P", "P =>= d { Staff, Student } #lime;line:green",
    "Staff ->- o { Student, Member }", "Member ->- U { P, Department }",
  ])
  let simple = diagram.links[0]
  assert_eq(diagram.items[simple.source].name, "Staff")
  assert_eq(diagram.items[simple.target].name, "P")
  assert_true(simple.middle is Some(Subset))
  assert_false(simple.total)
  let centers = diagram.items.filter(item => item.kind is Specialization)
  assert_eq(centers.map(item => item.label), ["d", "o", "U"])
  let links = diagram.links
  let disjoint = links[1]
  assert_true(disjoint.total)
  assert_true(disjoint.middle is None)
  assert_eq(diagram.items[disjoint.target].label, "d")
  assert_eq(diagram.items[disjoint.target].colors.fill, Some("lime"))
  assert_true(links[2].middle is Some(Superset))
  assert_true(links[3].middle is Some(Superset))
  let overlap = links[4]
  assert_false(overlap.total)
  assert_eq(diagram.items[overlap.target].label, "o")
  let union = links[7]
  assert_true(union.middle is Some(Superset))
  assert_eq(diagram.items[union.target].label, "U")
  assert_eq(diagram.items[links[8].target].name, "P")
  assert_eq(diagram.items[links[9].target].name, "Department")
  assert_true(links[8].middle is None && links[9].middle is None)
}

///|
test "Chen SVG draws group circles and oriented subset and superset marks" {
  let diagram = parse([
    "left to right direction", "entity P {}", "entity A {}", "entity B {}", "entity U {}",
    "A -<- P", "P ->- d { A, B }", "U ->- U { A, B }",
  ])
  let context = @style.RenderContext::new(
    @heuristic.measurer(),
    graphviz_context=@graphviz_heuristic.context(),
  )
  let svg = diagram.render_svg(context)
  for
    token in [
      "class=\"chen-specialization\"", "class=\"chen-subset\"", "class=\"chen-superset\"",
      ">d</text>",
    ] {
    assert_true(svg.contains(token))
  }
}

///|
test "Chen rejects invalid attribute scopes, associations and specializations" {
  for
    source in [
      ["Name"],
      ["entity A {", "}", "A -1- Unknown"],
      ["entity A {}", "A ->- Unknown"],
      ["entity A {}", "entity B {}", "A ->- d { B, }"],
      ["entity A {}", "entity B {}", "A -<- U { B }"],
    ] {
    try parse(source) catch {
      @tokenizer.SyntaxError(line, _) => assert_eq(line, source.length())
    } noraise {
      _ => fail("expected a Chen parse diagnostic")
    }
  }
}
