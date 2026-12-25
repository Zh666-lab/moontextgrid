///|
// Represent time measures exactly, including the endpoint subtraction. A
// rounded difference can already have lost the entire rare class.
fn measure(start : Double, end : Double) -> Dyadic {
  dyadic(end).plus(dyadic(-start))
}

///|
fn Dyadic::minus(x : Dyadic, y : Dyadic) -> Dyadic {
  x.plus({ m: -y.m, exp: y.exp, })
}

///|
// Divide by a positive exact measure. Retain at least 55 significant bits:
// one rounding bit and at least one sticky bit beyond binary64's 53. Fold
// any remaining fraction into the low bit, so rounded() handles exact ties
// and subnormals without double rounding. Never convert either operand first.
fn Dyadic::ratio(x : Dyadic, y : Dyadic) -> Double {
  if x.m == 0N {
    return 0
  }
  let mag = x.m.abs()
  let shift = 55 + y.m.bit_length() - mag.bit_length()
  let a = if shift > 0 { mag << shift } else { mag }
  let b = if shift < 0 { y.m << -shift } else { y.m }
  let q = a / b
  let sticky = if (q.to_int64() & 1L) == 0L && q * b != a { q + 1N } else { q }
  let result : Dyadic = {
    m: if x.m < 0N {
      -sticky
    } else {
      sticky
    },
    exp: x.exp - y.exp - shift,
  }
  result.rounded()
}
