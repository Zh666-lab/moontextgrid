///|
/// Apply an increasing affine map around a chosen origin.
/// Finite overflow and precision-induced collapsed intervals are rejected.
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
  let f = fn(t : Double) {
    // For unit scale the origin cancels exactly. Subtracting and adding a
    // large origin first can destroy a small timestamp, even for the identity.
    if factor == 1.0 {
      t + offset
    } else {
      origin + (t - origin) * factor + offset
    }
  }
  let a = f(g.start)
  let b = f(g.end)
  span(a, b)
  let tiers : Array[Tier] = []
  for t in g.tiers {
    match t {
      Intervals(n, _, _, xs) =>
        tiers.push(
          interval_tier(
            n,
            a,
            b,
            xs.map(fn(x) {
              { start: f(x.start), end: f(x.end), label: x.label, }
            }),
          ),
        )
      Points(n, _, _, xs) =>
        tiers.push(map_point_times(n, xs, g.start, g.end, a, b, f))
    }
  }
  grid(a, b, tiers)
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
/// Rebase the grid without changing durations.
pub fn rebase(g : Grid, new_start : Double) -> Grid raise GridError {
  validate(g)
  guard finite(new_start) else { raise Invalid("nonfinite target origin") }
  if new_start == g.start {
    return copy_grid(g)
  }
  let f = fn(t : Double) { new_start + (t - g.start) }
  let end = f(g.end)
  let tiers : Array[Tier] = []
  for t in g.tiers {
    match t {
      Intervals(n, _, _, xs) =>
        tiers.push(
          interval_tier(
            n,
            new_start,
            end,
            xs.map(fn(x) {
              { start: f(x.start), end: f(x.end), label: x.label, }
            }),
          ),
        )
      Points(n, _, _, xs) =>
        tiers.push(map_point_times(n, xs, g.start, g.end, new_start, end, f))
    }
  }
  grid(new_start, end, tiers)
}

///|
// An interior event that rounds to an endpoint is no longer distinguishable
// from a real seam point. Reject it before concatenation could discard it.
fn map_point_times(
  name : String,
  xs : Array[Point],
  start : Double,
  end : Double,
  mapped_start : Double,
  mapped_end : Double,
  f : (Double) -> Double,
) -> Tier raise GridError {
  let out : Array[Point] = []
  for x in xs {
    let time = f(x.time)
    guard (x.time == start || time > mapped_start) &&
      (x.time == end || time < mapped_end) else {
      raise Invalid("point collapsed onto a domain endpoint")
    }
    out.push({ time, label: x.label, })
  }
  point_tier(name, mapped_start, mapped_end, out)
}
