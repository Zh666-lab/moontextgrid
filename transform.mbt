///|
/// Apply origin + (time - origin) * factor + offset, rounding only the result.
/// Reject overflow and distinct source times that coincide after rounding.
pub fn affine(
  g : Grid,
  origin : Double,
  factor : Double,
  offset : Double,
) -> Grid raise GridError {
  validate(g)
  guard finite(origin) && finite(factor) && factor > 0 && finite(offset) else {
    raise Invalid("invalid affine parameters")
  }
  if factor == 1 {
    return map_timeline(g, fn(t) { t + offset })
  }
  if origin == 0 && offset == 0 {
    return map_timeline(g, fn(t) { t * factor })
  }
  let k = dyadic(factor)
  let intercept = dyadic(origin)
    .plus(dyadic(-origin).times(k))
    .plus(dyadic(offset))
  map_timeline(g, fn(t) { dyadic(t).times(k).plus(intercept).rounded() })
}

///|
pub fn shift(g : Grid, offset : Double) -> Grid raise GridError {
  affine(g, 0, 1, offset)
}

///|
/// Stretch around the grid start, retaining that start exactly.
pub fn scale(g : Grid, factor : Double) -> Grid raise GridError {
  affine(g, g.start, factor, 0)
}

///|
/// Rebase the grid without first rounding the translation or elapsed time.
pub fn rebase(g : Grid, new_start : Double) -> Grid raise GridError {
  validate(g)
  guard finite(new_start) else { raise Invalid("nonfinite target origin") }
  if new_start == g.start {
    return copy_grid(g)
  }
  if new_start == 0 {
    return map_timeline(g, fn(t) { t - g.start })
  }
  if g.start == 0 {
    return map_timeline(g, fn(t) { t + new_start })
  }
  let delta = dyadic(new_start).plus(dyadic(-g.start))
  map_timeline(g, fn(t) { dyadic(t).plus(delta).rounded() })
}

///|
// An increasing map rounded once is monotone. Detect loss of strict order
// globally, not just within one tier, so two different boundaries cannot be
// reported as an exact match. Endpoints and signed zeros use the same rule.
fn map_timeline(g : Grid, f : (Double) -> Double) -> Grid raise GridError {
  let seen : Map[Int64, Double] = Map([])
  let mapped = fn(t : Double) -> Double raise GridError {
    let y = f(t)
    guard finite(y) else { raise Invalid("nonfinite mapped time") }
    let key = if y == 0 { 0L } else { y.reinterpret_as_int64() }
    match seen.get(key) {
      Some(old) =>
        if old != t {
          raise Invalid("distinct times collapsed after transformation")
        }
      None => seen[key] = t
    }
    y
  }
  let a = mapped(g.start)
  let b = mapped(g.end)
  span(a, b)
  let tiers : Array[Tier] = []
  for tier in g.tiers {
    match tier {
      Intervals(n, _, _, xs) => {
        let out : Array[Interval] = []
        let mut start = a
        for x in xs {
          let end = mapped(x.end)
          out.push({ start, end, label: x.label, })
          start = end
        }
        tiers.push(interval_tier(n, a, b, out))
      }
      Points(n, _, _, xs) => {
        let out : Array[Point] = []
        for x in xs {
          out.push({ time: mapped(x.time), label: x.label, })
        }
        tiers.push(point_tier(n, a, b, out))
      }
    }
  }
  grid(a, b, tiers)
}
