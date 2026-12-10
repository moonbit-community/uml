///|
const DEFAULT_AXIS_HIGH : Double = 100.0

///|
const SINGLE_BAR_BAND : Double = 0.6

///|
const GROUPED_BAR_BAND : Double = 0.8

///|
const MAX_FINITE : Double = 1.7976931348623157e308

///|
fn ChartDiagram::has_pairs(self : ChartDiagram) -> Bool {
  self.series.get(0) is Some(series) && series.x_values is Some(_)
}

///|
fn ChartDiagram::horizontal_range(self : ChartDiagram) -> AxisRange? {
  if !self.categories.is_empty() {
    return None
  }
  if self.x_range is Some(_) {
    return self.x_range
  }
  guard self.series.get(0) is Some(first) && first.x_values is Some(xs) else {
    return None
  }
  let mut low = xs[0]
  let mut high = low
  for series in self.series {
    for x in series.x_values.unwrap() {
      low = low.min(x)
      high = high.max(x)
    }
  }
  if low == high {
    let delta = (low.abs() * 0.01).max(1.0)
    low = (low - delta).max(-MAX_FINITE)
    high = (high + delta).min(MAX_FINITE)
  }
  Some({ low, high, })
}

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
fn ChartDiagram::uses_secondary(self : ChartDiagram, series : Series) -> Bool {
  self.secondary is Some(_) && series.secondary
}

///|
priv struct Band {
  base : Double?
  top : Double
}

///|
fn sum(a : Double, b : Double) -> Double {
  (a + b).clamp(min=-MAX_FINITE, max=MAX_FINITE)
}

///|
fn bar_bands(
  series : Array[Series],
  at : Int32,
  stacked : Bool,
) -> Array[Band?] {
  let mut positive = 0.0
  let mut negative = 0.0
  let bands = []
  for bar in series {
    guard bar.values.get(at) is Some(Some(value)) else {
      bands.push(None)
      continue
    }
    if !stacked {
      bands.push(Some({ base: Some(0.0), top: value, }))
    } else if value < 0.0 {
      let base = negative
      negative = sum(base, value)
      bands.push(Some({ base: Some(base), top: negative, }))
    } else {
      let base = positive
      positive = sum(base, value)
      bands.push(Some({ base: Some(base), top: positive, }))
    }
  }
  bands
}

///|
fn ChartDiagram::area_bands(
  self : ChartDiagram,
  count : Int32,
) -> Array[(Series, Array[Band?])] {
  let areas = self.series.filter(series => series.kind is Area)
  guard !areas.is_empty() else { return [] }
  let primary : Array[Double?] = Array::make(count, None)
  let secondary : Array[Double?] = Array::make(count, None)
  let result = []
  // PlantUML stacks areas even in the default grouped bar mode.
  for series in areas {
    let totals = if self.uses_secondary(series) { secondary } else { primary }
    let bands = Array::makei(count.min(series.values.length()), i => {
      match series.values[i] {
        Some(value) => {
          let base = totals[i]
          let top = sum(base.unwrap_or(0.0), value)
          totals[i] = Some(top)
          Some({ base, top, })
        }
        None => None
      }
    })
    result.push((series, bands))
  }
  result
}

///|
priv struct PlotData {
  categories : Array[String]
  bars : Array[Series]
  areas : Array[(Series, Array[Band?])]
}

///|
fn ChartDiagram::plot_data(self : ChartDiagram) -> PlotData {
  let categories = self.category_names()
  let bars = self.series.filter(s => s.kind is Bar)
  let areas = self.area_bands(categories.length())
  { categories, bars, areas, }
}

///|
fn AxisRange::incorporate(self : AxisRange, value : Double) -> AxisRange {
  { low: self.low.min(value), high: self.high.max(value), }
}

///|
fn ChartDiagram::axis_range(
  self : ChartDiagram,
  data : PlotData,
  secondary~ : Bool = false,
) -> AxisRange {
  let mut range : AxisRange = { low: 0.0, high: DEFAULT_AXIS_HIGH, }
  let axis = if secondary { self.secondary.unwrap() } else { self.primary }
  if axis.range is Some(range) {
    return range
  }
  for series in self.series {
    if self.uses_secondary(series) == secondary {
      for value in series.values {
        if value is Some(value) {
          range = range.incorporate(value)
        }
      }
    }
  }
  if self.stacked && !secondary && !data.bars.is_empty() {
    for i in 0..<data.categories.length() {
      for band in bar_bands(data.bars, i, true) {
        if band is Some(band) {
          range = range.incorporate(band.top)
        }
      }
    }
  }
  for (series, bands) in data.areas {
    if self.uses_secondary(series) == secondary {
      for band in bands {
        if band is Some(band) {
          range = range.incorporate(band.top)
        }
      }
    }
  }
  range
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
