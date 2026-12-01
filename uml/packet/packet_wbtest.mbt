///|
test "Packet packs range widths, not unused bit indices" {
  let diagram = parse(["colwidth = 4", "3-4: A", "20-24: B", "* C [len=2]"])
  assert_eq(diagram.fields.last().unwrap().start, diagram.fields[1].end + 1)
  let rows = diagram.rows()
  assert_eq(rows.map(row => row.map(fragment => fragment.field.label)), [
    ["A", "B"],
    ["B", "C"],
    ["C"],
  ])
  for row in rows {
    assert_true(
      row.fold(init=0, (total, fragment) => total + fragment.bits) <=
      diagram.options.columns,
    )
  }
  for field in diagram.fields {
    let fragments = rows
      .iter()
      .flat_map(row => row.iter())
      .filter(fragment => fragment.field.line == field.line)
    assert_eq(
      fragments.fold(init=0, (total, fragment) => total + fragment.bits),
      field.width(),
    )
  }
}

///|
test "Packet RTL reverses each row and the ruler, not row order" {
  let body = ["colwidth=4", "scale_interval=2", "1-2: A", "3-4: B", "5: C"]
  let ltr = parse(body)
  let rtl = parse([..body, "scale_direction=rtl"])
  assert_eq(
    rtl.rows().map(row => row.map(fragment => fragment.field.label)),
    ltr.rows().map(row => row.map(fragment => fragment.field.label).rev()),
  )
  let width = ltr.options.columns
  let numbers = (options : Options) => {
    options.ruler(width).filter(tick => tick.numbered).map(tick => tick.bit)
  }
  assert_eq(numbers(rtl.options), numbers(ltr.options).rev())
}

///|
test "Packet same_height equalizes only within the row" {
  let body = ["colwidth=4", "0-1: A [height=3]", "2-3: B", "4: C"]
  let diagram = parse(body)
  let uniform = parse([..body, "same_height=true"])
  let varied = diagram.options.heights(diagram.rows()[0])
  let equalized = uniform.options.heights(uniform.rows()[0])
  assert_true(varied[0] > varied[1])
  assert_true(equalized.all(height => height == varied[0]))
  assert_eq(
    uniform.options.heights(uniform.rows()[1]),
    diagram.options.heights(diagram.rows()[1]),
  )
}

///|
test "Packet rejects oversized and reversed ranges before layout" {
  for
    source in [
      ["colwidth=1", "0-\{MAX_FRAGMENTS}: Too many"],
      ["colwidth=4", "4-1: Reversed"],
    ] {
    try parse(source) catch {
      @tokenizer.SyntaxError(line, _) => assert_eq(line, source.length())
    } noraise {
      _ => fail("expected a field diagnostic")
    }
  }
}

///|
test "Packet SVG repeats wrapped labels and escapes XML" {
  let diagram = parse(["colwidth=4", "0-5: A&B"])
  let context = @style.RenderContext::new(
    @heuristic.measurer(),
    graphviz_context=@graphviz_heuristic.context(),
  )
  let svg = diagram.render_svg(context)
  let count = diagram.rows().iter().flat_map(row => row.iter()).count()
  assert_eq(svg.split("class=\"packet-field\"").count() - 1, count)
  assert_eq(svg.split(">A&amp;B</text>").count() - 1, count)
}
