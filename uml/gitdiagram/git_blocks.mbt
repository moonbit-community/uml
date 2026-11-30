///|
priv struct CommitBlock {
  labels : Array[String]
  refs : String?
  parents : Array[Int32]
}

///|
fn GitDiagram::blocks(self : GitDiagram) -> Array[CommitBlock] {
  let commits = self.commits
  let incoming = Array::make(commits.length(), 0)
  for commit in commits {
    for parent in commit.parents {
      incoming[parent] += 1
    }
  }
  let owner = Array::make(commits.length(), -1)
  let blocks : Array[CommitBlock] = []
  // Lane traversal always points to an older row, so upstream blocks claim their chains first.
  for index, commit in commits {
    guard owner[index] < 0 else { continue }
    let block_index = blocks.length()
    owner[index] = block_index
    let labels = [commit.name]
    let mut tail = index
    while commits[tail].refs is None && incoming[tail] == 1 {
      guard commits[tail].parents is [parent] &&
        commits[parent].refs is None &&
        incoming[parent] == 1 &&
        commits[parent].parents.length() == 1 else {
        break
      }
      labels.push(commits[parent].name)
      owner[parent] = block_index
      tail = parent
    }
    blocks.push({ labels, refs: commit.refs, parents: commits[tail].parents, })
  }
  blocks.map(block => {
    ..block,
    parents: block.parents.map(parent => owner[parent]),
  })
}
