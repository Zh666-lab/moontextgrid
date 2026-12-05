///|
test "agreement regression segmentation must not change constant-label kappa" {
  let whole = interval_tier("r", 0, 1, [{ start: 0, end: 1, label: "a", }])
  let split = interval_tier("h", 0, 1, [
    { start: 0, end: 0.01, label: "a", },
    { start: 0.01, end: 0.06, label: "a", },
    { start: 0.06, end: 1, label: "a", },
  ])
  let result = agreement(whole, split)
  assert_eq(result.kappa, None)
}

///|
test "agreement regression rare real disagreement is not rounded to undefined" {
  let small = 1.0e-20
  let r = interval_tier("r", 0, 1, [{ start: 0, end: 1, label: "a", }])
  let h = interval_tier("h", 0, 1, [
    { start: 0, end: small, label: "b", },
    { start: small, end: 1, label: "a", },
  ])
  assert_eq(agreement(r, h).kappa, Some(0.0))
}

///|
test "agreement regression fractional partitions preserve semantic equality" {
  let r = interval_tier("r", -4.1, 97.36, [
    { start: -4.1, end: 18.083008923573594, label: "a", },
    { start: 18.083008923573594, end: 97.36, label: "b", },
  ])
  let h = interval_tier("h", -4.1, 97.36, [
    { start: -4.1, end: -1.0767741158133828, label: "a", },
    { start: -1.0767741158133828, end: 4.720813958580562, label: "a", },
    { start: 4.720813958580562, end: 18.083008923573594, label: "a", },
    { start: 18.083008923573594, end: 38.70818782526754, label: "b", },
    { start: 38.70818782526754, end: 47.17334753096714, label: "b", },
    { start: 47.17334753096714, end: 86.42053893933361, label: "b", },
    { start: 86.42053893933361, end: 97.36, label: "b", },
  ])
  let a = agreement(r, h)
  let b = agreement(r, r)
  assert_eq(a, b)
  assert_eq(a.observed, 1.0)
  assert_eq(a.kappa, Some(1.0))
  assert_eq(agreement(h, r), a)
}

///|
test "agreement rare categories remain defined and distinct labels disagree" {
  for small in [1.0e-20, 1.0e-300, 5.0e-324] {
    let r = interval_tier("r", 0, 1, [
      { start: 0, end: small, label: "", },
      { start: small, end: 1, label: "语音", },
    ])
    assert_eq(agreement(r, r).kappa, Some(1.0))
    let flat = interval_tier("h", 0, 1, [{ start: 0, end: 1, label: "语音", }])
    assert_eq(agreement(r, flat).kappa, Some(0.0))
    assert_eq(agreement(flat, r).kappa, Some(0.0))
  }
  let r = interval_tier("r", 0, 1, [{ start: 0, end: 1, label: "a", }])
  let h = interval_tier("h", 0, 1, [{ start: 0, end: 1, label: "b", }])
  assert_eq(agreement(r, h).kappa, Some(0.0))
}

///|
test "agreement rejects point tiers malformed partitions and mismatched domains atomically" {
  let r = interval_tier("r", 0, 1, [{ start: 0, end: 1, label: "a", }])
  let original = copy_tier(r)
  let invalid = [
    Points("p", 0, 1, []),
    Intervals("g", 0, 1, [{ start: 0.5, end: 1, label: "a", }]),
    Intervals("d", 0, 2, [{ start: 0, end: 2, label: "a", }]),
  ]
  for h in invalid {
    assert_true(fails(fn() raise GridError { let _ = agreement(r, h) }))
    assert_true(fails(fn() raise GridError { let _ = agreement(h, r) }))
    assert_eq(r, original)
  }
}

///|
test "statistics coverage is a bounded measure without changing entry counts" {
  {
    let t = interval_tier("stats", -4.1, 97.36, [
      { start: -4.1, end: 28.929852595026155, label: "a", },
      { start: 28.929852595026155, end: 34.570079713680165, label: "a", },
      { start: 34.570079713680165, end: 47.8200386581063, label: "a", },
      { start: 47.8200386581063, end: 54.08905559416862, label: "b", },
      { start: 54.08905559416862, end: 82.05458373296082, label: "b", },
      { start: 82.05458373296082, end: 89.03008873933902, label: "b", },
      { start: 89.03008873933902, end: 97.36, label: "b", },
    ])
    assert_eq(summarize(t).coverage, 1.0)
    assert_eq(summarize(t).entries, 7)
  }
  let t = interval_tier("stats", -4.1, 97.36, [
    { start: -4.1, end: 47.8200386581063, label: "a", },
    { start: 47.8200386581063, end: 97.36, label: "b", },
  ])
  assert_eq(summarize(t).coverage, 1.0)
  assert_eq(summarize(t).entries, 2)
}

///|
test "agreement subnormal domains do not quantize chance disagreement" {
  for unit in [5.0e-324, 1.0e-320, 1.0e-308] {
    let end = 6.0 * unit
    let r = interval_tier("r", 0, end, [
      { start: 0, end: 2.0 * unit, label: "a", },
      { start: 2.0 * unit, end, label: "b", },
    ])
    let h = interval_tier("h", 0, end, [
      { start: 0, end: 2.0 * unit, label: "b", },
      { start: 2.0 * unit, end, label: "a", },
    ])
    let k = agreement(r, h).kappa.unwrap()
    assert_true(k > -0.800000000001 && k < -0.799999999999)
    assert_eq(agreement(h, r).kappa, Some(k))
    assert_eq(agreement(r, r).kappa, Some(1.0))
  }
}
