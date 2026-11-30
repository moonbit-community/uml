///|
using @html {button, div, h1, li, textarea, ul}

///|
using @rabbita {type Html, type Val}

///|
#derive(Eq, Debug)
enum Theme {
  Light
  Dark
}

///|
pub extend Theme with Eq::{not_equal, equal}

///|
pub extend Theme with Debug::{to_repr}

///|
fn Theme::css_name(self : Theme) -> String {
  match self {
    Light => "light"
    Dark => "dark"
  }
}

///|
fn Theme::toggle(self : Theme) -> Theme {
  match self {
    Light => Dark
    Dark => Light
  }
}

///|
enum Msg {
  EditorChanged(String)
  FileSelected(String)
  SizesChanged(Array[Int32])
  ManifestLoaded(Result[Map[String, Array[String]], String])
  SourceLoaded(String, Result[String, String])
  ThemeToggled
  MemberToggled(String, String, Bool)
}

///|
#derive(Eq)
struct AppState {
  active_file : String
  source : String
  sizes : Array[Int32]
  categories : Map[String, Array[String]]
  sources : Map[String, String]
  load_error : String?
  theme : Theme
  member_states : Map[String, @entity.ClassMemberState]
  member_revision : Int32
}

///|
pub extend AppState with Eq::{not_equal, equal}

///|
fn update(
  state : AppState,
  msg : Msg,
  emit : @rabbita.Emit[Msg],
) -> (AppState, @cmd.Cmd) {
  match msg {
    EditorChanged(value) =>
      ({ ..state, source: value, member_states: {}, }, @cmd.none)
    FileSelected(file) => (select_source(state, file), @cmd.none)
    SizesChanged(sizes) => ({ ..state, sizes, }, @cmd.none)
    ManifestLoaded(Ok(categories)) =>
      ({ ..state, categories, }, fetch_sources_cmd(emit, categories))
    ManifestLoaded(Err(error)) =>
      ({ ..state, load_error: Some(error), }, @cmd.none)
    SourceLoaded(path, Ok(source)) =>
      (apply_source(state, path, source), @cmd.none)
    SourceLoaded(path, Err(_)) => (apply_source(state, path, ""), @cmd.none)
    ThemeToggled => (toggle_theme(state), apply_theme(state.theme.toggle()))
    MemberToggled(code, section, expanded) =>
      (
        toggle_member(state, code, section, expanded),
        focus_member(code, section),
      )
  }
}

///|
fn toggle_theme(state : AppState) -> AppState {
  { ..state, theme: state.theme.toggle(), }
}

///|
fn apply_theme(theme : Theme) -> @cmd.Cmd {
  @cmd.custom_cmd(_ => {
    if @dom.document().get_document_element() is Some(element) {
      element.set_attribute("data-theme", theme.css_name())
    }
  })
}

///|
fn select_source(state : AppState, path : String) -> AppState {
  {
    ..state,
    active_file: path,
    source: state.sources.get(path).unwrap_or(""),
    member_states: {},
  }
}

///|
fn example_count(categories : Map[String, Array[String]]) -> Int32 {
  let mut total = 0
  for _, files in categories {
    total += files.length()
  }
  total
}

///|
fn first_path(categories : Map[String, Array[String]]) -> String? {
  for cat, files in categories {
    if files.length() > 0 {
      return Some("\{cat}/\{files[0]}")
    }
  }
  None
}

///|
fn apply_source(state : AppState, path : String, source : String) -> AppState {
  state.sources[path] = source
  if path == state.active_file {
    { ..state, source, }
  } else if state.active_file == "" &&
    state.sources.length() == example_count(state.categories) {
    match first_path(state.categories) {
      Some(first) =>
        {
          ..state,
          active_file: first,
          source: state.sources.get(first).unwrap_or(""),
        }
      None => state
    }
  } else {
    state
  }
}

///|
fn workspace_default_sizes() -> Array[Int32] {
  [18, 32, 50]
}

///|
fn workspace_min_sizes() -> Array[Int32] {
  [16, 24, 18]
}

///|
fn workspace_max_sizes() -> Array[Int32] {
  [52, 68, 54]
}

///|
fn initial_state() -> AppState {
  {
    active_file: "",
    source: "",
    sizes: workspace_default_sizes(),
    categories: Map([]),
    sources: Map([]),
    load_error: None,
    theme: Light,
    member_states: {},
    member_revision: 0,
  }
}

