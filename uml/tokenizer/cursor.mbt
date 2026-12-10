///|
/// A mutable character cursor for the hand-written PlantUML parsers.
///
/// The cursor stores character offsets rather than string offsets so callers
/// can inspect and consume Unicode text without duplicating index arithmetic.
pub struct Cursor {
  text : StringView
  code_unit_offsets : Array[Int32]
  mut offset : Int32
}

///|
/// Creates a cursor positioned at the beginning of `input`.
pub fn Cursor::new(input : String) -> Cursor {
  let chars = input.to_array()
  let code_unit_offsets = [0]
  let mut code_units = 0
  for char in chars {
    code_units += if char.to_int() > 0xFFFF { 2 } else { 1 }
    code_unit_offsets.push(code_units)
  }
  { text: StringView::from_array(chars[:]), code_unit_offsets, offset: 0, }
}

///|
/// Returns the current character offset.
pub fn Cursor::offset(self : Cursor) -> Int32 {
  self.offset
}

///|
/// Returns the number of characters in the input.
pub fn Cursor::length(self : Cursor) -> Int32 {
  self.code_unit_offsets.length() - 1
}

///|
/// Returns whether the cursor has consumed the complete input.
pub fn Cursor::is_eof(self : Cursor) -> Bool {
  self.offset >= self.length()
}

///|
/// Returns the current character without consuming it.
pub fn Cursor::peek(self : Cursor) -> Char? {
  self.char_at(self.offset)
}

///|
/// Returns a character at an absolute character offset.
pub fn Cursor::char_at(self : Cursor, offset : Int32) -> Char? {
  guard offset >= 0 && offset < self.length() else { return None }
  self.text.get_char(self.code_unit_offsets[offset])
}

///|
/// Returns a character relative to the current cursor position.
pub fn Cursor::peek_ahead(self : Cursor, distance : Int32) -> Char? {
  self.char_at(self.offset + distance)
}

///|
/// Consumes and returns the current character.
pub fn Cursor::advance(self : Cursor) -> Char? {
  guard self.peek() is Some(char) else { return None }
  self.offset += 1
  Some(char)
}

///|
/// Consumes `expected` when it is the current character.
pub fn Cursor::consume(self : Cursor, expected : Char) -> Bool {
  guard self.peek() == Some(expected) else { return false }
  self.offset += 1
  true
}

///|
/// Consumes a literal string when it starts at the current position.
pub fn Cursor::consume_literal(self : Cursor, literal : String) -> Bool {
  let chars = literal.to_array()
  guard self.offset + chars.length() <= self.length() else { return false }
  for index in 0..<chars.length() {
    guard self.char_at(self.offset + index) == Some(chars[index]) else {
      return false
    }
  }
  self.offset += chars.length()
  true
}

///|
/// Consumes characters while `predicate` accepts them and returns the count.
pub fn Cursor::skip_while(self : Cursor, predicate : (Char) -> Bool) -> Int32 {
  let start = self.offset
  while self.peek() is Some(char) && predicate(char) {
    self.offset += 1
  }
  self.offset - start
}

///|
/// Consumes characters while `predicate` accepts them and returns the text.
pub fn Cursor::take_while(self : Cursor, predicate : (Char) -> Bool) -> String {
  let start = self.offset
  ignore(self.skip_while(predicate))
  self.slice(start, self.offset)
}

///|
/// Returns the unconsumed text.
pub fn Cursor::remaining(self : Cursor) -> String {
  self.remaining_view().to_owned()
}

///|
/// Returns the unconsumed text without copying it. Cursor offsets remain
/// character-based; StringView lengths and indexes use UTF-16 code units.
pub fn Cursor::remaining_view(self : Cursor) -> StringView {
  self.text[self.code_unit_offsets[self.offset]:]
}

///|
/// Consumes the remaining input and returns it as a string.
///
/// Line parsers share this "rest of line" capture; prefer it over
/// re-implementing the same scan with `take_while(_ => true)`. Use
/// `take_rest_trimmed` when the captured label should be trimmed.
pub fn Cursor::take_rest(self : Cursor) -> String {
  let text = self.remaining()
  self.offset = self.length()
  text
}

///|
/// Consumes the remaining input, trimming surrounding whitespace.
pub fn Cursor::take_rest_trimmed(self : Cursor) -> String {
  self.take_rest().trim().to_owned()
}

///|
/// Returns a character slice using absolute character offsets.
pub fn Cursor::slice(self : Cursor, start : Int32, end : Int32) -> String {
  let first = start.max(0).min(self.length())
  let last = end.max(first).min(self.length())
  self.text[self.code_unit_offsets[first]:self.code_unit_offsets[last]].to_owned()
}

///|
/// Restores a previously saved offset. Returns false for an invalid offset.
pub fn Cursor::restore(self : Cursor, offset : Int32) -> Bool {
  guard offset >= 0 && offset <= self.length() else { return false }
  self.offset = offset
  true
}

///|
/// Returns the text from the current position up to, but not including, `\n`.
pub fn Cursor::current_line(self : Cursor) -> String {
  let mut end = self.offset
  while self.char_at(end) is Some(char) && char != '\n' {
    end += 1
  }
  self.slice(self.offset, end)
}

///|
/// Consumes the current line and its newline, if present.
pub fn Cursor::take_line(self : Cursor) -> String {
  let start = self.offset
  ignore(self.skip_while(char => char != '\n'))
  let line = self.slice(start, self.offset)
  ignore(self.consume('\n'))
  line
}

///|
/// Consumes the current line and discards it.
pub fn Cursor::skip_line(self : Cursor) -> Unit {
  ignore(self.take_line())
}

///|
/// Returns a source span at the current offset.
pub fn Cursor::source_span(self : Cursor) -> SourceSpan {
  source_span(self.text.to_array(), self.offset)
}

///|
/// Creates a parser diagnostic at the current cursor position.
pub fn Cursor::diagnostic(self : Cursor, message : String) -> ParseDiagnostic {
  diagnostic_at_span(self.source_span(), message)
}

///|
/// Creates a syntax error at the current cursor position.
pub fn Cursor::parse_error(self : Cursor, message : String) -> ParseError {
  SyntaxError(self.diagnostic(message).line_number(), message)
}

///|
/// Raises a shared PlantUML parse error at the current cursor position.
pub fn Cursor::raise_parse_error(
  self : Cursor,
  message : String,
) -> Unit raise ParseError {
  raise self.parse_error(message)
}

///|
/// Try a syntax fragment, committing its consumed input only on `Some`.
/// A `None` result restores the entry offset, including after nested attempts.
/// The callback must only recognize syntax: changes to external parser state
/// are not rolled back. Use `restore` explicitly for lookahead or partial commits.
pub fn[T] Cursor::attempt(self : Cursor, parse : (Cursor) -> T?) -> T? {
  let start = self.offset
  let result = parse(self)
  if result is None {
    self.offset = start
  }
  result
}
