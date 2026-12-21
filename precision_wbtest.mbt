///|
test "precision: a non-seam point must not be silently deduplicated" {
  let seam = 1.0e16
  let l = grid(seam - 4, seam, [
    point_tier("p", seam - 4, seam, [{ time: seam, label: "x", }]),
  ])
  let r = grid(0, 4, [point_tier("p", 0, 4, [{ time: 1, label: "x", }])])
  let before_l = copy_grid(l)
  let before_r = copy_grid(r)
  assert_true(fails(fn() raise GridError { ignore(concatenate(l, r)) }))
  assert_eq(l, before_l)
  assert_eq(r, before_r)
}

///|
test "precision: affine shift rejects interior points rounded onto either edge" {
  for t in [1.0, 3.0] {
    let g = grid(0, 4, [point_tier("p", 0, 4, [{ time: t, label: "x", }])])
    assert_true(fails(fn() raise GridError { ignore(shift(g, 1.0e16)) }))
    assert_true(fails(fn() raise GridError { ignore(rebase(g, 1.0e16)) }))
  }
}

///|
test "precision: identity transforms retain representable timestamps" {
  let g = grid(-1.0e16, 4, [
    point_tier("p", -1.0e16, 4, [{ time: 1, label: "x", }]),
  ])
  assert_eq(scale(g, 1), g)
  assert_eq(affine(g, 1.0e16, 1, 0), g)
  assert_eq(rebase(g, g.start), g)
  let shifted = affine(g, 1.0e16, 1, 2)
  assert_eq(points_between(shifted.tiers[0], 3, 3).length(), 1)
}

///|
test "precision: genuine endpoints and representable interior points stay valid" {
  let g = grid(0, 4, [
    point_tier("p", 0, 4, [
      { time: 0, label: "a", },
      { time: 2, label: "b", },
      { time: 4, label: "c", },
    ]),
  ])
  let shifted = rebase(g, 1.0e16)
  assert_eq(entry_count(shifted.tiers[0]), 3)
  assert_eq(rebase(shifted, 0), g)
  let copied = rebase(g, 0)
  copied.tiers.clear()
  assert_eq(g.tiers.length(), 1)
}
