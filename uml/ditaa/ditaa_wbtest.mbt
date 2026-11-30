///|
test "ditaa separates shared walls and keeps two faces" {
  let diagram = parse(
    ["+--------+--------+", "|  Left  | Right  |", "+--------+--------+"],
    "",
  )
  @test.assert_eq(diagram.faces.length(), 2)
  assert_true(diagram.connectors.is_empty())
  for face in diagram.faces {
    @test.assert_eq(face.sides.filter(side => side.shared).length(), 1)
    let (separated, _) = box_path(diagram.grid, face, diagram.options)
    let (joined, _) = box_path(
      diagram.grid,
      face,
      parse_options("--no-separation"),
    )
    assert_true(separated != joined)
  }
}

///|
test "ditaa keeps internal connectors out of closed contours" {
  let diagram = parse(
    [
      "+-----------------------+", "| cGRE                  |", "+------+--------+       |",
      "|      | cBLU   |       |", "|      | Inner  |       |", "|      +--------+       |",
      "| Outer                 |", "+-----------------------+",
    ],
    "",
  )
  @test.assert_eq(diagram.faces.length(), 2)
  @test.assert_eq(diagram.connectors.length(), 1)
  assert_true(diagram.faces.iter().all(face => face.sides.length() == 4))
  @test.assert_eq(diagram.labels.map(label => (label.text, label.dark_fill)), [
    ("Inner", true),
    ("Outer", false),
  ])
}

///|
test "ditaa paints native shapes dashed connectors arrows and escaped labels" {
  let diagram = parse(
    [
      "  /----------\\", "  | {s} cBLU |", "  |   A&B    +==*==>", "  \\----------/",
    ],
    "(-T,-S,scale=1.5)",
  )
  @test.assert_eq(diagram.faces.length(), 1)
  @test.assert_eq(diagram.connectors.length(), 1)
  assert_true(diagram.connectors[0].dashed)
  let svg = diagram.render_svg(color_scheme=@style.ColorScheme::default())
  assert_true(svg.contains("data-shape=\"storage\""))
  assert_true(svg.contains("ditaa-shape-detail"))
  assert_true(svg.contains("ditaa-connector"))
  assert_true(svg.contains("stroke-dasharray"))
  assert_true(svg.contains("<polygon class=\"ditaa-arrow\""))
  assert_true(svg.contains("<circle class=\"ditaa-point\""))
  assert_true(svg.contains("A&amp;B</text>"))
  assert_false(svg.contains("<image"))
  assert_false(svg.contains("ditaa-background"))
  assert_false(svg.contains("ditaa-shadows"))
  let unscaled = { ..diagram, options: parse_options("-T -S"), }
  assert_true(
    svg != unscaled.render_svg(color_scheme=@style.ColorScheme::default()),
  )
}

///|
test "ditaa renders a rounded connector elbow at slash corners" {
  let diagram = parse(["--\\", "  |", "  v"], "")
  assert_true(diagram.faces.is_empty())
  @test.assert_eq(diagram.connectors.length(), 1)
  assert_true(
    connector_path(diagram.grid, diagram.connectors[0], false).contains(" Q"),
  )
  let end = diagram.connectors[0].cells.last().unwrap()
  @test.assert_eq(diagram.grid.arrow(end), Some(SOUTH))
}

///|
test "ditaa keeps labels on connectors" {
  let diagram = parse(["---A--->"], "")
  @test.assert_eq(diagram.connectors.length(), 1)
  @test.assert_eq(diagram.labels.map(label => label.text), ["A"])
}

///|
test "ditaa preserves a themed transparent canvas" {
  let diagram = parse(["A"], "")
  let themed = diagram.render_svg(
    color_scheme=@style.ColorScheme::ColorScheme(
      "var(--uml-text)",
      "var(--uml-line)",
      canvas="transparent",
    ),
  )
  assert_true(themed.contains("fill=\"transparent\""))
  assert_true(themed.contains("fill=\"var(--uml-text)\""))
  let standalone = diagram.render_svg(
    color_scheme=@style.ColorScheme::default(),
  )
  assert_true(standalone.contains("fill=\"\{WHITE}\""))
}
