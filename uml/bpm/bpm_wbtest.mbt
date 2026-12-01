///|
fn action_row(diagram : BpmDiagram, label : String) -> Int32? {
  for index, row in diagram.rows {
    for _, cell in row {
      if cell.node is Some(Action(value)) && value == label {
        return Some(index)
      }
    }
  }
  None
}

///|
test "BPM sequences actions on the implicit start lane" {
  let diagram = parse([":Receive request;", ":Send response;"])
  let root = diagram.rows[0][0]
  assert_true(root.node is Some(Start))
  assert_true((root.ports & EAST) != 0)
  assert_eq(
    action_row(diagram, "Receive request"),
    action_row(diagram, "Send response"),
  )
  assert_true(
    diagram.rows
    .iter()
    .flat_map(row => row.values())
    .any(cell => {
      cell.node is Some(Action("Send response")) && cell.ports == WEST
    }),
  )
}

///|
test "BPM branched syntax and named gateway commands have the same topology" {
  let automatic = parse([
    ":Receive request;", "new branch", ":Approve;", "else", ":Reject;", "end branch",
    ":Notify & archive;",
  ])
  let manual = parse([
    ":Receive request;", "decision:<+>", ":Approve;", "join<+>", "resume decision",
    ":Reject;", "goto join", ":Notify & archive;",
  ])
  assert_eq(
    action_row(automatic, "Approve"),
    action_row(automatic, "Notify & archive"),
  )
  assert_true(
    action_row(automatic, "Approve") != action_row(automatic, "Reject"),
  )
  for port in [EAST | SOUTH, WEST | SOUTH] {
    assert_true(
      automatic.rows
      .iter()
      .flat_map(row => row.values())
      .any(cell => cell.node is Some(Gateway) && (cell.ports & port) == port),
    )
  }
  let context = @style.RenderContext::new(
    @heuristic.measurer(),
    graphviz_context=@graphviz_heuristic.context(),
  )
  let svg = automatic.render_svg(context)
  assert_eq(svg, manual.render_svg(context))
  for
    marker in [
      "bpm-start", "bpm-action", "bpm-gateway", "bpm-grid", "bpm-connector", "Notify &amp; archive",
    ] {
    assert_true(svg.contains(marker))
  }
}

///|
test "BPM rejects unknown gateways and incomplete branches" {
  for
    source in [
      [":Begin;", "goto missing"],
      ["new branch", "end branch"],
      ["else"],
    ] {
    try parse(source) catch {
      @tokenizer.SyntaxError(line, _) => assert_eq(line, source.length())
    } noraise {
      _ => fail("expected a BPM syntax diagnostic")
    }
  }
}
