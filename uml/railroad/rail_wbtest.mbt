///|
fn railroad_test_context() -> @style.RenderContext {
  @style.RenderContext::new(
    @uml_heuristic.measurer(),
    graphviz_context=@graphviz_heuristic.context(),
  )
}

///|
test "EBNF preserves productions and clause precedence" {
  let diagram = parse_ebnf([
    "(* expression grammar *)", "input = prefix, [sign],", "  {digit} | 'semi;colon';",
    "digit = 2 * (\"0\" | \"1\");", "epsilon = ;",
  ])
  assert_true(
    diagram.rules
    is [
      {
        name: "input",
        rail: Choice(
          [
            Series(
              [
                Box(Reference, "prefix"),
                Optional(Box(Reference, "sign")),
                Optional(Loop(Box(Reference, "digit"), None)),
              ],
            ),
            Box(Literal, "semi;colon"),
          ],
        ),
      },
      {
        name: "digit",
        rail: Loop(Choice([Box(Literal, "0"), Box(Literal, "1")]), Some("2×")),
      },
      { name: "epsilon", rail: Empty, },
    ],
  )
}

///|
test "regex preserves lookarounds, named groups and negated class members" {
  let diagram = parse_regex([
    "^(?<word>ab(?:c|de))(?<!\\w)[^a-z\\-\\]]{0,2}(?=!)$",
  ])
  assert_true(
    diagram.rail
    is Series(
      [
        Box(Reference, "^"),
        NamedGroup(
          "word",
          Series(
            [
              Box(Literal, "ab"),
              Choice([Box(Literal, "c"), Box(Literal, "de")]),
            ],
          ),
        ),
        Assertion("?<!", Box(Reference, "\\w")),
        Optional(Loop(Class(["a-z", "-", "]"], true), Some("{0,2}"))),
        Assertion("?=", Box(Literal, "!")),
        Box(Reference, "$"),
      ],
    ),
  )
}

///|
test "regex associates quantifiers before merging literals" {
  let diagram = parse_regex(["unused", "ab(?# ignored)+?cd{0,1}e{0,}f{2}"])
  assert_true(
    diagram.rail
    is Series(
      [
        Box(Literal, "a"),
        Loop(Box(Literal, "b"), None),
        Box(Literal, "c"),
        Optional(Box(Literal, "d")),
        Optional(Loop(Box(Literal, "e"), None)),
        Loop(Box(Literal, "f"), Some("{2}")),
      ],
    ),
  )
}

///|
test "malformed railroad inputs raise parse errors" {
  for
    source in [
      "x = 'unterminated;", "x = [a;", "x = a,;", "x = (a | );", "x = a (* unfinished",
    ] {
    @test.assert_raise(() => ignore(parse_ebnf([source])))
  }
  for source in ["(?<capture>unclosed", "[a-z", "x{2,1}", "x{2", "*a", "abc\\"] {
    @test.assert_raise(() => ignore(parse_regex([source])))
  }
}

///|
test "railroad tiles measure labels and leave room for branch tracks" {
  let fonts = rail_fonts(railroad_test_context())
  let short = layout_rail(Box(Literal, "x"), fonts)
  let long = layout_rail(Box(Literal, "long label"), fonts)
  let optional = layout_optional(long)
  let repeat = layout_loop(long, None)
  let branch = layout_choice([short, optional])
  assert_true(long.width > short.width)
  assert_true(optional.width > long.width)
  assert_true(optional.below > long.below)
  assert_true(repeat.above > long.above)
  assert_true(branch.below > optional.below)
}

///|
test "native SVG includes rails, classes, and escaped labels" {
  let context = railroad_test_context()
  let ebnf = parse_ebnf(["main = ['<node&>'] | {child};", "child = ?special?;"])
  let ebnf_svg = ebnf.render_svg(context)
  assert_true(ebnf_svg.contains("class=\"rail-start\""))
  assert_true(ebnf_svg.contains("class=\"rail-end\""))
  assert_true(ebnf_svg.contains("class=\"rail-production\""))
  assert_true(ebnf_svg.contains("class=\"rail-choice\""))
  assert_true(ebnf_svg.contains("class=\"rail-repeat\""))
  assert_true(ebnf_svg.contains("&lt;node&amp;&gt;"))
  let regex_svg = parse_regex(["(?<item>[^|]*?)(?!>)"]).render_svg(context)
  assert_true(regex_svg.contains("class=\"rail-assertion\""))
  assert_true(regex_svg.contains("class=\"rail-group-tab\""))
  assert_true(regex_svg.contains("class=\"rail-class\""))
  assert_false(regex_svg.contains("class=\"rail-start\""))
  assert_false(regex_svg.contains("<image"))
}
