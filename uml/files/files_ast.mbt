///|
priv enum Entry {
  Folder(String, Directory)
  File(String)
  Note(Array[String])
}

///|
priv struct Directory {
  entries : Array[Entry]
  folders : Map[String, Directory]
}

///|
fn Directory::new() -> Directory {
  { entries: [], folders: {}, }
}

///|
fn Directory::folder(self : Directory, name : String) -> Directory {
  if self.folders.get(name) is Some(folder) {
    return folder
  }
  let folder = Directory::new()
  self.folders[name] = folder
  self.entries.push(Folder(name, folder))
  folder
}

///|
fn Directory::add_path(self : Directory, path : String) -> Directory? {
  let parts = path.split("/").to_array()
  let mut directory = self
  for index, part in parts {
    if index == parts.length() - 1 {
      // A trailing slash declares a folder but does not create a file owner.
      if !part.is_empty() || index == 0 {
        directory.entries.push(File(part.to_owned()))
        return Some(directory)
      }
    } else {
      directory = directory.folder(part.to_owned())
    }
  }
  None
}

///|
pub struct FilesDiagram {
  priv root : Directory
  priv style : @style.DocumentStyle
}

///|
pub fn parse(lines : Array[String]) -> FilesDiagram {
  let root = Directory::new()
  let style = @style.DocumentStyle::empty()
  let mut note_owner = root
  let mut note : Array[String]? = None
  let mut cursor = 0
  while cursor < lines.length() {
    let line = lines[cursor].trim_end(chars="\r").to_owned()
    cursor += 1
    if note is Some(body) {
      if line.has_prefix("</note>") {
        note = None
      } else {
        body.push(line)
      }
    } else if line.has_prefix("/") {
      note_owner = root.add_path(line[1:].to_owned()).unwrap_or(root)
    } else if line.has_prefix("<note>") {
      // Notes append to the last file's parent, not to the file or last folder.
      let body = []
      note_owner.entries.push(Note(body))
      note = Some(body)
    } else if line.trim() == "<style>" {
      ignore(
        @style.consume_style_body(
          () => {
            if cursor >= lines.length() {
              None
            } else {
              let next = lines[cursor]
              cursor += 1
              Some(next)
            }
          },
          directive => style.apply(directive),
        ),
      )
    } else if @style.parse_style_directive(line) is Some(directive) {
      style.apply(directive)
    }
  }
  { root, style, }
}
