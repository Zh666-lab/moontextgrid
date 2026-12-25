///|
// Finite binary64 = mantissa * 2^exponent. Keep all bits through cancellation;
// neither a decimal tolerance nor intermediate floating-point rounding is safe
// for timestamps that will be compared exactly at cuts or shared boundaries.
priv struct Dyadic {
  m : @bigint.BigInt
  exp : Int32
}

///|
fn dyadic(x : Double) -> Dyadic {
  let bits = x.reinterpret_as_int64()
  let raw = ((bits >> 52) & 2047L).to_int()
  let fraction = bits & 0x000fffffffffffffL
  let sig = if raw == 0 { fraction } else { fraction + (1L << 52) }
  {
    m: @bigint.BigInt::from_int64(if x < 0 { -sig } else { sig }),
    exp: if raw == 0 {
      -1074
    } else {
      raw - 1075
    },
  }
}

///|
fn Dyadic::plus(x : Dyadic, y : Dyadic) -> Dyadic {
  if x.m == 0N {
    return y
  }
  if y.m == 0N {
    return x
  }
  let exp = if x.exp < y.exp { x.exp } else { y.exp }
  { m: (x.m << (x.exp - exp)) + (y.m << (y.exp - exp)), exp, }
}

///|
fn Dyadic::times(x : Dyadic, y : Dyadic) -> Dyadic {
  { m: x.m * y.m, exp: x.exp + y.exp, }
}

///|
// Round once to nearest, ties to even. The smallest representable step is
// 2^-1074. Adding the significand supplies the implicit bit and any carry,
// including at the subnormal/normal transition and the overflow threshold.
fn Dyadic::rounded(x : Dyadic) -> Double {
  if x.m == 0N {
    return 0
  }
  let mag = x.m.abs()
  let excess = mag.bit_length() - 53
  let drop = if excess > -1074 - x.exp { excess } else { -1074 - x.exp }
  let e = x.exp + drop
  let mut q = if drop > 0 {
    let kept = mag >> drop
    let rem = mag - (kept << drop)
    let half = 1N << (drop - 1)
    let high = kept.to_int64()
    if rem > half || (rem == half && (high & 1L) != 0L) {
      high + 1L
    } else {
      high
    }
  } else {
    (mag << -drop).to_int64()
  }
  if e > 971 {
    q = 0x7ff0000000000000L
  } else {
    q = q + ((e + 1074).to_int64() << 52)
  }
  let v = q.reinterpret_as_double()
  if x.m < 0N {
    -v
  } else {
    v
  }
}
