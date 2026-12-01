///|
fn test_context() -> @style.RenderContext {
  @style.RenderContext::new(
    @heuristic.measurer(),
    graphviz_context=@graphviz_heuristic.context(),
  )
}

///|
test "Salt keeps title, nested cells, line breaks and spans separate" {
  let diagram = parse([
    "{^ \"Settings\"", "Name | {# Key | Value }", "Label | *", ". | End", "}",
  ])
  let root = diagram.root
  assert_true(root.frame is Titled)
  assert_eq(root.title, "Settings")
  assert_true(root.rows[0][1].widget is Nested(_))
  assert_eq(
    root.rows.map(row => row.fold(init=0, (n, cell) => n + cell.span)),
    [2, 2, 2],
  )
  assert_true(root.rows[2][0].widget is Spacer)
  let body = @metrics.FontMetrics::from_defaults(test_context().measurer)
  let layout = measure_grid(root, { body, title: body.with_size(10), })
  for cell in layout.cells {
    assert_true(
      layout.cols[cell.column + cell.span] - layout.cols[cell.column] >=
      cell.element.size.width,
    )
    assert_true(
      layout.rows[cell.row + 1] - layout.rows[cell.row] >=
      cell.element.size.height,
    )
  }
}

///|
test "Salt escapes labels and paints widgets and open lists over later rows" {
  let diagram = parse([
    "{#", "[Save <settings>] | \"value\"", "[X] Enabled | () Disabled", "^Theme^System^Dark^ | Ratio 3\\|4",
    "After \\{Label\\} | --", "}",
  ])
  let svg = diagram.render_svg(test_context())
  for
    token in [
      "salt-button", "salt-field", "salt-checkbox", "salt-radio", "salt-selection",
      "salt-frame", "salt-grid-row", "salt-grid-column", "salt-separator", "salt-droplist",
      "Save &lt;settings&gt;", "Ratio 3|4", "After {Label}",
    ] {
    assert_true(svg.contains(token))
  }
  let popup = svg.split("salt-droplist-popup").to_array()
  assert_true(popup[0].contains("After {Label}"))
  assert_true(popup[1].contains("System"))
}

///|
test "Salt reports an unmatched nested brace at the opening line" {
  let source = ["", "{", "{#", "Field | [OK]"]
  try parse(source) catch {
    @tokenizer.SyntaxError(line, _) => assert_eq(source[line - 1], "{#")
  } noraise {
    _ => fail("expected an unclosed grid diagnostic")
  }
}
