///|
const CANVAS_MARGIN : Double = 5.0

///|
const NETWORK_GAP : Double = 5.0

///|
const NETWORK_THICKNESS : Double = 5.0

///|
const MIN_NETWORK_WIDTH : Double = 70.0

///|
const MIN_ROW_HEIGHT : Double = 50.0

///|
const HOST_PADDING : Double = 10.0

///|
const HOST_CELL_MARGIN : Double = 15.0

///|
const ADDRESS_MARGIN : Double = 10.0

///|
const LINK_SPACING : Double = 9.0

///|
const NETWORK_PORT_OFFSET : Double = 2.0

///|
priv struct Label {
  text : String
  width : Double
  height : Double
  baseline : Double
}

///|
fn measure_label(font : @metrics.FontMetrics, text : String) -> Label {
  let text = text.replace_all(old="\\n", new="\n")
  if text.is_empty() {
    return { text, width: 0.0, height: 0.0, baseline: 0.0, }
  }
  let size = font.measure(text)
  {
    text,
    width: size.advance_width,
    height: size.height.to_double(),
    baseline: size.baseline.to_double(),
  }
}

///|
priv struct Placement {
  host : Host
  column : Int32
  row : Int32
}

///|
fn place_hosts(hosts : Array[Host]) -> (Array[Placement], Int32) {
  let columns : Array[Array[(Int32, Int32)]] = []
  let placements = hosts.map(host => {
    let row = host.memberships[0].row
    // A later connection ends at the tube above its destination row.
    let end = row.max(host.memberships[host.memberships.length() - 1].row - 1)
    let mut column = 0
    while column < columns.length() &&
          columns[column].any(span => span.0 <= end && row <= span.1) {
      column += 1
    }
    if column == columns.length() {
      columns.push([])
    }
    columns[column].push((row, end))
    { host, column, row, }
  })
  (placements, columns.length())
}

///|
priv struct SizedHost {
  placement : Placement
  label : Label
  addresses : Array[Label]
  width : Double
  height : Double
}

///|
priv struct NetworkRow {
  visible : Bool
  label : Label
  y : Double
  mut left : Double
  mut right : Double
}

///|
fn NetworkRow::tube_width(self : NetworkRow) -> Double {
  (self.right - self.left).max(MIN_NETWORK_WIDTH)
}

///|
priv struct HostBox {
  label : Label
  center : Double
  top : Double
  width : Double
  height : Double
}

///|
priv struct Link {
  row : Int32
  column_center : Double
  x : Double
  top : Double
  bottom : Double
  label : Label
  label_x : Double
  label_y : Double
  draw_stem : Bool
}

///|
priv struct Layout {
  rows : Array[NetworkRow]
  boxes : Array[HostBox]
  links : Array[Link]
  label_right : Double
  label_shift : Double
  min_x : Double
  max_x : Double
  height : Double
}

///|
fn NetworkRow::port_offset(self : NetworkRow, row : Int32) -> Double {
  if !self.visible {
    0.0
  } else if row % 2 == 0 {
    NETWORK_PORT_OFFSET
  } else {
    -NETWORK_PORT_OFFSET
  }
}

///|
fn accumulate_sizes(sizes : Array[Double], start : Double) -> Array[Double] {
  let positions = [start]
  for size in sizes {
    positions.push(positions[positions.length() - 1] + size)
  }
  positions
}

