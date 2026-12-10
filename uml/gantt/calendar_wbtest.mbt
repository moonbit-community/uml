///|
test "Gantt working weeks skip closures and dependencies start on open days" {
  let diagram = parse([
    "Project starts 2026-05-04", "saturday are closed", "sunday are closed", "[Build] as [B] lasts 1 week",
    "[Verify] starts at [B]'s end and lasts 1 day", "[Done] happens at [Verify]'s end",
  ])
  let build = diagram.tasks[0]
  let verify = diagram.tasks[1]
  let milestone = diagram.tasks[2]
  assert_eq(build.work, [(build.start(), build.end)])
  assert_false(diagram.calendar.is_open(build.end))
  assert_true(verify.start() > build.end)
  assert_true(diagram.calendar.is_open(verify.start()))
  assert_true(diagram.calendar.runs(build.end, verify.start(), true).is_empty())
  assert_eq(verify.dependency, Some((0, true)))
  assert_eq(milestone.start(), verify.end - 1)
}

///|
test "Gantt dates override weekdays and closed intervals split an effort" {
  let diagram = parse([
    "Project starts 2026-05-08", "saturday are closed", "sunday are closed", "saturday are open",
    "saturday are closed", "2026-05-09 is opened", "2026-05-11 to 2026-05-13 are closed",
    "2026-05-13 is open", "[Build] lasts 3 days",
  ])
  let task = diagram.tasks[0]
  assert_eq(diagram.day_label(task.start()), "May 8")
  assert_eq(diagram.day_label(task.work[0].1 - 1), "May 9")
  assert_eq(diagram.day_label(task.work.last().unwrap().0), "May 13")
  assert_true(
    diagram.calendar.runs(task.work[0].1, task.work[1].0, true).is_empty(),
  )
  let context = @style.RenderContext::new(
    @heuristic.measurer(),
    graphviz_context=@graphviz_heuristic.context(),
  )
  let svg = diagram.render_svg(context)
  assert_true(svg.contains("gantt-task-pause"))
  assert_true(
    svg.contains(
      "class=\"gantt-closed-days\" data-start=\"May 10\" data-end=\"May 12\"",
    ),
  )
}

///|
test "Gantt back-schedules a working duration from a fixed end" {
  let diagram = parse([
    "Project starts 2026-05-08", "saturday are closed", "sunday are closed", "[Build] lasts 2 days and ends on 2026-05-11",
  ])
  let task = diagram.tasks[0]
  assert_eq(task.start(), diagram.origin)
  assert_eq(diagram.day_label(task.end - 1), "May 11")
  assert_true(task.work.iter().all(run => diagram.calendar.is_open(run.0)))
}

///|
test "Gantt task-specific calendar exceptions do not reopen the project" {
  let diagram = parse([
    "Project starts 2026-05-08", "saturday are closed", "sunday are closed", "saturday are open for [B]",
    "2026-05-11 is closed for [Volunteer]", "[General] lasts 2 days", "[Saturday shift] as [B] lasts 2 days",
    "[Volunteer] lasts 2 days",
  ])
  let general = diagram.tasks[0]
  let shift = diagram.tasks[1]
  let saturday = shift.end - 1
  assert_false(diagram.calendar.is_open(saturday))
  assert_true(shift.end < general.end)
  assert_eq(diagram.day_label(saturday), "May 9")
  let volunteer = diagram.tasks[2]
  let monday = general.end - 1
  assert_true(diagram.calendar.is_open(monday))
  assert_true(volunteer.end > general.end)
  assert_false(
    volunteer.work.iter().any(run => run.0 <= monday && monday < run.1),
  )
}
