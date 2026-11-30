///|
fn parent_names(diagram : GitDiagram, commit : Commit) -> Array[String] {
  commit.parents.map(index => diagram.commits[index].name)
}

///|
test "Git lanes recover both sides of a merge and their common ancestor" {
  let diagram = parse([
    "*   merge (HEAD -> main, tag: stable) Message with * and |", "|\\", "* | main",
    "| * topic (topic)", "| * side", "|/", "* base",
  ])
  assert_eq(diagram.commits.map(commit => commit.name), [
    "merge", "main", "topic", "side", "base",
  ])
  assert_eq(diagram.commits.map(commit => parent_names(diagram, commit)), [
    ["main", "topic"],
    ["base"],
    ["side"],
    ["base"],
    [],
  ])
  assert_eq(diagram.commits[0].refs, Some("HEAD -> main, tag: stable"))
  assert_eq(diagram.commits[2].refs, Some("topic"))
}

///|
test "Git octopus dots open independent parent lanes" {
  let diagram = parse([
    "*-. octopus", "|\\ \\", "| | * third", "| * second", "* first",
  ])
  assert_eq(parent_names(diagram, diagram.commits[0]), [
    "first", "second", "third",
  ])
}

///|
test "Git groups only interior commits in a linear chain" {
  let diagram = parse([
    "* tip (main)", "* newest", "* middle", "* oldest", "* root",
  ])
  let blocks = diagram.blocks()
  assert_eq(blocks.map(block => block.labels), [
    ["tip"],
    ["newest", "middle", "oldest"],
    ["root"],
  ])
  assert_eq(
    blocks.map(block => block.parents.map(parent => blocks[parent].labels[0])),
    [["newest"], ["root"], []],
  )
  assert_eq(blocks[0].refs, Some("main"))
}

///|
test "Git annotations keep commits separate within a linear chain" {
  let diagram = parse([
    "* tip", "* newest", "* marked (topic)", "* oldest", "* root",
  ])
  let blocks = diagram.blocks()
  assert_eq(blocks.map(block => block.labels), [
    ["tip"],
    ["newest"],
    ["marked"],
    ["oldest"],
    ["root"],
  ])
  assert_eq(blocks[2].refs, Some("topic"))
  assert_eq(
    blocks.map(block => block.parents.map(parent => blocks[parent].labels[0])),
    [["newest"], ["marked"], ["oldest"], ["root"], []],
  )
}

///|
test "A dangling lane is diagnosed on its source row" {
  let source = ["* tip", "|", ""]
  try parse(source) catch {
    @tokenizer.SyntaxError(line, _) =>
      assert_eq(line, source.iter().filter(s => !s.is_empty()).count())
  } noraise {
    _ => fail("expected dangling connector to be rejected")
  }
}

///|
test "Git SVG draws a path and arrow per parent and honors the theme" {
  let diagram = parse([
    "* merge (HEAD -> main & stable)", "|\\", "* | main", "| * side (topic)", "|/",
    "* root",
  ])
  let context = @style.RenderContext::new(
    @heuristic.measurer(),
    graphviz_context=@graphviz_heuristic.context(),
  )
  let scheme = @style.ColorScheme::dark()
  let svg = diagram.render_svg(context, color_scheme=scheme)
  let parent_edges = diagram
    .blocks()
    .fold(init=0, (total, block) => total + block.parents.length())
  for class_name in ["git-link", "git-edge", "git-arrow"] {
    assert_eq(svg.split("class=\"\{class_name}\"").count() - 1, parent_edges)
  }
  assert_true(svg.contains("data-child=\"merge\" data-parent=\"side\""))
  assert_true(svg.contains(@svg.xml_escape_text("HEAD -> main & stable")))
  assert_true(svg.contains(">topic</text>"))
  assert_true(svg.contains("fill=\"\{scheme.text}\""))
  assert_true(svg.contains("stroke=\"\{scheme.line}\""))
}
