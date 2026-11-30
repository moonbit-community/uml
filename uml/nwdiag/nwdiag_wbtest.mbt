///|
fn nwdiag_test_context() -> @style.RenderContext {
  @style.RenderContext::new(
    @uml_heuristic.measurer(),
    graphviz_context=@graphviz_heuristic.context(),
  )
}

///|
test "shared hosts preserve network-local addresses" {
  let diagram = parse([
    "nwdiag {", "network edge {", "address = \"192.0.2.0/24\";", "router [address=stale];",
    "router [address=\"192.0.2.1, 2001:db8::1\"];", "router;", "}", "network edge {",
    "address=198.51.100.0/24", "router [address=198.51.100.1]", "}", "}",
  ])
  assert_true(
    diagram.networks
    is [
      { name: "edge", address: Some("192.0.2.0/24"), .. },
      { name: "edge", address: Some("198.51.100.0/24"), .. },
    ],
  )
  guard diagram.attachment_order is [{ name: "router", memberships, .. }] else {
    fail("the shared router should have one host record")
  }
  assert_eq(
    memberships.map(item => item.row),
    Array::makei(diagram.networks.length(), i => i),
  )
  assert_eq(memberships.map(item => item.address), [
    "192.0.2.1, 2001:db8::1", "198.51.100.1",
  ])
}

///|
test "a connector reserves intervening rows but not the destination row" {
  let diagram = parse([
    "network uplink {", "router", "}", "network transit {", "relay", "}", "network lan {",
    "router", "client", "}",
  ])
  let (placed, _) = place_hosts(diagram.attachment_order)
  guard placed
    is [
      { host: { name: "router", .. }, column: router, row: home, },
      { host: { name: "relay", .. }, column: relay, row: transit, },
      { host: { name: "client", .. }, column: client, row: lan, },
    ] else {
    fail("expected one placement per host in attachment order")
  }
  assert_true(home < transit && transit < lan)
  assert_true(router < relay)
  assert_eq(router, client)
  let font = @metrics.FontMetrics::from_defaults(@uml_heuristic.measurer())
  let geometry = layout(diagram, font, font)
  let box = geometry.boxes[0]
  let outbound = geometry.links[1]
  let target = geometry.rows[lan]
  assert_eq(outbound.column_center, box.center)
  assert_true(box.center - box.width / 2.0 < outbound.x)
  assert_true(outbound.x < box.center + box.width / 2.0)
  assert_eq(outbound.bottom, target.y)
  assert_true(target.left < outbound.x && outbound.x < target.right)
  assert_eq(outbound.top, box.top + box.height)
}

///|
test "implicit row suppresses the leading tube and connector" {
  let diagram = parse([
    "// comment", "gateway [address=not-inherited]", "unused", "network lan {", "client",
    "gateway", "}",
  ])
  assert_true(
    diagram.networks is [{ visible: false, .. }, { visible: true, .. }],
  )
  assert_true(
    diagram.attachment_order
    is [
      { name: "client", .. },
      {
        name: "gateway",
        memberships: [{ address: "", .. }, { address: "", .. }],
        ..
      },
      { name: "unused", .. },
    ],
  )
  let svg = diagram.render_svg(nwdiag_test_context())
  assert_eq(
    svg.split("class=\"nwdiag-network\"").count() - 1,
    diagram.networks.filter(net => net.visible).length(),
  )
  assert_eq(
    svg.split("class=\"nwdiag-link\"").count() - 1,
    diagram.attachment_order.filter(host => host.name != "unused").length(),
  )
  assert_false(svg.contains("not-inherited"))
}

///|
test "native SVG includes one box per host and one link per visible membership" {
  let diagram = parse([
    "network public {", "address=192.0.2.0/24", "gateway [address=192.0.2.1]", "}",
    "network private {", "gateway [address=198.51.100.1, description=\"A & B\"]",
    "client", "}",
  ])
  let svg = diagram.render_svg(nwdiag_test_context())
  assert_eq(
    svg.split("class=\"nwdiag-host\"").count() - 1,
    diagram.attachment_order.length(),
  )
  assert_eq(
    svg.split("class=\"nwdiag-link\"").count() - 1,
    diagram.attachment_order.fold(init=0, (n, host) => {
      n + host.memberships.length()
    }),
  )
  for label in ["192.0.2.0/24", "192.0.2.1", "198.51.100.1", "A &amp; B"] {
    assert_true(svg.contains(label))
  }
  assert_false(svg.contains("<image"))
}
