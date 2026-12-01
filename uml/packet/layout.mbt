///|
priv struct Fragment {
  field : Field
  bits : Int32
}

///|
fn PacketDiagram::rows(self : PacketDiagram) -> Array[Array[Fragment]] {
  let rows : Array[Array[Fragment]] = []
  let mut row : Array[Fragment] = []
  let mut available = self.options.columns
  for field in self.fields {
    let mut left = field.width()
    while left > 0 {
      let bits = left.min(available)
      row.push({ field, bits, })
      left -= bits
      available -= bits
      if available == 0 {
        rows.push(row)
        row = []
        available = self.options.columns
      }
    }
  }
  if !row.is_empty() {
    rows.push(row)
  }
  if self.options.rtl {
    for row in rows {
      row.rev_in_place()
    }
  }
  rows
}

///|
priv struct Tick {
  bit : Int32
  major : Bool
  numbered : Bool
}

///|
fn Options::ruler(self : Options, width : Int32) -> Array[Tick] {
  let major_interval = if width >= 4 { width / 4 } else { width }
  // The reference ignores a zero interval, including half of a one-bit row.
  let default_interval = if self.columns > 1 {
    self.columns / 2
  } else {
    DEFAULT_COLUMNS / 2
  }
  let number_interval = self.interval.unwrap_or(default_interval)
  let ticks : Array[Tick] = []
  for column in 0..<=width {
    let bit = if self.rtl { width - column } else { column }
    ticks.push({
      bit,
      major: bit % major_interval == 0,
      numbered: bit % number_interval == 0,
    })
  }
  ticks
}

///|
fn Options::heights(self : Options, row : Array[Fragment]) -> Array[Int32] {
  let row_max = row.fold(init=0, (height, fragment) => {
    height.max(fragment.field.height)
  })
  row.map(fragment => {
    if self.same_height {
      row_max
    } else {
      fragment.field.height
    }
  })
}
