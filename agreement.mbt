///|
#derive(Debug, Eq)
pub(all) struct Confusion {
  reference : String
  hypothesis : String
  duration : Double
}

///|
#derive(Debug, Eq)
pub(all) struct Agreement {
  duration : Double
  matching_duration : Double
  observed : Double
  expected : Double
  kappa : Double?
  confusion : Array[Confusion]
}

///|
/// Time-weighted categorical agreement over identical domains, including silence.
/// Adjacent equal labels are one semantic run, regardless of interval splitting.
/// Kappa is None only when both tiers have the same single constant label.
/// Near chance=1, displayed observed/expected can round to 1; kappa is computed
/// from exact measures, not by subtracting those rounded probabilities.
pub fn agreement(
  reference : Tier,
  hypothesis : Tier,
) -> Agreement raise GridError {
  // Canonicalize before any arithmetic: equivalent refinements must take the
  // same numerical path. coalesce validates and rejects non-interval tiers.
  let reference = coalesce(reference)
  let hypothesis = coalesce(hypothesis)
  let (a, b) = tier_bounds(reference)
  guard tier_bounds(hypothesis) == (a, b) else {
    raise Invalid("agreement domains differ")
  }
  let total = measure(a, b)
  let zero = dyadic(0)
  let reference_counts : Map[String, Dyadic] = Map([])
  let hypothesis_counts : Map[String, Dyadic] = Map([])
  let cells : Map[(String, String), Dyadic] = Map([])
  let order : Array[(String, String)] = []
  let mut matching = zero
  for x in overlaps(reference, hypothesis) {
    let d = measure(x.start, x.end)
    reference_counts[x.left] = reference_counts
      .get(x.left)
      .unwrap_or(zero)
      .plus(d)
    hypothesis_counts[x.right] = hypothesis_counts
      .get(x.right)
      .unwrap_or(zero)
      .plus(d)
    if x.left == x.right {
      matching = matching.plus(d)
    }
    let pair = (x.left, x.right)
    if !cells.contains(pair) {
      order.push(pair)
    }
    cells[pair] = cells.get(pair).unwrap_or(zero).plus(d)
  }
  // Clear both probability denominators before subtraction:
  // kappa = (matching * total - chance) / (total^2 - chance).
  let mut chance = zero
  for label, r in reference_counts {
    if hypothesis_counts.get(label) is Some(h) {
      chance = chance.plus(r.times(h))
    }
  }
  let square = total.times(total)
  let denominator = square.minus(chance)
  let kappa = if denominator.m == 0N {
    None
  } else {
    Some(matching.times(total).minus(chance).ratio(denominator))
  }
  let duration = total.rounded()
  let matching_duration = matching.rounded()
  let observed = matching.ratio(total)
  let expected = chance.ratio(square)
  let confusion = order.map(fn(pair) {
    let (r, h) = pair
    { reference: r, hypothesis: h, duration: cells[pair].rounded(), }
  })
  { duration, matching_duration, observed, expected, kappa, confusion, }
}

///|
pub extend Confusion with Eq::{equal, not_equal}

///|
pub extend Confusion with @debug.Debug::{to_repr}

///|
pub extend Agreement with Eq::{equal, not_equal}

///|
pub extend Agreement with @debug.Debug::{to_repr}
