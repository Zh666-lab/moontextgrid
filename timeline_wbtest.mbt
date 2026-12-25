///|
fn timeline_split(a : Double, t : Double, b : Double) -> Tier raise GridError {
  interval_tier("x", a, b, [
    { start: a, end: t, label: "A", },
    { start: t, end: b, label: "B", },
  ])
}

///|
fn timeline_pair(
  a : Double,
  x : Double,
  y : Double,
  b : Double,
) -> Grid raise GridError {
  grid(a, b, [
    timeline_split(a, x, b),
    timeline_split(a, y, b),
    point_tier("p", a, b, [{ time: x, label: "X", }]),
    point_tier("q", a, b, [{ time: y, label: "Y", }]),
  ])
}

///|
fn timeline_event(a : Double, b : Double, t : Double) -> Grid raise GridError {
  grid(a, b, [point_tier("events", a, b, [{ time: t, label: "click", }])])
}

///|
test "clip and exact matching retain a decimal point after rebasing and joining" {
  let right = timeline_event(0.03, 1, 0.28)
  let left = grid(0, 0.09, [point_tier("events", 0, 0.09, [])])
  for g in [rebase(right, 0.09), concatenate(left, right), shift(right, 0.06)] {
    assert_eq(entry_count(crop(g, 0.34, 0.5).tiers[0]), 1)
    assert_eq(
      match_points(timeline_event(g.start, g.end, 0.34).tiers[0], g.tiers[0], 0).f1,
      1,
    )
  }
  let g = timeline_event(0, 1, 0.1)
  assert_eq(affine(g, 1, 0.5, -0.5), scale(g, 0.5))
  assert_eq(entry_count(crop(affine(g, 1, 0.5, -0.5), 0, 0.05).tiers[0]), 1)
}

///|
test "large cancelling affine origin must not inflate agreement or F1" {
  let g = timeline_pair(0, 4, 5, 8)
  let moved = affine(g, 1.0e16, 2, 1.0e16)
  assert_eq(moved, scale(g, 2))
  let v = agreement(moved.tiers[0], moved.tiers[1])
  assert_eq(v.observed, 0.875)
  assert_eq(v.kappa, Some(0.75))
  assert_eq(match_boundaries(moved.tiers[0], moved.tiers[1], 0).f1, 0)
  assert_eq(match_points(moved.tiers[2], moved.tiers[3], 0).f1, 0)
}

///|
test "small differences survive large rebasing where representable" {
  let g = timeline_pair(-1.0e16, 0, 1, 8)
  assert_eq(rebase(g, -9999999999999998.0), shift(g, 2))
}

///|
test "reject collapsed times across layers, but allow genuinely shared times" {
  let g = timeline_pair(0, 3, 5, 8)
  let before = copy_grid(g)
  assert_true(fails(fn() raise GridError { ignore(shift(g, 1.0e16)) }))
  assert_true(fails(fn() raise GridError { ignore(rebase(g, 1.0e16)) }))
  assert_eq(g, before)
  let shared = shift(timeline_pair(0, 4, 4, 8), 1.0e16)
  assert_eq(match_boundaries(shared.tiers[0], shared.tiers[1], 0).f1, 1)
}

///|
test "boundary matching is about time, not the surrounding labels" {
  let a = interval_tier("x", 0, 2, [
    { start: 0, end: 1, label: "AA", },
    { start: 1, end: 2, label: "BB", },
  ])
  let b = interval_tier("y", 0, 2, [
    { start: 0, end: 1, label: "CC", },
    { start: 1, end: 2, label: "DD", },
  ])
  let m = match_boundaries(a, b, 0)
  assert_eq(m.f1, 1)
  assert_true(m.matches[0].same_label)
  assert_eq(agreement(a, b).observed, 0)
}

///|
test "rounding a gap down to tolerance cannot steal a later valid match" {
  let x = point_tier("x", -1, 2, [
    { time: -1.0e-17, label: "early", },
    { time: 0, label: "ok", },
  ])
  let y = point_tier("y", -1, 2, [{ time: 1, label: "ok", }])
  let f = match_points(x, y, 1)
  assert_eq(f.matches[0].reference_index, 1)
  assert_true(f.matches[0].same_label)
  assert_eq(match_points(y, x, 1).matches[0].hypothesis_index, 1)
  let a = timeline_split(-1, -1.0e-17, 2)
  let b = timeline_split(-1, 1, 2)
  assert_eq(match_boundaries(a, b, 1).f1, 0)
  assert_eq(match_boundaries(b, a, 1).f1, 0)
  assert_eq(match_boundaries(a, b, 1.0000000000000002).f1, 1)
}

///|
test "ties round to even, including subnormals and finite overflow" {
  let tiny = 1L.reinterpret_as_double()
  let halfway = dyadic(tiny).times(dyadic(0.5))
  assert_eq(halfway.rounded(), 0)
  assert_eq(halfway.plus(dyadic(tiny)).rounded(), tiny * 2)
  assert_eq(halfway.plus(dyadic(-tiny * 2)).rounded(), -tiny * 2)
  assert_eq(dyadic(1).plus(dyadic(1.1102230246251565e-16)).rounded(), 1)
  let mx = 1.7976931348623157e308
  assert_false(finite(dyadic(mx).times(dyadic(2)).rounded()))
  let g = timeline_event(0, 1, 0.25)
  assert_eq(affine(g, mx, 2, mx), scale(g, 2))
}
