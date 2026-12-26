///|
test "Unicode separators keep interval labels and agreement independent of comments" {
  let reference = interval_tier("words", 0, 2, [
    { start: 0, end: 1, label: "A", },
    { start: 1, end: 2, label: "B", },
  ])
  for
    space in [
      "\t", "\u000b", "\u000c", " ", "\u0085", "\u00a0", "\u1680", "\u2000", "\u2001",
      "\u2002", "\u2003", "\u2004", "\u2005", "\u2006", "\u2007", "\u2008", "\u2009",
      "\u200a", "\u2028", "\u2029", "\u202f", "\u205f", "\u3000",
    ] {
    let src = "\"ooTextFile\" \"TextGrid\"\n0 2 <exists> 1\n\"IntervalTier\" \"words\" 0 2 2\n0 1 text =\{space}\"A\"\{space}! \"B\"\n1 2 \"B\""
    let grid = parse_text(src)
    assert_eq(grid.tiers[0], reference)
    let score = agreement(reference, grid.tiers[0])
    assert_eq(score.observed, 1.0)
    assert_eq(score.kappa, Some(1.0))
    assert_eq(document_to_grid(parse_document(src)).grid, grid)
    assert_eq(parse_text(write_short(grid)), grid)
  }
}

///|
test "Unicode separators do not substitute commented point times and marks" {
  let src = "\"ooTextFile\" \"TextGrid\"\n0 1 <exists> 1\n\"TextTier\" \"points\" 0 1 1\nnumber =\u30000.25\u3000! 0.75\r\nmark =\u00a0\"A\"\u00a0! \"B\""
  let expected = point_tier("points", 0, 1, [{ time: 0.25, label: "A", }])
  let grid = parse_text(src)
  assert_eq(grid.tiers[0], expected)
  for encoding in [Utf8, Utf16LE, Utf16BE] {
    let bytes = encode_text(src, encoding~)
    assert_eq(parse_bytes(bytes), grid)
    assert_eq(document_to_grid(parse_document_bytes(bytes)).grid, grid)
  }
}

///|
test "Unicode boundaries isolate flags and counts but preserve annotation contents" {
  let src = "\uFEFF\"ooTextFile\"\u2009\"TextGrid\"\u202f0\u30001\u1680<exists>\u205f1\u2000\"TextTier\"\u200a\"p\"\u20070\u20041\u20031\u2005.5\u3000\"\u3000!\u00a0\"\"x\"\"\u202f\""
  let expected = point_tier("p", 0, 1, [
    { time: 0.5, label: "\u3000!\u00a0\"x\"\u202f", },
  ])
  let limits = { ..default_limits(), tokens: 13, }
  assert_eq(parse_text(src, limits~).tiers[0], expected)
  assert_true(
    try {
      ignore(parse_text(src, limits={ ..limits, tokens: 12, }))
      false
    } catch {
      _ => true
    },
  )
  assert_eq(tokenize("! skip\u2028\"B\"\u2029 3\r\n\"A\"", limits)[0].text, "A")
  assert_true(
    try {
      ignore(tokenize("0.1s\u3000! 1", limits))
      false
    } catch {
      _ => true
    },
  )
}
