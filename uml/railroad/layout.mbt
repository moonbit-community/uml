///|
const BOX_PAD : Double = 5.0

///|
const SERIES_GAP : Double = 20.0

///|
const BRANCH_RADIUS : Double = 12.0

///|
const BRANCH_GAP : Double = 10.0

///|
const BYPASS_SIDE : Double = 24.0

///|
const BYPASS_CLEARANCE : Double = 10.0

///|
const LOOP_SIDE : Double = 15.0

///|
const LOOP_RADIUS : Double = 8.0

///|
const LOOP_TOP_PAD : Double = 5.0

///|
const LOOP_RISE : Double = 12.0

///|
const GROUP_PAD : Double = 10.0

///|
const ASSERTION_LEFT : Double = 4.0

///|
const ASSERTION_RIGHT : Double = 8.0

///|
const ASSERTION_Y : Double = 6.0

///|
// The two ports of a tile share its y coordinate; height is measured on each side.
priv struct Tile {
  width : Double
  above : Double
  below : Double
  draw : (RailInk, Double, Double) -> Unit
}

///|
priv struct RailFonts {
  main : @metrics.FontMetrics
  small : @metrics.FontMetrics
}

///|
fn layout_rail(rail : Rail, fonts : RailFonts) -> Tile {
  match rail {
    Empty => { width: 0, above: 0, below: 0, draw: (_, _, _) => (), }
    Box(kind, value) => layout_box(kind, fonts.main, value)
    Series(items) => layout_series(items.map(item => layout_rail(item, fonts)))
    Choice(items) => layout_choice(items.map(item => layout_rail(item, fonts)))
    Optional(item) => layout_optional(layout_rail(item, fonts))
    Loop(item, label) =>
      layout_loop(
        layout_rail(item, fonts),
        label.map(value => label_text(fonts.small, value)),
      )
    Class(items, negated) => layout_class(fonts.main, items, negated)
    Assertion(label, item) =>
      layout_assertion(layout_rail(item, fonts), label_text(fonts.main, label))
    NamedGroup(name, item) =>
      layout_group(layout_rail(item, fonts), label_text(fonts.main, name))
    Exception(item) =>
      layout_exception(layout_rail(item, fonts), label_text(fonts.main, "NOT"))
  }
}

///|
fn layout_box(
  kind : BoxKind,
  font : @metrics.FontMetrics,
  value : String,
) -> Tile {
  let label = label_text(font, value)
  let width = label.width + 2 * BOX_PAD
  let half = label.height / 2 + BOX_PAD
  {
    width,
    above: half,
    below: half,
    draw: (ink, x, y) => {
      let (class_name, radius, border, dash, fill) = match kind {
        Literal => ("rail-literal", 0.0, 0.5, "none", "none")
        Reference => ("rail-reference", 5.0, 1.5, "none", ink.colors.node)
        Special => ("rail-special", 0.0, 1.0, TILE_DASH, "none")
      }
      ink.rect(
        x,
        y - half,
        width,
        2 * half,
        class_name,
        radius~,
        border~,
        dash~,
        fill~,
      )
      ink.text(label, x + BOX_PAD, y - half + BOX_PAD)
    },
  }
}

///|
fn layout_series(tiles : Array[Tile]) -> Tile {
  let mut width = 0.0
  let mut above = 0.0
  let mut below = 0.0
  for i, tile in tiles {
    width += tile.width + (if i == 0 { 0.0 } else { SERIES_GAP })
    above = above.max(tile.above)
    below = below.max(tile.below)
  }
  {
    width,
    above,
    below,
    draw: (ink, x, y) => {
      let mut x = x
      for i, tile in tiles {
        if i > 0 {
          ink.hline(x, x + SERIES_GAP, y)
          x += SERIES_GAP
        }
        (tile.draw)(ink, x, y)
        x += tile.width
      }
    },
  }
}

///|
fn layout_choice(tiles : Array[Tile]) -> Tile {
  let side = BRANCH_RADIUS * 2
  let mut content_width = 0.0
  let mut below = 0.0
  let y_offsets = []
  for i, tile in tiles {
    let row = if i == 0 { 0.0 } else { below + BRANCH_GAP + tile.above }
    y_offsets.push(row)
    content_width = content_width.max(tile.width)
    below = row + tile.below
  }
  let width = content_width + 2 * side
  {
    width,
    above: tiles[0].above,
    below,
    draw: (ink, x, y) => {
      let left = x + side
      let right = x + width - side
      let last = y_offsets.length() - 1
      let last_y = y + y_offsets[last]
      let radius = BRANCH_RADIUS.min(y_offsets[1] / 2).min((last_y - y) / 2)
      ink.start_group("rail-choice")
      ink.branch_spine(left - BRANCH_RADIUS, y, last_y, radius, 1.0)
      ink.branch_spine(right + BRANCH_RADIUS, y, last_y, radius, -1.0)
      ink.hline(left - BRANCH_RADIUS + radius, left, last_y)
      ink.hline(right, right + BRANCH_RADIUS - radius, last_y)
      for i, tile in tiles {
        let row = y + y_offsets[i]
        (tile.draw)(ink, left, row)
        if i == 0 {
          ink.hline(x, left, row)
          ink.hline(left + tile.width, x + width, row)
        } else {
          if i < last {
            let curve = BRANCH_RADIUS.min(y_offsets[i] - radius)
            ink.branch_corner(left - BRANCH_RADIUS, row, left, curve)
            ink.branch_corner(right + BRANCH_RADIUS, row, right, curve)
          }
          ink.directed(left + tile.width, right, row, fraction=0.5)
        }
      }
      ink.writer.close()
    },
  }
}

