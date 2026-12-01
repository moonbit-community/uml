///|
priv struct Card {
  label : String
  stage : Int32
}

///|
pub struct BoardDiagram {
  priv cards : Array[Card]
}

///|
pub fn parse(lines : Array[String]) -> BoardDiagram raise @tokenizer.ParseError {
  let cards : Array[Card] = []
  for index, raw in lines {
    let source = raw.trim()
    if source.is_empty() || source.has_prefix("'") {
      continue
    }
    let cursor = @tokenizer.Cursor::new(source.to_owned())
    let stage = cursor.skip_while(c => c == '+')
    let label = cursor.take_rest_trimmed()
    guard !label.is_empty() else {
      raise @tokenizer.SyntaxError(index + 1, "expected a board card label")
    }
    guard stage == 0 || !cards.is_empty() else {
      raise @tokenizer.SyntaxError(
        index + 1,
        "a board release needs a preceding activity",
      )
    }
    cards.push({ label, stage, })
  }
  { cards, }
}

///|
priv struct Branch {
  stage : Int32
  mut has_child : Bool
}

///|
priv struct PlacedCard {
  card : Card
  column : Int32
}

///|
priv struct BoardLayout {
  cards : Array[PlacedCard]
  columns : Int32
  max_stage : Int32
}

///|
fn BoardDiagram::layout(self : BoardDiagram) -> BoardLayout {
  let cards : Array[PlacedCard] = []
  let parents : Array[Branch] = []
  let mut column = -1
  let mut max_stage = 0
  for card in self.cards {
    while parents.last() is Some(parent) && parent.stage >= card.stage {
      ignore(parents.pop())
    }
    // Source order is preorder: only a root or a later sibling opens a column.
    match parents.last() {
      Some(parent) => {
        if parent.has_child {
          column += 1
        }
        parent.has_child = true
      }
      None => column += 1
    }
    parents.push({ stage: card.stage, has_child: false, })
    cards.push({ card, column, })
    max_stage = max_stage.max(card.stage)
  }
  { cards, columns: column + 1, max_stage, }
}
