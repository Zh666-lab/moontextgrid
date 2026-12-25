///|
test "tier composition validates bounds and owns nested arrays" {
  let g = sample()
  let t = rename_tier(get_tier(g, 0), "utterances")
  assert_eq(find_tiers(insert_tier(g, 2, t), "utterances"), [2])
  assert_eq(remove_tier(g, 1).tiers.length(), 1)
  assert_eq(tier_name(replace_tier(g, 0, t).tiers[0]), "utterances")
  let changed = map_labels(t, fn(s) { if s == "" { "sil" } else { s } })
  assert_eq(interval_at(changed, 2).unwrap().label, "sil")
  assert_true(
    try {
      let _ = insert_tier(g, 0, point_tier("bad", 0, 1, []))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "map_labels keeps point times and labels from before the first callback" {
  let points : Array[Point] = [
    { time: 0, label: "a", },
    { time: 1, label: "b", },
  ]
  let t = Points("p", 0, 2, points)
  let seen = []
  let result = map_labels(t, fn(label) {
    seen.push(label)
    points[1] = { time: 1.5, label: "changed", }
    label + "!"
  })
  assert_eq(seen, ["a", "b"])
  assert_true(
    result ==
    Points("p", 0, 2, [{ time: 0, label: "a!", }, { time: 1, label: "b!", }]),
  )
  assert_eq(points[1].time, 1.5)
}

///|
test "map_labels does not read a rewritten interval partition during callbacks" {
  let xs : Array[Interval] = [
    { start: 0, end: 1, label: "a", },
    { start: 1, end: 2, label: "", },
  ]
  let t = Intervals("i", 0, 2, xs)
  let seen = []
  let result = map_labels(t, fn(label) {
    seen.push(label)
    xs[1] = { start: 1.5, end: 2, label: "changed", }
    label + "!"
  })
  assert_eq(seen, ["a", ""])
  assert_true(
    result ==
    Intervals("i", 0, 2, [
      { start: 0, end: 1, label: "a!", },
      { start: 1, end: 2, label: "!", },
    ]),
  )
  assert_eq(xs[1].start, 1.5)
  let mut calls = 0
  let rejected = try {
    ignore(
      map_labels(t, fn(label) {
        calls = calls + 1
        label
      }),
    )
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
  assert_eq(calls, 0)
}
