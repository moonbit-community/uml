///|
test "Flow uses the previous tile and keeps it current after a return link" {
  let diagram = parse([
    "request \"Request\"", "validate \"Validate\"", "e persist \"Persist\"", "n respond \"Respond\"",
    "w request", "e audit \"Audit\"",
  ])
  let response = diagram.tiles[3].point
  assert_true(diagram.tiles[0].point.step(South) == diagram.tiles[1].point)
  assert_true(diagram.tiles[2].point.step(North) == response)
  assert_eq(diagram.links.map(link => (link.source, link.target)), [
    (0, 1),
    (1, 2),
    (2, 3),
    (3, 0),
    (3, 4),
  ])
  assert_true(response.step(East) == diagram.tiles[4].point)
}

///|
test "Flow clears an occupied slot by shifting the east quadrant" {
  let diagram = parse(["a \"A\"", "e b \"B\"", "w c \"C\""])
  let points = diagram.tiles.map(tile => tile.point)
  assert_true(points[2].step(East) == points[0])
  assert_true(points[0].step(East) == points[1])
  assert_true(diagram.links.last().unwrap().direction is West)
}

///|
test "Flow rejects unknown targets, misplaced links and missing label whitespace" {
  for
    source in [
      ["a \"A\"", "missing"],
      ["a \"A\"", "b \"B\"", "e a"],
      ["a\"A\""],
    ] {
    try parse(source) catch {
      @tokenizer.SyntaxError(line, _) => assert_eq(line, source.length())
    } noraise {
      _ => fail("expected a flow diagnostic")
    }
  }
}
