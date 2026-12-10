///|
test "Gantt schedules finish-to-start dependencies and marks the last included day" {
  let diagram = parse([
    "Project starts the 27th of April 2026", "[Build] as [build] lasts 4 days", "[Test] starts at [build]'s end and lasts 2 days",
    "then [Release] lasts 1 day", "[Launch] happens at [Release]'s end",
  ])
  assert_true(diagram.dated)
  let build = diagram.tasks[0]
  let check = diagram.tasks[1]
  let release = diagram.tasks[2]
  let launch = diagram.tasks[3]
  assert_eq(build.start(), diagram.origin)
  assert_eq(check.start(), build.end)
  assert_eq(release.start(), check.end)
  assert_eq(launch.end, release.end)
  assert_true(launch.milestone)
  assert_eq(diagram.day_label(build.end), "May 1")
}

///|
test "Gantt supports explicit dates and treats ends as inclusive" {
  let diagram = parse([
    "Project starts 2024-02-28", "[Leap day] starts 2024-02-29 and ends on 2024-02-29",
    "[Next day] lasts 1 day", "[Leap day]->[Next day]",
  ])
  let leap = diagram.tasks[0]
  let next = diagram.tasks[1]
  assert_eq(diagram.day_label(leap.start()), diagram.day_label(leap.end - 1))
  assert_eq(diagram.day_label(leap.start()), "Feb 29")
  assert_eq(next.start(), leap.end)
  assert_eq(diagram.day_label(next.start()), "Mar 1")
}

///|
test "Gantt validates dates, dependency loops and reversed calendar ranges" {
  for
    source in [
      ["Project starts 2100-02-29"],
      ["[A] starts at [B]'s end", "[B] starts at [A]'s end"],
      ["2026-05-12 to 2026-05-11 are closed"],
    ] {
    try parse(source) catch {
      @tokenizer.SyntaxError(_, _) => ()
    } noraise {
      _ => fail("expected a Gantt syntax diagnostic")
    }
  }
}

///|
test "Gantt draws a daily timeline and escapes dependency labels" {
  let diagram = parse([
    "[Build & test] lasts 1 day", "then [Ship] lasts 2 days", "hide footbox",
  ])
  let context = @style.RenderContext::new(
    @heuristic.measurer(),
    graphviz_context=@graphviz_heuristic.context(),
  )
  let svg = diagram.render_svg(context)
  for
    token in [
      "gantt-ruler", "gantt-task", "gantt-dependency", "data-from=\"Build &amp; test\"",
    ] {
    assert_true(svg.contains(token))
  }
  assert_false(svg.contains("gantt-footer"))
}
