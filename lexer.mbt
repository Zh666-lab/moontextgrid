///|
/// Token locations use UTF-16 code-unit offsets, as MoonBit String indexing does.
priv struct Token {
  text : String
  quoted : Bool
}

///|
fn whitespace(c : UInt16) -> Bool {
  // Praat separates free-standing values and comments on Unicode whitespace.
  // A BOM is also accepted. Only CR/LF terminate a comment, not all separators.
  if c <= 32 {
    c == 32 || (c >= 9 && c <= 13)
  } else {
    c == 0x0085 ||
    c == 0x00A0 ||
    c == 0x1680 ||
    (c >= 0x2000 && c <= 0x200A) ||
    c == 0x2028 ||
    c == 0x2029 ||
    c == 0x202F ||
    c == 0x205F ||
    c == 0x3000 ||
    c == 0xFEFF
  }
}

///|
fn numeric_char(c : UInt16) -> Bool {
  (c >= 48 && c <= 57) || c == 43 || c == 45 || c == 46 || c == 69 || c == 101
}

///|
fn tokenize(text : String, limits : Limits) -> Array[Token] raise GridError {
  guard limits.input_units > 0 &&
    limits.tokens > 0 &&
    limits.tiers >= 0 &&
    limits.entries >= 0 else {
    raise Invalid("invalid resource limits")
  }
  guard text.length() <= limits.input_units else {
    raise Invalid("input budget exceeded")
  }
  let out : Array[Token] = []
  let mut i = 0
  while i < text.length() {
    let c = text[i]
    if c == 33 && (i == 0 || whitespace(text[i - 1])) {
      while i < text.length() && text[i] != 10 && text[i] != 13 {
        i += 1
      }
    } else if c == 34 && (i == 0 || whitespace(text[i - 1])) {
      i += 1
      let b = StringBuilder()
      let mut segment = i
      let mut closed = false
      while i < text.length() {
        if text[i] == 34 {
          b.write_string(text[segment:i].to_owned())
          if i + 1 < text.length() && text[i + 1] == 34 {
            b.write_string("\"")
            i += 2
            segment = i
          } else {
            i += 1
            closed = true
            break
          }
        } else {
          i += 1
        }
      }
      guard closed else { raise Invalid("unterminated quoted string") }
      guard i == text.length() || whitespace(text[i]) else {
        raise Invalid("quoted string must stand free")
      }
      out.push({ text: b.to_string(), quoted: true, })
    } else if (i == 0 || whitespace(text[i - 1])) &&
      (
        (c >= 48 && c <= 57) ||
        c == 43 ||
        c == 45 ||
        c == 60 ||
        (
          c == 46 &&
          i + 1 < text.length() &&
          text[i + 1] >= 48 &&
          text[i + 1] <= 57
        )
      ) {
      // Keep standalone decimals like `.5` as data, but not display words
      // like `.1s`. A digit or sign at the start commits to numeric validation.
      let start = i
      let mut display_word = false
      while i < text.length() && !whitespace(text[i]) {
        if c != 60 && !numeric_char(text[i]) {
          guard c == 46 else { raise Invalid("invalid numeric token") }
          display_word = true
        }
        i += 1
      }
      if display_word {
        continue
      }
      let word = text[start:i].to_owned()
      guard c != 60 || word == "<exists>" || word == "<absent>" else {
        raise Invalid("unexpected enumeration")
      }
      out.push({ text: word, quoted: false, })
    } else {
      i += 1
    }
    guard out.length() <= limits.tokens else {
      raise Invalid("token budget exceeded")
    }
  }
  out
}

///|
priv struct Reader {
  tokens : Array[Token]
  mut pos : Int32
}

///|
fn Reader::take(self : Reader) -> Token raise GridError {
  guard self.pos < self.tokens.length() else {
    raise Invalid("unexpected end of TextGrid")
  }
  let t = self.tokens[self.pos]
  self.pos += 1
  t
}

///|
fn Reader::string(self : Reader) -> String raise GridError {
  let t = self.take()
  guard t.quoted else { raise Invalid("expected quoted string") }
  t.text
}

///|
fn Reader::number(self : Reader) -> Double raise GridError {
  let t = self.take()
  guard !t.quoted else { raise Invalid("expected unquoted time") }
  parse_time_literal(t.text, "invalid time number")
}

///|
// A long mantissa can cancel an equally large exponent. A converter that
// caps the exponent before combining them may silently return a finite,
// nonzero value even when the original literal is far out of range.
// Syntax has already been checked by the input parser. Count the power of
// the first nonzero digit without constructing an unbounded integer.
fn check_decimal_order(s : String) -> Unit raise GridError {
  let mut order = 0L
  let mut fraction = false
  let mut significant = false
  let mut in_exponent = false
  let mut negative = false
  let mut exponent = 0L
  // Beyond this, even shifting by the entire mantissa cannot restore range.
  let limit = s.length().to_int64() + 324L
  for c in s.iter() {
    if c == 'e' || c == 'E' {
      in_exponent = true
    } else if c == '.' {
      fraction = true
    } else if in_exponent && c == '-' {
      negative = true
    } else if c >= '0' && c <= '9' {
      if in_exponent {
        if exponent < limit {
          exponent = exponent * 10L + (c.to_int() - 48).to_int64()
        }
      } else {
        if fraction && !significant {
          order -= 1L
        } else if !fraction && significant {
          order += 1L
        }
        significant = significant || c != '0'
      }
    }
  }
  let adjusted = if negative { order - exponent } else { order + exponent }
  // The converter still decides rounding at both edge orders.
  guard !significant || (adjusted >= -324L && adjusted <= 308L) else {
    raise Invalid("timestamp out of range")
  }
}

///|
// A nonzero mantissa rounded to zero can turn an event into a seam point.
// Do not mistake exponent digits in an actual zero (0e-400) for the mantissa.
fn parse_time_literal(s : String, message : String) -> Double raise GridError {
  let x = @string.parse_double(s[:]) catch { _ => raise Invalid(message) }
  guard finite(x) else { raise Invalid("nonfinite time") }
  if x != 0 && s.length() > 324 {
    check_decimal_order(s)
  }
  if x == 0 {
    for c in s.iter() {
      if c == 'e' || c == 'E' {
        break
      }
      if c >= '1' && c <= '9' {
        raise Invalid("nonzero timestamp underflow")
      }
    }
  }
  x
}

///|
fn Reader::count(self : Reader, maximum : Int32) -> Int32 raise GridError {
  let t = self.take()
  guard !t.quoted &&
    !t.text.is_empty() &&
    t.text.iter().all(fn(c) { c >= '0' && c <= '9' }) else {
    raise Invalid("expected nonnegative decimal count")
  }
  let mut n = 0
  for c in t.text.iter() {
    let digit = c.to_int() - 48
    guard n <= (maximum - digit) / 10 && digit <= maximum else {
      raise Invalid("count budget exceeded")
    }
    n = n * 10 + digit
  }
  guard n <= maximum else { raise Invalid("count budget exceeded") }
  n
}
