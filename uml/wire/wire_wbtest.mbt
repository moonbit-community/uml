///|
test "Wire nests components and starts new columns after existing content" {
  let diagram = parse([
    "* Outer", "    * Child [40x30]", "    * Sibling [40x20]", "----", "* Other [60x70]",
  ])
  let positions = diagram.placements(TEXT_SIZE.to_double())
  let outer = positions[1]
  let child = positions[2]
  let sibling = positions[3]
  let other = positions[4]
  assert_eq(diagram.components[2].path, "Outer.Child")
  assert_eq(diagram.components[3].path, "Outer.Sibling")
  assert_eq(child.parent, sibling.parent)
  assert_true(child.point.x > outer.point.x && child.point.y > outer.point.y)
  assert_true(sibling.point.y > child.point.y + child.height)
  assert_true(outer.point.y + outer.height > sibling.point.y + sibling.height)
  assert_true(other.point.x > outer.point.x + outer.width)
  assert_eq(other.point.y, outer.point.y)
}

///|
test "Wire resolves qualified ports and separates horizontal and vertical sequences" {
  let diagram = parse([
    "* Outer", "    * Source [60x50]", "----", "* Target [40x50]", "* Lower [40x60]",
    "Outer.Source(100%,50%) -> Target : first", "Outer.Source => Target : next",
    "Outer.Source --> Lower",
  ])
  let rows = diagram.placements(TEXT_SIZE.to_double())
  let connections = diagram.connections(rows)
  let source = rows[2]
  let (first, next, vertical) = (connections[0], connections[1], connections[2])
  assert_eq(first.start.x, source.point.x + source.width)
  assert_true(
    first.start.y > source.point.y &&
    first.start.y < source.point.y + source.height,
  )
  assert_eq(next.start.x, first.start.x)
  assert_true(next.start.y > first.start.y)
  assert_true(next.link.bus && vertical.link.vertical)
  assert_eq(vertical.start.y, source.point.y + source.height)
}

///|
test "Wire goto clears deferred height and move preserves cursor progression" {
  let diagram = parse([
    "* First", "goto(200,20)", "* Adjacent", "move(25,0)", "* Shifted",
  ])
  let rows = diagram.placements(TEXT_SIZE.to_double())
  assert_true(rows[2].point.x > rows[1].point.x + rows[1].width)
  assert_true(rows[2].point.y < rows[1].point.y + rows[1].height)
  assert_true(rows[3].point.x > rows[2].point.x)
  assert_true(rows[3].point.y > rows[2].point.y + rows[2].height)
}

///|
test "Wire reports source-relative placement and missing-link diagnostics" {
  for
    source in [
      ["    * Orphan"],
      ["* Existing", "Existing -> Missing"],
      ["* Existing", "* Existing"],
      ["* Existing", "spot Existing(50%,bad)"],
    ] {
    try parse(source) catch {
      @tokenizer.SyntaxError(line, _) => assert_eq(line, source.length())
    } noraise {
      _ => fail("expected a Wire diagnostic")
    }
  }
}

///|
test "Wire paints nested components, source spots, directed links and escaped text" {
  let diagram = parse([
    "* Device", "    * A_port", "----", "* Receiver", "print(\"Status <ready>\")",
    "Device.A_port(100%,50%) <=> Receiver : A & B", "spot Device.A_port(100%,50%)",
  ])
  let context = @style.RenderContext::new(
    @heuristic.measurer(),
    graphviz_context=@graphviz_heuristic.context(),
  )
  let svg = diagram.render_svg(context)
  for
    marker in [
      "data-component=\"Device.A_port\"", "data-from=\"Device.A_port\"", "data-to=\"Receiver\"",
      "class=\"wire-bus\"", "class=\"wire-spot\"", "A port", "A &amp; B", "Status &lt;ready&gt;",
    ] {
    assert_true(svg.contains(marker))
  }
}
