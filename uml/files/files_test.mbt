///|
fn render_files(lines : Array[String]) -> String {
  let context = @style.RenderContext::new(
    @heuristic.measurer(),
    graphviz_context=@graphviz_heuristic.context(),
  )
  @files.parse(lines).render_svg(
    context,
    color_scheme=@style.ColorScheme::default(),
  )
}

///|
fn text_rows(svg : String) -> Array[String] {
  svg.split("<text ").to_array()[1:]
  .iter()
  .filter_map(row => {
    guard row.find(">") is Some(start) && row.find("</text>") is Some(end) else {
      return None
    }
    Some(row[start + 1:end].to_owned())
  })
  .to_array()
}

///|
test "Files merges folders in first appearance order without deduplicating files" {
  let svg = render_files([
    "/src/first", "/README", "/src/sub/deep", "/src/first", "/src/empty/", "/src/sub/",
    "/src/sub/next", "/src",
  ])
  @test.assert_eq(text_rows(svg), [
    "src", "first", "sub", "deep", "next", "first", "empty", "README", "src",
  ])
  @test.assert_eq(svg.contains("<g class=\"files-folder\"><path"), true)
  @test.assert_eq(svg.contains("<g class=\"files-file\"><path"), true)
  @test.assert_eq(svg.contains("<image"), false)
}

///|
test "Files appends notes to the last file's parent or the root" {
  let svg = render_files([
    "<note>", "root before entries", "</note>", "/src/leaf", "/outside", "/src/deep/child",
    "<note>", "inside deep", "/still a note", "</note>", "<note>", "also inside deep",
    "</note>", "/src/deep/next", "/src/other", "/src/deep/", "<note>", "root after folder",
    "</note>",
  ])
  @test.assert_eq(text_rows(svg), [
    "root before entries", "src", "leaf", "deep", "child", "inside deep", "/still a note",
    "also inside deep", "next", "other", "outside", "root after folder",
  ])
  @test.assert_eq(svg.contains("class=\"files-note-fold\""), true)
}

///|
test "Files escapes names and note text, including an open note at EOF" {
  let svg = render_files(["/a & <b>", "<note>", "x < y & z"])
  @test.assert_eq(text_rows(svg), ["a &amp; &lt;b&gt;", "x &lt; y &amp; z"])
  @test.assert_eq(svg.has_prefix("<svg "), true)
  @test.assert_eq(svg.trim_end().has_suffix("</svg>"), true)
}
