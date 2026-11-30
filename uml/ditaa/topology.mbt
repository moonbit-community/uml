///|
priv struct Edge {
  cell : Int32
  direction : Int32
}

///|
fn Edge::index(self : Edge) -> Int32 {
  self.cell * DIRECTIONS + self.direction
}

///|
fn Edge::reverse(self : Edge, grid : Grid) -> Edge {
  {
    cell: grid.step(self.cell, self.direction),
    direction: opposite(self.direction),
  }
}

///|
priv struct Side {
  start : Edge
  shared : Bool
}

///|
struct Face {
  sides : Array[Side]
  area : Int64
  dashed : Bool
  mut color : Color?
  mut kind : BoxKind
}

///|
fn Face::contains(self : Face, grid : Grid, cell : Int32) -> Bool {
  let x = cell % grid.width
  let y = cell / grid.width
  let mut inside = false
  let n = self.sides.length()
  for i in 0..<n {
    let a = self.sides[i].start.cell
    let b = self.sides[(i + 1) % n].start.cell
    let ax = a % grid.width
    let ay = a / grid.width
    let by = b / grid.width
    if (ay > y) != (by > y) && ax > x {
      inside = !inside
    }
  }
  inside
}

///|
priv struct Boundary {
  edges : Array[Edge]
  area : Int64
}

///|
fn walk_boundaries(
  grid : Grid,
  connects : (Edge) -> Bool,
) -> (Array[Boundary], Array[Int32]) {
  let face_ids = Array::make(grid.cells.length() * DIRECTIONS, -1)
  let walks = []
  for cell in 0..<grid.cells.length() {
    for direction in 0..<DIRECTIONS {
      let start = { cell, direction, }
      if !connects(start) || face_ids[start.index()] >= 0 {
        continue
      }
      let id = walks.length()
      let edges = []
      let mut area = 0L
      let mut edge = start
      while face_ids[edge.index()] < 0 {
        edges.push(edge)
        face_ids[edge.index()] = id
        let back = edge.reverse(grid)
        let a = edge.cell
        let b = back.cell
        area += (a % grid.width).to_int64() * (b / grid.width).to_int64() -
          (b % grid.width).to_int64() * (a / grid.width).to_int64()
        // Rotating from the reverse edge keeps the same face on the right.
        for turn in 1..<=DIRECTIONS {
          let direction = (back.direction + DIRECTIONS - turn) % DIRECTIONS
          let candidate = { cell: b, direction, }
          if connects(candidate) {
            edge = candidate
            break
          }
        }
      }
      walks.push({ edges, area, })
    }
  }
  (walks, face_ids)
}

///|
fn find_faces(grid : Grid) -> (Array[Face], Array[Bool]) {
  let (walks, face_ids) = walk_boundaries(grid, edge => {
    grid.links(edge.cell, edge.direction)
  })
  let closed = Array::make(face_ids.length(), false)
  let mut has_interior_bridges = false
  for id, walk in walks {
    if walk.area <= 0L {
      continue
    }
    for edge in walk.edges {
      let back = edge.reverse(grid)
      // The same face on both sides means the edge is a connector, not a wall.
      if face_ids[back.index()] != id {
        closed[edge.index()] = true
        closed[back.index()] = true
      } else {
        has_interior_bridges = true
      }
    }
  }
  // An internal bridge can join a box to a nested box. Re-walk only walls so
  // removal of that bridge leaves separate closed contours, not stray seams.
  let (walks, face_ids) = if has_interior_bridges {
    walk_boundaries(grid, edge => closed[edge.index()])
  } else {
    (walks, face_ids)
  }
  let faces = []
  for walk in walks {
    let { edges: boundary, area, } = walk
    if area <= 0L {
      continue
    }
    let n = boundary.length()
    let mut start = 0
    for i in 0..<n {
      if boundary[i].direction != boundary[(i + n - 1) % n].direction {
        start = i
        break
      }
    }
    let sides : Array[Side] = []
    let mut dashed = false
    for i in 0..<n {
      let edge = boundary[(start + i) % n]
      let shared = walks[face_ids[edge.reverse(grid).index()]].area > 0L
      dashed = dashed || is_dashed(grid.cells[edge.cell])
      match sides.last() {
        Some(side) if side.start.direction == edge.direction =>
          if shared && !side.shared {
            sides[sides.length() - 1] = { ..side, shared: true, }
          }
        _ => sides.push({ start: edge, shared, })
      }
    }
    faces.push({ sides, area, dashed, color: None, kind: Box, })
  }
  faces.sort_by((a, b) => b.area.compare(a.area))
  (faces, closed)
}

