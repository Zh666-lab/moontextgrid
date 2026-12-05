///|
// Positive time measures cannot exceed the domain. Compensated addition keeps
// repeated, disjoint occurrences from losing small durations to rounding.
priv struct TimeSum {
  mut total : Double
  mut error : Double
  limit : Double
}

///|
fn time_sum(limit : Double) -> TimeSum {
  { total: 0.0, error: 0.0, limit, }
}

///|
fn TimeSum::add(self : TimeSum, value : Double) -> Unit {
  let adjusted = value - self.error
  let next = self.total + adjusted
  if next > self.limit {
    self.total = self.limit
    self.error = 0.0
  } else {
    self.error = next - self.total - adjusted
    self.total = next
  }
}