///|
fn layout_optional(child : Tile) -> Tile {
  let width = child.width + 2 * BYPASS_SIDE
  let delta = BYPASS_CLEARANCE + child.above
  {
    width,
    above: BYPASS_CLEARANCE,
    below: delta + child.below,
    draw: (ink, x, y) => {
      ink.start_group("rail-optional")
      ink.directed(x, x + width, y, fraction=0.4)
      ink.bypass(x, y, x + BYPASS_SIDE, y + delta)
      (child.draw)(ink, x + BYPASS_SIDE, y + delta)
      ink.bypass(x + width - BYPASS_SIDE, y + delta, x + width, y)
      ink.writer.close()
    },
  }
}

///|
fn layout_loop(child : Tile, label : RailLabel?) -> Tile {
  let label_extra = label.map_or(0.0, value => value.height + 5.0)
  let above = child.above + LOOP_RISE + label_extra
  let width = (child.width + 2 * LOOP_SIDE).max(
    label.map_or(0.0, value => value.width + 2 * BOX_PAD),
  )
  let side = (width - child.width) / 2
  {
    width,
    above,
    below: child.below,
    draw: (ink, x, y) => {
      let top = y - above + LOOP_TOP_PAD + label_extra
      let radius = LOOP_RADIUS.min((y - top) / 2)
      let left = x + LOOP_RADIUS
      let right = x + width - LOOP_RADIUS
      ink.start_group("rail-repeat")
      // Both return-track bends join the forward line tangentially.
      ink.path(
        "M \{left - radius} \{y} Q \{left} \{y} \{left} \{y - radius} V \{top + radius} Q \{left} \{top} \{left + radius} \{top}",
      )
      ink.path(
        "M \{right + radius} \{y} Q \{right} \{y} \{right} \{y - radius} V \{top + radius} Q \{right} \{top} \{right - radius} \{top}",
      )
      ink.directed(
        left + radius,
        right - radius,
        top,
        fraction=0.6,
        reverse=true,
      )
      ink.hline(x, x + side, y)
      (child.draw)(ink, x + side, y)
      ink.hline(x + side + child.width, x + width, y)
      if label is Some(value) {
        let brace_y = y - above + value.height
        ink.brace(x, brace_y, width)
        ink.text(value, x + (width - value.width) / 2, y - above)
      }
      ink.writer.close()
    },
  }
}

///|
fn layout_class(
  font : @metrics.FontMetrics,
  items : Array[String],
  negated : Bool,
) -> Tile {
  let rows = items.map(value => label_text(font, value))
  let mut width = 0.0
  let mut height = 0.0
  for row in rows {
    width = width.max(row.width)
    height += row.height
  }
  let list_width = width + 2 * BOX_PAD
  let caret = label_text(font, "^")
  let neg_width = if negated { caret.width + 2 * BOX_PAD } else { 0.0 }
  let half = height / 2
  {
    width: list_width + neg_width,
    above: half,
    below: half,
    draw: (ink, x, y) => {
      let top = y - half
      let list_x = x + neg_width
      ink.rect(
        list_x,
        top,
        list_width,
        height,
        "rail-class",
        border=1.0,
        dash=TILE_DASH,
      )
      if negated {
        let caret_top = y - caret.height / 2
        let caret_bottom = caret_top + caret.height
        ink.path(
          "M \{list_x} \{caret_top} H \{x} V \{caret_bottom} H \{list_x}",
          dash=TILE_DASH,
          border=1.0,
        )
        ink.text(caret, x + BOX_PAD, caret_top)
      }
      let mut row_y = top
      for i, row in rows {
        if i > 0 {
          ink.hline(list_x, list_x + list_width, row_y, border=0.3)
        }
        ink.text(row, list_x + BOX_PAD, row_y)
        row_y += row.height
      }
    },
  }
}

///|
fn layout_assertion(child : Tile, label : RailLabel) -> Tile {
  let child_left = ASSERTION_LEFT + label.width
  let width = child_left + child.width + ASSERTION_RIGHT
  let above = (child.above + ASSERTION_Y).max(label.height / 2)
  let below = (child.below + ASSERTION_Y).max(label.height / 2)
  {
    width,
    above,
    below,
    draw: (ink, x, y) => {
      ink.rect(
        x,
        y - above,
        width,
        above + below,
        "rail-assertion",
        radius=15.0,
        border=1.0,
        dash="2 3",
      )
      ink.text(label, x + ASSERTION_LEFT, y - label.height / 2)
      (child.draw)(ink, x + child_left, y)
    },
  }
}

///|
fn layout_group(child : Tile, label : RailLabel) -> Tile {
  let tab_width = label.width + 2 * BOX_PAD
  let width = (child.width + 2 * GROUP_PAD).max(tab_width)
  let above = child.above + GROUP_PAD
  let below = child.below + GROUP_PAD
  {
    width,
    above: above + label.height,
    below,
    draw: (ink, x, y) => {
      let top = y - above
      let fill = ink.group_fill
      ink.rect(x, top, width, above + below, "rail-group", fill~, border=0.0)
      ink.rect(
        x,
        top - label.height,
        tab_width,
        label.height,
        "rail-group-tab",
        fill~,
        border=0.0,
      )
      ink.text(label, x + BOX_PAD, top - label.height)
      ink.hline(x, x + GROUP_PAD, y)
      (child.draw)(ink, x + GROUP_PAD, y)
      ink.hline(x + GROUP_PAD + child.width, x + width, y)
    },
  }
}

///|
fn layout_exception(child : Tile, label : RailLabel) -> Tile {
  let side = label.width + 8.0
  {
    width: child.width + side,
    above: child.above.max(label.height / 2),
    below: child.below.max(label.height / 2),
    draw: (ink, x, y) => {
      ink.text(label, x + 3.0, y - label.height / 2)
      (child.draw)(ink, x + side, y)
    },
  }
}
