///|
test "JSON exchange is bounded versioned and rejects duplicate keys" {
  let g = sample()
  assert_eq(parse_json(write_json(g)), g)
  assert_eq(from_json(to_json(g)), g)
  assert_true(
    try {
      let _ = parse_json("{\"schema\":\"moontextgrid/1\",\"schema\":\"x\"}")
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      let _ = parse_json("{}")
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      let _ = from_json(to_json(g), limits={
        input_units: 1000,
        tokens: 1000,
        tiers: 2,
        entries: 2,
      })
      false
    } catch {
      _ => true
    },
  )
}

///|
test "JSON nesting includes the root and ignores escaped string delimiters" {
  let prefix = "{\"schema\":\"moontextgrid/1\",\"start\":0,\"end\":1,\"tiers\":[],\"meta\":"
  let mut nested = "\"\\\"[[[[[[[[[[[[[[[[[[[[{}]\\\\\""
  for _ in 0..<15 {
    nested = "[" + nested + "]"
  }
  assert_eq(parse_json(prefix + nested + "}"), grid(0, 1, []))
  assert_true(
    fails(fn() raise GridError {
      ignore(parse_json(prefix + "{\"child\":" + nested + "}}"))
    }),
  )
  assert_true(
    fails(fn() raise GridError { ignore(parse_json(prefix + "[}]}")) }),
  )
  assert_true(
    fails(fn() raise GridError {
      ignore(parse_json(prefix + "{\"a\":0,\"\\u0061\":1}}"))
    }),
  )
}
