///|
const DEFAULT_AXIS_HIGH : Double = 100.0

///|
const SINGLE_BAR_BAND : Double = 0.6

///|
const GROUPED_BAR_BAND : Double = 0.8

///|
fn ChartDiagram::category_names(self : ChartDiagram) -> Array[String] {
  if !self.categories.is_empty() {
    return self.categories
  }
  let count = self.series.fold(init=0, (count, series) => {
    count.max(series.values.length())
  })
  Array::makei(count, i => (i + 1).to_string())
}

///|
fn ChartDiagram::axis_range(self : ChartDiagram) -> AxisRange {
  if self.range is Some(range) {
    return range
  }
  let mut low = 0.0
  let mut high = DEFAULT_AXIS_HIGH
  for series in self.series {
    for value in series.values {
      if value is Some(value) {
        low = low.min(value)
        high = high.max(value)
      }
    }
  }
  { low, high, }
}

///|
fn AxisRange::at(self : AxisRange, fraction : Double) -> Double {
  self.low * (1.0 - fraction) + self.high * fraction
}

///|
fn AxisRange::fraction(self : AxisRange, value : Double) -> Double {
  let value = value.clamp(min=self.low, max=self.high)
  let span = self.high - self.low
  if span.is_inf() {
    (value / 2.0 - self.low / 2.0) / (self.high / 2.0 - self.low / 2.0)
  } else {
    (value - self.low) / span
  }
}

///|
fn bar_slot(band : Double, index : Int32, count : Int32) -> (Double, Double) {
  let group = band *
    (if count == 1 { SINGLE_BAR_BAND } else { GROUPED_BAR_BAND })
  let width = group / count.to_double()
  ((band - group) / 2.0 + index.to_double() * width, width)
}

///|
fn Series::segments(
  self : Series,
  categories : Int32,
) -> Array[(Int32, Double, Int32, Double)] {
  let result = []
  let mut previous : (Int32, Double)? = None
  for index in 0..<categories.min(self.values.length()) {
    match self.values[index] {
      Some(value) => {
        if previous is Some((from, start)) {
          result.push((from, start, index, value))
        }
        previous = Some((index, value))
      }
      None => if !self.connect { previous = None }
    }
  }
  result
}
