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

///|
test "dot-prefixed display words leave TextGrid data intact" {
  let header = "File type = \"ooTextFile\"\nObject class = \"TextGrid\"\n\nxmin = 0\nxmax = 2\n"
  let tiers =
    #|tiers? <exists>
    #|size = 1
    #|item []:
    #|item [1]:
    #|class = "IntervalTier"
    #|name = "words"
    #|xmin = 0
    #|xmax = 2
    #|intervals: size = 1
    #|intervals [1]:
    #|xmin = 0
    #|xmax = 2
    #|text = "OK"
    #|
  assert_eq(numeric_sample("0 .01s 2"), numeric_sample("0 2"))
  let doc = parse_document(header + tiers)
  let grid = parse_text(header + tiers)
  for
    note in [
      "frame step = .1s\n", "frames every .01s\r\n", "source = .1.wav\r", ".3-s\t.25ms .2秒 ",
      "! frame step = .1s\n",
    ] {
    let input = header + note + tiers
    assert_eq(parse_document(input), doc)
    assert_eq(parse_text(input), grid)
    for encoding in [Utf8, Utf16LE, Utf16BE] {
      let bytes = encode_text(input, encoding~)
      assert_eq(parse_document_bytes(bytes), doc)
      assert_eq(parse_bytes(bytes), grid)
    }
  }
}

///|
test "dot-prefixed words cannot supply missing times or conceal other tokens" {
  for bad in [".1s", "0.1s", "+.1s", "-.1s", ".1e", ".1e-", ".1.2", ".1e-400"] {
    assert_true(fails(fn() raise GridError { ignore(tiny_text(bad)) }))
  }
  for d in ["0 xmax = .1s", "0 2 .1s! 99", "0 2 .1s 0.1s"] {
    assert_true(fails(fn() raise GridError { ignore(numeric_sample(d)) }))
  }
  assert_eq(tiny_text(".5"), tiny_text("0.5"))
  assert_eq(tiny_text(".5e-1"), tiny_text("0.05"))
}

///|
test "dot-prefixed display words never consume data token slots" {
  let limits = { ..default_limits(), tokens: 2, }
  let ts = tokenize(".01s 1 .1s \".1s\" .1s", limits)
  assert_eq(ts.length(), 2)
  assert_eq(ts[0].text, "1")
  assert_true(ts[1].quoted)
  assert_eq(ts[1].text, ".1s")
  assert_true(
    fails(fn() raise GridError { ignore(tokenize(".1s 1 2 3", limits)) }),
  )
}

///|
fn zeroes(n : Int32) -> String {
  let b = StringBuilder()
  for _ in 0..<n {
    b.write_char('0')
  }
  b.to_string()
}

///|
test "Long times reject clipped exponents in all importers" {
  let z = zeroes(65536)
  for
    s in [
      "0.\{z}1e655360",
      "0.\{z}1e655369",
      "0.\{z}1e655370",
      "1\{z}e-655360",
      "0.\{z}1e+65537x",
      "0.\{z}1e+",
      "0.\{z}.1e65537",
    ] {
    assert_true(fails(fn() raise GridError { ignore(tiny_text(s)) }))
    assert_true(fails(fn() raise GridError { ignore(tiny_csv(s)) }))
    assert_true(fails(fn() raise GridError { ignore(tiny_json(s)) }))
  }
  let text = "\"ooTextFile\" \"TextGrid\" 0 1 <exists> 1 \"TextTier\" \"p\" 0 1 1 0.\{z}1e655360 \"a\""
  assert_true(fails(fn() raise GridError { ignore(parse_document(text)) }))
  assert_true(
    fails(fn() raise GridError {
      ignore(parse_bytes(encode_text(text, encoding=Utf16BE)))
    }),
  )
}

///|
test "Long times preserve exact cancellation, zero, subnormals and rounding" {
  let z = zeroes(65536)
  let tie = "0.500000000000000055511151231257827021181583404541015625"
  for
    pair in [
      ("0.\{z}1e65536", "0.1"),
      ("0.\{z}1E+65537", "1"),
      ("0.\{z}0e655360", "0"),
      ("1\{z}e-65536", "1"),
      ("0.\{z}5e65213", "5e-324"),
      ("0.\{z}\{zeroes(589824)}1e655360", "0.1"),
      ("\{tie}\{z}", "0.5"),
      ("\{tie}\{z}1", "0.5000000000000001"),
    ] {
    let (s, expected) = pair
    let g = tiny_text(expected)
    assert_eq(tiny_text(s), g)
    assert_eq(tiny_csv(s), g)
    assert_eq(tiny_json(s), g)
  }
}

///|
test "Long JSON exponents keep real interval boundaries and agreement" {
  let prefix = "0.\{zeroes(100000)}"
  let a = "\{prefix}1e100001"
  let s = "{\"schema\":\"moontextgrid/1\",\"start\":0,\"end\":2,\"tiers\":[{\"kind\":\"interval\",\"name\":\"x\",\"start\":0,\"end\":2,\"entries\":[[0,\{a},\"A\"],[\{a},2,\"B\"]]}]}"
  let base = interval_tier("x", 0, 2, [
    { start: 0, end: 1, label: "A", },
    { start: 1, end: 2, label: "B", },
  ])
  let actual = parse_json(s).tiers[0]
  assert_eq(agreement(base, actual).kappa, Some(1.0))
  assert_eq(match_boundaries(base, actual, 0).f1, 1.0)
  assert_eq(actual, base)
  assert_eq(tiny_json(a), tiny_text("1"))
  assert_eq(tiny_json("1\{zeroes(100001)}e-100001"), tiny_csv("1"))
  assert_true(
    fails(fn() raise GridError { ignore(tiny_json("\{prefix}2e100309")) }),
  )
}
