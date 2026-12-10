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
  let range = chart.axis_range(chart.plot_data())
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
  assert_true(chart.primary.grid)
  let range = chart.axis_range(chart.plot_data())
  assert_eq(range.low, chart.primary.range.unwrap().low)
  assert_eq(range.high, chart.primary.range.unwrap().high)
  for command in ["v-axis 3 --> 3", "bar [nonsense]", "line [1, 2] interpolate"] {
    try parse([command]) catch {
      @tokenizer.SyntaxError(_, _) => ()
    } noraise {
      _ => fail("expected a chart syntax diagnostic")
    }
  }
}

///|
test "Chart stacks positive and negative bars independently" {
  let chart = parse([
    "stackMode stacked", "bar [100]", "bar [-12]", "bar [40]", "bar [-20]", "bar [0]",
  ])
  let spans = bar_bands(chart.series, 0, chart.stacked).map(span => {
    span.unwrap()
  })
  let zero = spans[0].base
  assert_eq(spans[1].base, zero)
  assert_eq(spans[2].base, Some(spans[0].top))
  assert_eq(spans[3].base, Some(spans[1].top))
  assert_true(spans[2].top > spans[0].top && spans[3].top < spans[1].top)
  assert_eq(spans[4].base, Some(spans[4].top))
  let range = chart.axis_range(chart.plot_data())
  assert_eq(range.high, spans[2].top)
  assert_eq(range.low, spans[3].top)
}

///|
test "Chart area bands use previous totals and keep secondary baselines separate" {
  let chart = parse([
    "y2-axis", "area [10, , 20]", "area [30, 50] y2", "area [15, 25, 35]",
  ])
  let bands = chart.area_bands(chart.category_names().length())
  assert_eq(bands[0].1[0].unwrap().base, None)
  assert_eq(bands[1].1[0].unwrap().base, None)
  assert_eq(bands[2].1[0].unwrap().base, Some(bands[0].1[0].unwrap().top))
  assert_eq(bands[2].1[1].unwrap().base, None)
  assert_true(bands[2].1[2].unwrap().top > bands[0].1[2].unwrap().top)
}

///|
test "Chart scatter projects numeric horizontal positions and rejects mixed notation" {
  let chart = parse(["scatter <<square>> \"Run\" [(7,2), (1,3), (5,4)] #3366CC"])
  let series = chart.series[0]
  let x = chart.horizontal_range().unwrap()
  let xs = series.x_values.unwrap()
  assert_true(series.marker is Square)
  assert_true(
    x.fraction(xs[1]) < x.fraction(xs[2]) &&
    x.fraction(xs[2]) < x.fraction(xs[0]),
  )
  for
    lines in [
      ["h-axis [A, B]", "scatter [(1,2)]"],
      ["h-axis 0 --> 2", "scatter [(3,2)]"],
      ["scatter [(1,2)]", "line [1, 2]"],
    ] {
    try parse(lines) catch {
      @tokenizer.SyntaxError(line, _) => assert_eq(line, lines.length())
    } noraise {
      _ => fail("expected a chart coordinate format diagnostic")
    }
  }
}

///|
fn chart_test_context() -> @style.RenderContext {
  @style.RenderContext::new(
    @heuristic.measurer(),
    graphviz_context=@graphviz_heuristic.context(),
  )
}

///|
test "Chart SVG closes areas and uses the requested scatter marker" {
  let chart = parse([
    "h-axis [Stage one, Stage two, Stage three]", "area \"A & B\" [20, 30, 40]",
    "scatter \"Observed\" [50, , 70] <<triangle>>", "legend bottom",
  ])
  let svg = chart.render_svg(chart_test_context())
  assert_true(svg.contains("<polygon class=\"chart-area\""))
  assert_true(svg.contains("<polyline class=\"chart-area-top\""))
  assert_true(svg.contains("<polygon class=\"chart-scatter\""))
  assert_true(svg.contains("chart-key-scatter"))
  assert_true(svg.contains("A &amp; B"))
  assert_false(svg.contains("Observed, Stage two"))
}

///|
test "Chart SVG includes the separate secondary axis chosen by a series" {
  let chart = parse([
    "v-axis \"Primary\" 0 --> 10", "y2-axis \"Secondary\" 0 --> 1000", "line [2, 8]",
    "line [200, 800] v2", "scatter [200, 800] y2",
  ])
  assert_false(chart.uses_secondary(chart.series[0]))
  assert_true(
    chart.uses_secondary(chart.series[1]) &&
    chart.uses_secondary(chart.series[2]),
  )
  let data = chart.plot_data()
  let primary = chart.axis_range(data)
  let secondary = chart.axis_range(data, secondary=true)
  assert_true(secondary.high > primary.high)
  assert_eq(
    primary.fraction(chart.series[0].values[0].unwrap()),
    secondary.fraction(chart.series[1].values[0].unwrap()),
  )
  let svg = chart.render_svg(chart_test_context())
  assert_true(svg.contains("chart-secondary-axis"))
  assert_true(svg.contains("Secondary"))
}
