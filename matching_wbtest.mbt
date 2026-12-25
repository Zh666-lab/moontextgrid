///|
test "one to one tolerance matching counts each event at most once" {
  let a = point_tier("a", 0, 4, [
    { time: 1, label: "a", },
    { time: 1.25, label: "b", },
    { time: 3, label: "c", },
  ])
  let b = point_tier("b", 0, 4, [
    { time: 1.125, label: "x", },
    { time: 3, label: "c", },
  ])
  let m = match_points(a, b, 0.125)
  assert_eq(m.matches.length(), 2)
  assert_eq(m.matches[0].reference_index, 0)
  assert_eq(m.matches[0].same_label, false)
  assert_eq(m.precision, 1)
  assert_eq(m.recall, 2.0 / 3.0)
  assert_eq(match_points(a, b, 0).matches.length(), 1)
  assert_eq(
    match_points(point_tier("x", 0, 4, []), point_tier("y", 0, 4, []), 0).f1,
    0,
  )
  assert_eq(match_boundaries(sample().tiers[0], sample().tiers[0], 0).f1, 1)
  assert_true(
    try {
      let _ = match_points(a, b, -1)
      false
    } catch {
      _ => true
    },
  )
}

///|
// The first `shared` events coincide. The suffixes occupy disjoint ranges.
fn score_points(
  n : Int32,
  shared : Int32,
  offset : Int32,
) -> Tier raise GridError {
  let xs : Array[Point] = []
  for i in 0..<n {
    let t = if i < shared { i } else { i + offset }
    xs.push({ time: t.to_double(), label: "x", })
  }
  point_tier("p", 0, 40, xs)
}

///|
test "F1: integer counts and exact threshold decisions across both directions" {
  // All feasible (reference, hypothesis, matches) with counts up to 20.
  for m in 0..<=20 {
    for n in 0..<=20 {
      for k in 0..<=m {
        if k <= n {
          let a = score_points(m, k, 0)
          let b = score_points(n, k, 20)
          let s = match_points(a, b, 0)
          assert_eq(s.matches.length(), k)
          let expected = if m + n == 0 {
            0.0
          } else {
            (2 * k).to_double() / (m + n).to_double()
          }
          assert_eq(s.f1, expected)
        }
      }
    }
  }
}

///|
test "F1: three out of five internal boundaries pass a 0.75 threshold" {
  let mut a = interval_tier("a", 0, 6, [{ start: 0, end: 6, label: "a", }])
  for i in 1..<=3 {
    a = split_interval(a, i.to_double(), "a", "a")
  }
  let b = split_interval(split_interval(a, 4, "b", "c"), 5, "c", "d")
  let s = match_boundaries(a, b, 0)
  assert_eq(s.matches.length(), 3)
  assert_eq(s.precision, 0.6)
  assert_eq(s.recall, 1)
  assert_eq(s.f1, 0.75)
  assert_eq(match_boundaries(b, a, 0).f1, 0.75)
}
