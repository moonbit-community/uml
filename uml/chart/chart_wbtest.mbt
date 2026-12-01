///|
test "Chart preserves category positions across missing line values" {
  let base = [
    "h-axis [\"Build, test\", Review, Ship, Run]", "line [10, , 30, 40]",
  ]
  let diagram = parse(base)
  assert_eq(diagram.category_names(), ["Build, test", "Review", "Ship", "Run"])
  let segments = diagram.series[0].segments(diagram.category_names().length())
  assert_eq(segments.map(segment => (segment.0, segment.2)), [(2, 3)])
  let connected = parse([base[0], base[1] + " connect"])
  assert_eq(
    connected.series[0]
    .segments(connected.category_names().length())
    .map(segment => (segment.0, segment.2)),
    [(0, 2), (2, 3)],
  )
}

///|
test "Chart groups bars within categories and maps both signs around zero" {
  let chart = parse(["bar [-10, 20, 200]", "bar [30]"])
  let range = chart.axis_range()
  assert_eq(chart.category_names().length(), chart.series[0].values.length())
  let baseline = range.fraction(0.0)
  assert_true(range.low < 0.0 && range.high > DEFAULT_AXIS_HIGH)
  assert_true(
    range.fraction(-5.0) < baseline && range.fraction(20.0) > baseline,
  )
  let band = 1.0
  let (first, width) = bar_slot(band, 0, chart.series.length())
  let (second, _) = bar_slot(band, 1, chart.series.length())
  assert_true(first > 0.0 && first < second && second + width < band)
}

///|
test "Chart keeps explicit axis ranges and rejects invalid numbers" {
  let chart = parse(["y-axis \"Count\" -5 --> 30 grid", "bar [-10, 100]"])
  assert_true(chart.value_grid)
  let range = chart.axis_range()
  assert_eq(range.low, chart.range.unwrap().low)
  assert_eq(range.high, chart.range.unwrap().high)
  for command in ["v-axis 3 --> 3", "bar [nonsense]", "line [1, 2] interpolate"] {
    try parse([command]) catch {
      @tokenizer.SyntaxError(_, _) => ()
    } noraise {
      _ => fail("expected a chart syntax diagnostic")
    }
  }
}
