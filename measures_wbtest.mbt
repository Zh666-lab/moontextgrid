///|
fn measured_pair(
  start : Double,
  cut : Double,
  end : Double,
) -> Tier raise GridError {
  interval_tier("w", start, end, [
    { start, end: cut, label: "A", },
    { start: cut, end, label: "B", },
  ])
}

///|
test "measures: unequal subnormal rare classes retain their ratio" {
  let u = 1L.reinterpret_as_double()
  for end in [0.7, 0.75, 1.0, 1.0e308] {
    let x = measured_pair(0, u, end)
    let y = measured_pair(0, 3 * u, end)
    let a = agreement(x, y)
    assert_eq(a.kappa, Some(0.5))
    assert_eq(agreement(y, x).kappa, a.kappa)
    assert_eq(a.confusion[0].duration, u)
    assert_eq(a.confusion[1].duration, 2 * u)
    assert_eq(agreement(x, merge_intervals(x, 0, 1, "B")).kappa, Some(0.0))
  }
}

///|
test "measures: full coverage, silence and points are distinct" {
  let t = measured_pair(0, 0.05, 0.21)
  let s = summarize(t)
  assert_eq(s.labelled_duration, s.duration)
  assert_eq(s.coverage, 1.0)
  let u = 1L.reinterpret_as_double()
  let sparse = interval_tier("w", 0, 2 * u, [
    { start: 0, end: u, label: " ", },
    { start: u, end: 2 * u, label: "", },
  ])
  assert_eq(summarize(sparse).coverage, 0.5)
  assert_eq(
    summarize(point_tier("p", 0, 1, [{ time: 0.5, label: "A", }])).coverage,
    0.0,
  )
}

///|
test "measures: rank by endpoint differences before rounding, stable on ties" {
  assert_eq(longest_intervals(measured_pair(1.0e-17, 1, 2), 1)[0].label, "B")
  assert_eq(longest_intervals(measured_pair(-2, -1, -1.0e-17), 1)[0].label, "A")
  assert_eq(longest_intervals(measured_pair(0, 1, 2), 2).map(x => x.label), [
    "A", "B",
  ])
}

///|
test "labels: preserve NUL, CR, CRLF and leading FEFF in native round trips" {
  for label in ["a\u0000b", "a\rb", "a\r\nb", "\uFEFFfirst"] {
    let t = interval_tier("w", 0, 1, [{ start: 0, end: 1, label, }])
    let g = grid(0, 1, [t])
    assert_eq(parse_text(write_long(g)), g)
    assert_eq(parse_text(write_short(g)), g)
    assert_eq(parse_csv(write_csv(g)), g)
    assert_eq(parse_json(write_json(g)), g)
    assert_eq(parse_bytes(write_bytes(g)), g)
    assert_eq(parse_bytes(write_bytes(g, encoding=Utf16BE)), g)
  }
}

///|
test "measures: nearest-even coverage and subnormal rounding" {
  let half_ulp = 1.0 / 18014398509481984.0
  for (cut, want) in [(half_ulp, 0.5), (3 * half_ulp, 0.5000000000000002)] {
    let t = interval_tier("w", 0, 1, [
      { start: 0, end: cut, label: "A", },
      { start: cut, end: 0.5, label: "", },
      { start: 0.5, end: 1, label: "A", },
    ])
    assert_eq(summarize(t).coverage, want)
    assert_eq(label_statistics(t)[0].duration, want)
  }
  let u = 1L.reinterpret_as_double()
  for (cut, want) in [(u, 0.0), (3 * u, 2 * u), (5 * u, 2 * u)] {
    let t = interval_tier("w", 0, 2, [
      { start: 0, end: cut, label: "A", },
      { start: cut, end: 2, label: "", },
    ])
    assert_eq(summarize(t).coverage, want)
    assert_eq(summarize(t).labelled_duration, cut)
  }
}
