///|
test "split and concatenate restore annotations up to adjacent equal intervals" {
  let g = sample()
  let joined = concatenate(crop(g, 0, 2), crop(g, 2, 4, rebase_to_zero=true))
  assert_eq(coalesce(joined.tiers[0]), g.tiers[0])
  assert_eq(joined.tiers[1], g.tiers[1])
  let bad = replace_tier(
    crop(g, 2, 4),
    1,
    relabel_point(crop(g, 2, 4).tiers[1], 0, "different"),
  )
  assert_true(
    try {
      let _ = concatenate(crop(g, 0, 2), bad)
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      let _ = concatenate(g, remove_tier(g, 0))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "concatenate preserves a same-label seam that affects boundary F1 but not Cohen kappa" {
  let reference = interval_tier("words", 0, 3, [
    { start: 0, end: 2, label: "A", },
    { start: 2, end: 3, label: "B", },
  ])
  let g = grid(0, 3, [reference])
  let joined = concatenate(crop(g, 0, 1), crop(g, 1, 3)).tiers[0]
  assert_eq(joined, split_interval(reference, 1, "A", "A"))
  let before = match_boundaries(reference, joined, 0)
  assert_eq(before.reference_count, 1)
  assert_eq(before.hypothesis_count, 2)
  assert_eq(before.matches.length(), 1)
  assert_eq(before.f1, 2.0 / 3.0)
  assert_eq(agreement(reference, joined).kappa, Some(1.0))
  let merged = coalesce(joined)
  assert_eq(merged, reference)
  assert_eq(match_boundaries(reference, merged, 0).f1, 1)
  assert_eq(agreement(reference, merged).kappa, Some(1.0))
}
