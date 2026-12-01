///|
test "Board places first children in the parent column and sibling branches next" {
  let board = parse([
    "Client", "+ First", "++ Child", "++ Other child", "+ Second", "+++ Later stage",
    "Service", "+ Release",
  ])
  let layout = board.layout()
  let slots = layout.cards.map(placement => {
    (placement.column, placement.card.stage)
  })
  let occupied = Set([])
  for slot in slots {
    assert_false(occupied.contains(slot))
    occupied.insert(slot)
  }
  assert_eq(slots[0].0, slots[1].0)
  assert_eq(slots[1].0, slots[2].0)
  assert_true(slots[3].0 > slots[2].0)
  assert_true(slots[4].0 > slots[3].0)
  assert_eq(slots[4].0, slots[5].0)
  assert_true(slots[5].1 > slots[4].1 + 1)
  assert_true(slots[6].0 > slots[5].0)
  assert_eq(slots[6].1, slots[0].1)
  assert_eq(slots[6].0, slots[7].0)
  assert_eq(layout.max_stage, slots[5].1)
}

///|
test "Board preserves natural apostrophes and skips standalone comments" {
  let board = parse(["' comment", "QA's work", "", " + Team's review"])
  assert_eq(board.cards.map(card => card.label), ["QA's work", "Team's review"])
}
