///|
fn render_text_tool(document : @api.Document) -> String raise {
  document.render_svg(measurer=text_measurer, graphviz_context~)
}

///|
test "Files routing preserves the marked block" {
  let document = @api.parse(
    "outside\n  @STARTFILES project\n/src/main.mbt\n@ENDFILES\n/ignored.txt",
  )
  @test.assert_eq(document.kind() is @api.Files, true)
  let svg = render_text_tool(document)
  @test.assert_eq(svg.contains("main.mbt"), true)
  @test.assert_eq(svg.contains("ignored.txt"), false)
}

///|
test "EBNF and Regex route to different grammars" {
  let grammar = @api.parse("@startebnf\nrule = 'a', ['b'];\n@endebnf")
  let pattern = @api.parse("@startregex\n[a-z]+(?=:)$\n@endregex")
  @test.assert_eq(grammar.kind() is @api.Ebnf, true)
  @test.assert_eq(pattern.kind() is @api.Regex, true)
  @test.assert_eq(render_text_tool(grammar).contains("rule"), true)
  @test.assert_eq(render_text_tool(pattern).contains("<path"), true)
}

///|
test "railroad syntax errors refer to the original source line" {
  let prefix = "preamble\n@startregex\n\n"
  try @api.parse(prefix + "[a-z\n@endregex") catch {
    @tokenizer.SyntaxError(line, _) =>
      @test.assert_eq(line, prefix.split("\n").count())
    error => raise error
  } noraise {
    _ => fail("an unclosed character class must be rejected during parsing")
  }
}

///|
test "Git routing renders a text-supplied branch" {
  let document = @api.parse(
    "@startgit\n* bcdef00 (HEAD -> topic) Work\n* abcdef0 Start\n@endgit",
  )
  @test.assert_eq(document.kind() is @api.Git, true)
  @test.assert_eq(render_text_tool(document).contains("topic"), true)
}

///|
test "Ditaa uses native vector shapes in the embedded API" {
  let source = "@startditaa -S\r\n  +------+\r\n  | Work |\r\n  +------+\r\n@endditaa"
  @test.assert_eq(@api.parse(source).kind() is @api.Ditaa, true)
  let svg = @api.render_embedded_svg(
    source,
    measurer=text_measurer,
    graphviz_context~,
    member_states=Map([]),
  )
  @test.assert_eq(svg.contains("<svg") && svg.contains("Work"), true)
  @test.assert_eq(svg.contains("<rect") || svg.contains("<path"), true)
  @test.assert_eq(svg.contains("<image"), false)
}

///|
test "Nwdiag dispatch preserves the marked block for both renderers" {
  let source = "preamble\r\n  @STARTNWDIAG\r\nnetwork lan {\r\nrouter\r\n}\r\n@ENDNWDIAG\r\nignored_host"
  let document = @api.parse(source)
  @test.assert_eq(document.kind() is @api.Nwdiag, true)
  let standalone = render_text_tool(document)
  let embedded = @api.render_embedded_svg(
    source,
    measurer=text_measurer,
    graphviz_context~,
    member_states=Map([]),
  )
  @test.assert_eq(standalone, embedded)
  @test.assert_eq(standalone.contains("router"), true)
  @test.assert_eq(standalone.contains("ignored_host"), false)
}

///|
test "Nwdiag reports syntax errors on the original source line" {
  let prefix = "preamble\n@startnwdiag\nnetwork lan {\n"
  try @api.parse(prefix + "router [address=\"unclosed]\n}\n@endnwdiag") catch {
    @tokenizer.SyntaxError(line, _) =>
      @test.assert_eq(line, prefix.split("\n").count())
    error => raise error
  } noraise {
    _ => fail("an unclosed address quote must be rejected")
  }
}

///|
test "Packet routes marked source through both SVG APIs" {
  let source = "preamble\n@STARTPACKETDIAG\n0-7: Version\n@ENDPACKETDIAG\nnot a field"
  let document = @api.parse(source)
  @test.assert_eq(document.kind() is @api.Packet, true)
  let svg = render_text_tool(document)
  @test.assert_eq(svg.contains(">Version</text>"), true)
  @test.assert_eq(
    svg,
    @api.render_embedded_svg(
      source,
      measurer=text_measurer,
      graphviz_context~,
      member_states=Map([]),
    ),
  )
}

///|
test "Packet preserves the original source line of a malformed field" {
  let prefix = "preamble\n@startpacketdiag\ncolwidth = 4\n"
  try @api.parse(prefix + "8-3: Invalid\n@endpacketdiag") catch {
    @tokenizer.SyntaxError(line, _) =>
      @test.assert_eq(line, prefix.split("\n").count())
    error => raise error
  } noraise {
    _ => fail("expected a reversed-range diagnostic")
  }
}

///|
test "Board draws activity cards, releases and stage dividers" {
  let source = "@startboard\nClient & team\n+ Prototype\n++ Review\nService\n@endboard"
  let document = @api.parse(source)
  @test.assert_eq(document.kind() is @api.Board, true)
  let svg = render_text_tool(document)
  for
    marker in [
      "board-activity", "board-release", "board-stage-divider", "Client &amp; team",
    ] {
    @test.assert_eq(svg.contains(marker), true)
  }
  @test.assert_eq(
    svg,
    @api.render_embedded_svg(
      source,
      measurer=text_measurer,
      graphviz_context~,
      member_states=Map([]),
    ),
  )
}

///|
test "Board reports orphan releases on the original source line" {
  let prefix = "preamble\n@startboard\n' A section comment\n"
  try @api.parse(prefix + "+ Release\n@endboard") catch {
    @tokenizer.SyntaxError(line, _) =>
      @test.assert_eq(line, prefix.split("\n").count())
    error => raise error
  } noraise {
    _ => fail("expected an orphan release diagnostic")
  }
}

///|
test "Flow dispatches quoted tiles and links to both SVG APIs" {
  let source = "@startflow\na \"A & B\"\ne b \"C\"\nw a\n@endflow"
  let document = @api.parse(source)
  assert_true(document.kind() is @api.Flow)
  let svg = render_text_tool(document)
  assert_true(svg.contains("A &amp; B"))
  assert_true(svg.contains("class=\"flow-link\""))
  assert_eq(
    svg.split("class=\"flow-link\"").count(),
    svg.split("class=\"flow-link-end\"").count(),
  )
  assert_eq(
    svg,
    @api.render_embedded_svg(
      source,
      measurer=text_measurer,
      graphviz_context~,
      member_states=Map([]),
    ),
  )
}

///|
test "Flow reports unknown tile links on the original line" {
  let prefix = "preamble\n@startflow\na \"A\"\n"
  try @api.parse(prefix + "missing\n@endflow") catch {
    @tokenizer.SyntaxError(line, _) =>
      assert_eq(line, prefix.split("\n").count())
    error => raise error
  } noraise {
    _ => fail("expected an unknown tile diagnostic")
  }
}
