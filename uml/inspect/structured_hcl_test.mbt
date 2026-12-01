///|
test "HCL unwraps a single block and keeps bare atoms as scalar text" {
  let body =
    #|module "service" {
    #|  name = "gateway"
    #|  enabled = true
    #|  replicas = 2
    #|  image = var.image
    #|}
  let diagram = @parser.parse_structured_hcl(body)
  assert_true(diagram.format is @structured.Hcl)
  assert_eq(diagram.root.rows.map(row => row.key), [
    Some("name"),
    Some("enabled"),
    Some("replicas"),
    Some("image"),
  ])
  assert_eq(diagram.root.rows.map(row => row.value), [
    @structured.Text("gateway"),
    @structured.Text("true"),
    @structured.Text("2"),
    @structured.Text("var.image"),
  ])
}

///|
test "HCL keeps named blocks, list items and function arguments as records" {
  let source =
    #|@starthcl
    #|resource "service" "api" {
    #|  ports = concat(["8080", 8443], [{ name: "admin" }])
    #|  default = fallback()
    #|}
    #|variable "image" {
    #|  default = "gateway & proxy"
    #|}
    #|@endhcl
  let document = @api.parse(source)
  assert_true(document.kind() is @api.Hcl)
  let diagram = @parser.parse_structured_hcl(source)
  assert_eq(diagram.root.rows.map(row => row.key), [
    Some("resource \"service\" \"api\""),
    Some("variable \"image\""),
  ])
  let fields = diagram.root.rows[0].child.unwrap().rows
  let call = fields[0].child.unwrap().rows[0]
  assert_eq(call.key, Some("concat()"))
  let args = call.child.unwrap().rows
  assert_eq(args[0].child.unwrap().rows.map(row => row.value), [
    @structured.Text("8080"),
  ])
  assert_eq(
    args[1].child.unwrap().rows[0].child.unwrap().rows[0].key,
    Some("name"),
  )
  assert_eq(fields[1].value, @structured.Text("fallback()"))
  let svg = render_text_tool(document)
  assert_true(svg.contains("HCL diagram"))
  assert_true(svg.contains("gateway &amp; proxy"))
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
test "HCL reports original source lines after the presentation prelude" {
  let prefix = "preamble\n\n@starthcl\ntitle Service\n\nmodule \"demo\" {\n"
  try @api.parse(prefix + "invalid field\n}\n@endhcl") catch {
    @tokenizer.SyntaxError(line, _) =>
      assert_eq(line, prefix.split("\n").count())
    error => raise error
  } noraise {
    _ => fail("expected a missing-assignment diagnostic")
  }
}
