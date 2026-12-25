///|
#derive(Debug, Eq)
pub(all) struct LabelStat {
  label : String
  duration : Double
  entries : Int32
}

///|
#derive(Debug, Eq)
pub(all) struct TierSummary {
  name : String
  duration : Double
  entries : Int32
  labelled_entries : Int32
  labelled_duration : Double
  coverage : Double
}

///|
/// First-occurrence label ordering is deterministic, including the empty label.
/// Points contribute entry counts and zero duration.
pub fn label_statistics(t : Tier) -> Array[LabelStat] raise GridError {
  validate_tier(t)
  let order : Array[String] = []
  let counts : Map[String, Int32] = Map([])
  let zero = dyadic(0)
  let durations : Map[String, Dyadic] = Map([])
  let add = fn(label : String, duration : Dyadic) {
    if !counts.contains(label) {
      order.push(label)
    }
    counts[label] = counts.get(label).unwrap_or(0) + 1
    durations[label] = durations.get(label).unwrap_or(zero).plus(duration)
  }
  match t {
    Intervals(_, _, _, xs) =>
      for x in xs {
        add(x.label, measure(x.start, x.end))
      }
    Points(_, _, _, xs) =>
      for x in xs {
        add(x.label, zero)
      }
  }
  order.map(fn(label) {
    { label, duration: durations[label].rounded(), entries: counts[label], }
  })
}

///|
/// Empty string alone counts as unlabelled; whitespace is a meaningful label.
/// Point tiers report zero duration coverage, not an invented continuous span.
pub fn summarize(t : Tier) -> TierSummary raise GridError {
  validate_tier(t)
  let (a, b) = tier_bounds(t)
  // Do not sum already-rounded per-label totals, even for partial coverage.
  let mut labelled_entries = 0
  let mut labelled = dyadic(0)
  let entries = match t {
    Intervals(_, _, _, xs) => {
      for x in xs {
        if x.label != "" {
          labelled_entries += 1
          labelled = labelled.plus(measure(x.start, x.end))
        }
      }
      xs.length()
    }
    Points(_, _, _, xs) => {
      for x in xs {
        if x.label != "" {
          labelled_entries += 1
        }
      }
      xs.length()
    }
  }
  let labelled_duration = labelled.rounded()
  let coverage = labelled.ratio(measure(a, b))
  {
    name: tier_name(t),
    duration: b - a,
    entries,
    labelled_entries,
    labelled_duration,
    coverage,
  }
}

///|
// FastTwoSum for end + (-start), with the larger magnitude first. Both
// inputs and the rounded span are finite by validation. Compare the part
// lost in the subtraction only if the rounded spans tie.
fn length_residual(x : Interval, span : Double) -> Double {
  if x.end.abs() >= x.start.abs() {
    -x.start - (span - x.end)
  } else {
    x.end - (span + x.start)
  }
}

///|
fn longer(x : Interval, y : Interval) -> Bool {
  let a = x.end - x.start
  let b = y.end - y.start
  a > b || (a == b && length_residual(x, a) > length_residual(y, b))
}

///|
/// Longest labelled intervals first, retaining source order for equal duration.
/// Insertion into a bounded result keeps memory O(limit), useful for corpus review.
pub fn longest_intervals(
  t : Tier,
  limit : Int32,
  include_empty~ : Bool = false,
) -> Array[Interval] raise GridError {
  validate_tier(t)
  guard limit >= 0 && limit <= 100000 else {
    raise Invalid("invalid result limit")
  }
  match t {
    Points(_, _, _, _) => raise Invalid("expected interval tier")
    Intervals(_, _, _, xs) => {
      let out : Array[Interval] = []
      for x in xs {
        if (include_empty || x.label != "") && limit > 0 {
          // Upper bound inserts after true ties, preserving original order.
          let mut position = 0
          let mut hi = out.length()
          while position < hi {
            let mid = (position + hi) / 2
            if longer(x, out[mid]) {
              hi = mid
            } else {
              position = mid + 1
            }
          }
          if position < limit {
            out.push(x)
            let mut j = out.length() - 1
            while j > position {
              out[j] = out[j - 1]
              j -= 1
            }
            out[position] = x
            if out.length() > limit {
              let _ = out.pop()
            }
          }
        }
      }
      out
    }
  }
}

///|
pub extend LabelStat with Eq::{equal, not_equal}

///|
pub extend LabelStat with @debug.Debug::{to_repr}

///|
pub extend TierSummary with Eq::{equal, not_equal}

///|
pub extend TierSummary with @debug.Debug::{to_repr}