///|
fn layout(
  diagram : NwdiagDiagram,
  font : @metrics.FontMetrics,
  address_font : @metrics.FontMetrics,
) -> Layout {
  let (placements, column_count) = place_hosts(diagram.attachment_order)
  let widths = Array::make(column_count, 0.0)
  let heights = Array::make(diagram.networks.length(), MIN_ROW_HEIGHT)
  let hosts = placements.map(placement => {
    let host = placement.host
    let label = measure_label(
      font,
      host.description.unwrap_or(host.name).replace_all(old=", ", new="\n"),
    )
    let addresses = host.memberships.map(connection => {
      measure_label(
        address_font,
        connection.address.replace_all(old=", ", new="\n"),
      )
    })
    let width = label.width + 2.0 * HOST_PADDING
    let height = label.height + 2.0 * HOST_PADDING
    let mut cell_width = (width + 2.0 * HOST_CELL_MARGIN).max(
      addresses[0].width + 2.0 * ADDRESS_MARGIN,
    )
    let mut cell_height = height +
      addresses[0].height +
      2.0 * HOST_CELL_MARGIN +
      4.0 * ADDRESS_MARGIN
    // PlantUML reserves space in the home cell only for the adjacent address.
    if host.memberships.length() > 1 &&
      host.memberships[1].row == placement.row + 1 {
      cell_width = cell_width.max(addresses[1].width + 2.0 * ADDRESS_MARGIN)
      cell_height += addresses[1].height
    }
    widths[placement.column] = widths[placement.column].max(cell_width)
    heights[placement.row] = heights[placement.row].max(cell_height)
    { placement, label, addresses, width, height, }
  })
  let network_labels = diagram.networks.map(network => {
    let name = network.description.unwrap_or(network.name)
    measure_label(
      font,
      network.address.map_or(name, address => name + "\n" + address),
    )
  })
  let mut gutter = 0.0
  for label in network_labels {
    gutter = gutter.max(label.width)
  }
  let label_right = CANVAS_MARGIN + gutter
  let label_shift = ((network_labels[0].height - NETWORK_THICKNESS) / 2.0).max(
    0.0,
  )
  let x = accumulate_sizes(widths, label_right + NETWORK_GAP)
  let y = accumulate_sizes(heights, CANVAS_MARGIN + label_shift)
  let rows = diagram.networks.mapi((row, network) => {
    visible: network.visible,
    label: network_labels[row],
    y: y[row],
    left: x[column_count],
    right: x[0],
  })
  let boxes = []
  let links = []
  let mut min_x = 0.0
  let mut max_x = x[column_count].max(x[0] + MIN_NETWORK_WIDTH)
  let mut max_y = y[rows.length()]
  for host in hosts {
    let { column, row, .. } = host.placement
    let center = x[column] + widths[column] / 2.0
    let box_top = y[row] + (heights[row] - host.height) / 2.0
    boxes.push({
      label: host.label,
      center,
      top: box_top,
      width: host.width,
      height: host.height,
    })
    let memberships = host.placement.host.memberships
    let mut secondary_x = center -
      (memberships.length() - 2).to_double() * LINK_SPACING / 2.0
    for i, membership in memberships {
      let target = rows[membership.row]
      target.left = target.left.min(x[column])
      target.right = target.right.max(x[column + 1])
      let label = host.addresses[i]
      let offset = target.port_offset(membership.row)
      let link : Link = if i == 0 {
        let x = center + offset
        {
          row: membership.row,
          column_center: center,
          x,
          top: target.y + NETWORK_THICKNESS,
          bottom: box_top,
          label,
          label_x: x - label.width / 2.0,
          label_y: (target.y + box_top - label.height) / 2.0,
          draw_stem: target.visible,
        }
      } else {
        let x = secondary_x - offset
        secondary_x += LINK_SPACING
        {
          row: membership.row,
          column_center: center,
          x,
          top: box_top + host.height,
          bottom: target.y,
          label,
          label_x: x -
          (if i == 1 && memberships.length() > 2 {
            label.width
          } else {
            label.width / 2.0
          }),
          label_y: target.y - (box_top - y[row] + label.height) / 2.0,
          draw_stem: true,
        }
      }
      links.push(link)
      min_x = min_x
        .min(link.label_x - CANVAS_MARGIN)
        .min(link.x - CANVAS_MARGIN)
      max_x = max_x.max(link.label_x + label.width).max(link.x)
    }
  }
  for row in rows {
    if row.left >= row.right {
      row.left = x[0]
    }
    // Keep the linked span separate from the painted minimum width.
    max_x = max_x.max(row.left + row.tube_width())
    max_y = max_y.max(row.y - label_shift + row.label.height)
  }
  {
    rows,
    boxes,
    links,
    label_right,
    label_shift,
    min_x,
    max_x,
    height: max_y + CANVAS_MARGIN,
  }
}
