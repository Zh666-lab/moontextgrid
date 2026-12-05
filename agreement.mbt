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
// Compute x*y/duration without overflowing x*y or first underflowing x/duration.
fn agreement_product(x : Double, y : Double, duration : Double) -> Double {
  if x < y {
    x * (y / duration)
  } else {
    y * (x / duration)
  }
}

///|
/// Time-weighted categorical agreement over identical domains, including silence.
/// Adjacent equal labels are one semantic run, regardless of interval splitting.
/// Kappa is None only when both tiers have the same single constant label.
/// Near chance=1, displayed observed/expected can round to 1; kappa is computed
/// from disagreement measures, not by subtracting those rounded probabilities.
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
  let duration = b - a
  // Enlarge sub-unit measures before marginal products: a subnormal domain
  // must not quantize chance disagreement down to a few representable ticks.
  // Do not shrink large domains: their smallest real categories must survive.
  let weight_scale = if duration < 1.0 { duration } else { 1.0 }
  let weight_duration = duration / weight_scale
  let reference_counts : Map[String, TimeSum] = Map([])
  let hypothesis_counts : Map[String, TimeSum] = Map([])
  let cells : Map[(String, String), TimeSum] = Map([])
  let order : Array[(String, String)] = []
  let labels : Array[String] = []
  let matching = time_sum(duration)
  let mismatching = time_sum(weight_duration)
  for x in overlaps(reference, hypothesis) {
    let d = x.end - x.start
    for label in [x.left, x.right] {
      if !reference_counts.contains(label) {
        labels.push(label)
        reference_counts[label] = time_sum(weight_duration)
        hypothesis_counts[label] = time_sum(weight_duration)
      }
    }
    let weight = d / weight_scale
    reference_counts[x.left].add(weight)
    hypothesis_counts[x.right].add(weight)
    if x.left == x.right {
      matching.add(d)
    } else {
      mismatching.add(weight)
    }
    let pair = (x.left, x.right)
    if !cells.contains(pair) {
      order.push(pair)
      cells[pair] = time_sum(duration)
    }
    cells[pair].add(d)
  }
  let chance_matching = time_sum(1.0)
  let chance_mismatching = time_sum(weight_duration)
  let prefix_reference = time_sum(weight_duration)
  let prefix_hypothesis = time_sum(weight_duration)
  // All off-diagonal marginal products in O(number of labels), without 1-pe.
  // Prefix products count each ordered unequal-label pair exactly once.
  for label in labels {
    let r = reference_counts[label].total
    let h = hypothesis_counts[label].total
    chance_matching.add(r / weight_duration * (h / weight_duration))
    chance_mismatching.add(
      agreement_product(r, prefix_hypothesis.total, weight_duration),
    )
    chance_mismatching.add(
      agreement_product(h, prefix_reference.total, weight_duration),
    )
    prefix_reference.add(r)
    prefix_hypothesis.add(h)
  }
  let matching_duration = if mismatching.total == 0.0 {
    duration
  } else {
    matching.total
  }
  let observed = matching_duration / duration
  let expected = chance_matching.total
  let kappa = if labels.length() == 1 {
    None
  } else {
    Some(1.0 - mismatching.total / chance_mismatching.total)
  }
  let confusion = order.map(fn(pair) {
    let (r, h) = pair
    { reference: r, hypothesis: h, duration: cells[pair].total, }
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
