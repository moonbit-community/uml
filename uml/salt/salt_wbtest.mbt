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
  guard diagram.root is Nested(root) else { fail("expected a root grid") }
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

///|
test "Salt menu popups retain separators and paint over the following controls" {
  let diagram = parse([
    "{", "{* File | Tools", "File | New project | - | Export & save", "}", "[After]",
    "}",
  ])
  guard diagram.root is Nested(root) && root.rows[0][0].widget is Menu(items) else {
    fail("expected a menu in the root grid")
  }
  assert_eq(items.map(item => item.label), ["File", "Tools"])
  assert_eq(items[0].entries, ["New project", "-", "Export & save"])
  assert_true(items[1].entries.is_empty())
  let svg = diagram.render_svg(test_context())
  assert_true(svg.contains("salt-menu-item\" data-selected=\"true"))
  let layers = svg.split("salt-menu-popup").to_array()
  assert_true(layers[0].contains("After"))
  assert_true(layers[1].contains("salt-menu-separator"))
  assert_true(layers[1].contains("Export &amp; save"))
}

///|
test "Salt tabs follow row breaks and emphasize the marked selection" {
  let horizontal = parse(["{/ <b>General | Display }"])
  let vertical = parse(["{/", "**General**", "Display", "}"])
  guard horizontal.root is Tabs(labels, false) &&
    vertical.root is Tabs(other, true) else {
    fail("expected distinct row and column tab bars")
  }
  assert_eq(labels.map(navigation_label), other.map(navigation_label))
  let row = horizontal.render_svg(test_context())
  let column = vertical.render_svg(test_context())
  for svg in [row, column] {
    assert_true(svg.contains("salt-tab\" data-selected=\"true"))
    assert_true(svg.contains("font-weight=\"700\""))
    assert_false(svg.contains("&lt;b&gt;"))
  }
  assert_true(row.contains("data-orientation=\"horizontal\""))
  assert_true(column.contains("data-orientation=\"vertical\""))
}

///|
test "Salt root tree tables retain nested widgets, sibling paths and tall rows" {
  let diagram = parse([
    "{T#", "Folders | Status", "+ Project | {", "(X) Ready", "() Queued", "}", "++ Sources | [Open]",
    "+ Archive | Empty", "}",
  ])
  guard diagram.root is Tree(table) else { fail("expected a root tree table") }
  assert_true(table.frame is Full)
  assert_eq(table.rows.map(row => row.label), [
    "Folders", "Project", "Sources", "Archive",
  ])
  assert_true(table.rows[1].cells[0] is Nested(_))
  let body = @metrics.FontMetrics::from_defaults(test_context().measurer)
  let layout = measure_tree(table, { body, title: body.with_size(10), })
  assert_eq(layout.rows.map(row => row.parent), [
    None,
    Some(0),
    Some(1),
    Some(0),
  ])
  assert_true(layout.rows[1].height > layout.rows[0].height)
  assert_true(layout.rows[2].inset > layout.rows[1].inset)
  assert_eq(layout.rows[3].inset, layout.rows[1].inset)
  let svg = diagram.render_svg(test_context())
  for
    token in [
      "salt-tree-table", "salt-tree-rule", "salt-tree-guide", "salt-tree-node", "salt-radio",
      "salt-button", "Archive",
    ] {
    assert_true(svg.contains(token))
  }
}