///|
struct Connector {
  cells : Array[Int32]
  start_out : Int32?
  end_out : Int32?
  dashed : Bool
}

///|
fn has_port(ports : Int32, direction : Int32) -> Bool {
  (ports & (1 << direction)) != 0
}

///|
fn connector_ports(grid : Grid, closed : Array[Bool]) -> Array[Int32] {
  let ports = Array::make(grid.cells.length(), 0)
  for cell in 0..<grid.cells.length() {
    for direction in 0..<DIRECTIONS {
      if grid.links(cell, direction) && !closed[cell * DIRECTIONS + direction] {
        ports[cell] = ports[cell] | (1 << direction)
      }
    }
    if grid.arrow(cell) is Some(direction) {
      let back = opposite(direction)
      let tail = grid.step(cell, back)
      if grid.admits(tail, direction) {
        ports[cell] = ports[cell] | (1 << back)
        ports[tail] = ports[tail] | (1 << direction)
      }
    }
  }
  ports
}

///|
fn connector_tip(
  grid : Grid,
  ports : Array[Int32],
  cell : Int32,
  inward : Int32,
) -> Int32? {
  if ports[cell] != 1 << inward || grid.arrow(cell) is Some(_) {
    return None
  }
  for dir in 0..<DIRECTIONS {
    if dir != inward && grid.links(cell, dir) {
      return None
    }
  }
  Some(opposite(inward))
}

///|
fn find_connectors(grid : Grid, closed : Array[Bool]) -> Array[Connector] {
  let ports = connector_ports(grid, closed)
  let visited = Array::make(grid.cells.length(), 0)
  let connectors = []
  for cell, mask in ports {
    if mask == 0 {
      if grid.ports[cell] != 0 && grid.cells[cell] is ('-' | '|') {
        let direction = if grid.cells[cell] == '-' { EAST } else { SOUTH }
        if !grid.links(cell, direction) &&
          !grid.links(cell, opposite(direction)) {
          connectors.push({
            cells: [cell],
            start_out: Some(opposite(direction)),
            end_out: Some(direction),
            dashed: false,
          })
        }
      }
      continue
    }
    if mask.popcnt() == 2 {
      continue
    }
    for direction in 0..<DIRECTIONS {
      if !has_port(mask, direction) || has_port(visited[cell], direction) {
        continue
      }
      let cells = [cell]
      let mut dashed = is_dashed(grid.cells[cell])
      let mut current = cell
      let mut next = direction
      while true {
        visited[current] = visited[current] | (1 << next)
        current = grid.step(current, next)
        let back = opposite(next)
        visited[current] = visited[current] | (1 << back)
        cells.push(current)
        dashed = dashed || is_dashed(grid.cells[current])
        if ports[current].popcnt() != 2 {
          connectors.push({
            cells,
            start_out: connector_tip(grid, ports, cell, direction),
            end_out: connector_tip(grid, ports, current, back),
            dashed,
          })
          break
        }
        for turn in 0..<DIRECTIONS {
          if turn != back && has_port(ports[current], turn) {
            next = turn
            break
          }
        }
      }
    }
  }
  connectors
}
