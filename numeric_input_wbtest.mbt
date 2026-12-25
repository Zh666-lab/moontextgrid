///|
fn numeric_sample(domain : String) -> Grid raise GridError {
  parse_text(
    "\"ooTextFile\" \"TextGrid\" \{domain}\n<exists> 1 \"TextTier\" \"p\" 0 2 1 1 \"a\"",
  )
}

///|
test "Praat display labels do not become exponents or decimal times" {
  for
    d in ["s = 0 e = 2", "s = 0 E = 2", "0 2 e1 . ...", "0 2 ! 99", "+0.0 2E+0"] {
    assert_eq(numeric_sample(d), numeric_sample("0 2"))
  }
}

///|
test "embedded bangs do not hide data and numeric debris is rejected" {
  for
    d in [
      "0 2 x! 99", "0 2 note! 99", "0 2 0.1s", "0 2 -", "0 2 1e", "0 2 1.2.3",
    ] {
    assert_true(fails(fn() raise GridError { ignore(numeric_sample(d)) }))
  }
}

///|
fn tiny_text(s : String) -> Grid raise GridError {
  parse_text(
    "\"ooTextFile\" \"TextGrid\" 0 1 <exists> 1 \"TextTier\" \"p\" 0 1 1 \{s} \"a\"",
  )
}

///|
fn tiny_csv(s : String) -> Grid raise GridError {
  parse_csv(
    "record,tier,name,start,end,label\ngrid,,,0,1,\npoint-tier,0,p,0,1,\npoint,0,,\{s},\{s},a\n",
  )
}

///|
fn tiny_json(s : String) -> Grid raise GridError {
  parse_json(
    "{\"schema\":\"moontextgrid/1\",\"start\":0,\"end\":1,\"tiers\":[{\"kind\":\"point\",\"name\":\"p\",\"start\":0,\"end\":1,\"entries\":[[\{s},\"a\"]]}]}",
  )
}

///|
test "no silent nonzero time underflow in TextGrid, CSV or JSON" {
  for s in ["1e-400", "1e-325", "-9E-600"] {
    assert_true(fails(fn() raise GridError { ignore(tiny_text(s)) }))
    assert_true(fails(fn() raise GridError { ignore(tiny_csv(s)) }))
    assert_true(fails(fn() raise GridError { ignore(tiny_json(s)) }))
  }
}

///|
test "zero mantissas and representable subnormal timestamps stay valid" {
  for s in ["0.0e-400", "-0E+5", "5e-324", "1e-20"] {
    let g = tiny_text(s)
    assert_eq(tiny_csv(s), g)
    assert_eq(tiny_json(s), g)
    if s == "5e-324" {
      assert_eq(
        points_between(g.tiers[0], 0, 1)[0].time.reinterpret_as_int64(),
        1L,
      )
    }
  }
}