///|
fn app_state_tag(state : AppState) -> String {
  "\{state.active_file}|\{state.source}|\{state.categories.length()}|\{state.load_error.unwrap_or("")}|\{state.theme.css_name()}|\{state.member_revision}"
}

///|
fn file_panel(state : AppState, emit : @rabbita.Emit[Msg]) -> Html {
  let file_item = (cat : String, file : String) => {
    let path = "\{cat}/\{file}"
    li(
      button(
        class="file-item",
        attrs=@html.Attrs::build().aria_current(
          if state.active_file == path {
            "true"
          } else {
            "false"
          },
        ),
        on_click=emit(FileSelected(path)),
        file,
      ),
    )
  }
  div(class="file-panel") <| [
    div(class="panel-header") <| [
      h1(class="panel-title", "Examples"),
      theme_toggle(state, emit),
    ],
    if state.load_error is Some(_) {
      div(class="file-placeholder", "加载失败")
    } else if state.categories.is_empty() {
      div(class="file-placeholder", "加载中…")
    } else {
      ul(class="file-list") <| ({
        let items : Array[Html] = []
        for cat, files in state.categories {
          items.push(li(class="file-category", cat))
          for file in files {
            items.push(file_item(cat, file))
          }
        }
        items
      })
    },
  ]
}

///|
fn editor_panel(state : AppState, emit : @rabbita.Emit[Msg]) -> Html {
  div(class="editor-panel") <| [
    h1(class="panel-title", "Source"),
    textarea(
      "",
      class="editor",
      value=state.source,
      on_input=emit.map(value => EditorChanged(value)),
    ),
  ]
}

///|
fn theme_toggle(state : AppState, emit : @rabbita.Emit[Msg]) -> Html {
  let target = state.theme.toggle()
  button(
    class="theme-toggle",
    title=if target is Dark {
      "Switch to dark theme"
    } else {
      "Switch to light theme"
    },
    on_click=emit(ThemeToggled),
    if target is Dark {
      "Dark"
    } else {
      "Light"
    },
  )
}

///|
#warnings("-alert_xss_vulnerable")
fn preview_content(state : AppState, emit : @rabbita.Emit[Msg]) -> Array[Html] {
  if state.load_error is Some(error) {
    [div(class="preview-message", error)]
  } else if state.source == "" {
    [div(class="preview-message", "加载中…")]
  } else {
    let svg = render_source_svg(state.source, state.member_states)
    [
      div(
        attrs=@html.Attrs::build()
          .inner_html(svg)
          .on_click(event => activate_member(event.as_event(), emit))
          .on_keydown(event => {
            if event.key() == "Enter" || event.key() == " " {
              activate_member(event.as_event(), emit)
            } else {
              @cmd.none
            }
          }),
        "",
      ),
    ]
  }
}

///|
fn preview_panel(state : AppState, emit : @rabbita.Emit[Msg]) -> Html {
  div(class="preview-panel") <| [
    h1(class="panel-title", "Preview"),
    div(class="preview") <| preview_content(state, emit),
  ]
}

///|
fn workspace(state : AppState, emit : @rabbita.Emit[Msg]) -> Val[Html] {
  @rui.resizable_group(
    id="workspace-resizable",
    default_sizes=state.sizes,
    min_sizes=workspace_min_sizes(),
    max_sizes=workspace_max_sizes(),
    orientation=@rui.Horizontal,
    on_resize=@cmd.Emit(sizes => emit(SizesChanged(sizes))),
    class="workspace",
    scope => {
      @html.fragment([
        @rui.resizable_group_panel(
          scope~,
          index=0,
          style=["height:100%"],
          file_panel(state, emit),
        ),
        @rui.resizable_group_handle(
          scope~,
          between=0,
          with_handle=true,
          aria_label="Resize files and editor",
        ),
        @rui.resizable_group_panel(
          scope~,
          index=1,
          style=["height:100%"],
          editor_panel(state, emit),
        ),
        @rui.resizable_group_handle(
          scope~,
          between=1,
          with_handle=true,
          aria_label="Resize editor and preview",
        ),
        @rui.resizable_group_panel(
          scope~,
          index=2,
          style=["height:100%"],
          preview_panel(state, emit),
        ),
      ])
    },
  )
}

///|
fn app() -> Val[Html] {
  let (state, emit) = @rabbita.create_state_with_init(
    init=emit => (initial_state(), fetch_manifest_cmd(emit)),
    update~,
  )
  state.switch_by(state => workspace(state, emit), by=app_state_tag)
}

///|
fn main {
  @rabbita.new(app).mount("app")
}
