///|
test "Salt and Wire select their own grammars in both SVG APIs" {
  let salt_source = "@startsalt\n{+\nName | [Save]\n[ ] Email | \"Ada\"\n}\n@endsalt"
  let wire_source = "@startwire\n* Source [80x40]\n----\n* Sink [80x40]\nSource -> Sink : Data\n@endwire"
  assert_true(@api.parse(salt_source).kind() is @api.Salt)
  assert_true(@api.parse(wire_source).kind() is @api.Wire)
  for
    (source, tokens) in [
      (salt_source, ["salt-button", "salt-checkbox"]),
      (wire_source, ["wire-component", "wire-link", "Data"]),
    ] {
    let normal = render_text_tool(@api.parse(source))
    let embedded = @api.render_embedded_svg(
      source,
      measurer=text_measurer,
      graphviz_context~,
      member_states=Map([]),
    )
    for token in tokens {
      assert_true(normal.contains(token))
    }
    assert_eq(normal, embedded)
  }
}

///|
test "Wire reports unresolved component references on the original line" {
  let prefix = "preamble\n@startwire\n* Source\n"
  try @api.parse(prefix + "Source -> Missing\n@endwire") catch {
    @tokenizer.SyntaxError(line, _) =>
      assert_eq(line, prefix.split("\n").count())
    error => raise error
  } noraise {
    _ => fail("expected an unresolved component diagnostic")
  }
}
