///|
let text_measurer : @metrics.Measurer = @heuristic.measurer()

///|
let graphviz_context : @graphviz_text.Context = @graphviz_heuristic.context()

///|
let version : String = "0.1.0"

///|
let about : String =
  #|Render PlantUML diagrams as SVG.
  #|
  #|Run it from mooncakes.io without installing (the binary is fetched and
  #|cached on first use; pin a version with moonbit-community/uml-cli/uml@<version>):
  #|
  #|  moonx moonbit-community/uml-cli/uml diagram.puml > diagram.svg
  #|  moonx moonbit-community/uml-cli/uml render diagram.puml -o diagram.svg
  #|  moonx moonbit-community/uml-cli/uml check diagram.puml
  #|
  #|`mod` reads a `moon tree --package --json` dependency graph from stdin and
  #|prints it as SVG (default) or D2 (`--format d2`) to stdout. By default it
  #|keeps packages with `in > 1 or out > 1` together with the edges touching
  #|them; `--keep` replaces the selection rule (`>1`, `==max`, `in>1 && out>1`,
  #|...), repeatable as a union. `--stats` prints the in/out degree minima and
  #|maxima instead of rendering.
  #|
  #|Exit codes:
  #|  0  success
  #|  1  the file could not be read or rendered; a human-readable error is
  #|     printed to stdout
  #|  2  usage error (unknown subcommand or missing file argument)
  #|
  #|`render` prints the SVG to stdout unless `--output` names a file; it never
  #|rewrites the input file.

///|
fn output_option() -> @argparse.OptionArg {
  @argparse.OptionArg::OptionArg(
    "output",
    short='o',
    long="output",
    about="Write the SVG to this path instead of stdout.",
  )
}

///|
fn format_option() -> @argparse.OptionArg {
  @argparse.OptionArg::OptionArg(
    "format",
    long="format",
    about="Output format for `mod`: svg (default) or d2.",
  )
}

///|
fn keep_option() -> @argparse.OptionArg {
  @argparse.OptionArg::OptionArg(
    "keep",
    long="keep",
    action=@argparse.OptionAction::Append,
    about="Keep only packages matching this in/out rule (repeatable; union).",
  )
}

///|
fn related_edges_option() -> @argparse.OptionArg {
  @argparse.OptionArg::OptionArg(
    "related_edges",
    long="related-edges",
    about="Which edges to draw: neighborhood (default) or induced.",
  )
}

///|
fn stats_flag() -> @argparse.FlagArg {
  @argparse.FlagArg::FlagArg(
    "stats",
    long="stats",
    about="Print the in/out degree minima and maxima instead of rendering.",
  )
}

///|
fn uml_command() -> @argparse.Command {
  Command(
    "uml",
    about~,
    version~,
    arg_required_else_help=true,
    positionals=[PositionArg("file", about="Render PlantUML and print SVG.")],
    options=[output_option()],
    subcommands=[
      Command(
        "render",
        about="Render PlantUML and print SVG.",
        positionals=[
          PositionArg(
            "file",
            about="PlantUML file to render.",
            num_args=@argparse.ValueRange::single(),
          ),
        ],
        options=[output_option()],
      ),
      Command(
        "check",
        about="Parse PlantUML and report the detected diagram kind.",
        positionals=[
          PositionArg(
            "file",
            about="PlantUML file to validate.",
            num_args=@argparse.ValueRange::single(),
          ),
        ],
      ),
      Command(
        "mod",
        about="Render a package dependency graph from stdin as SVG or D2.",
        options=[format_option(), keep_option(), related_edges_option()],
        flags=[stats_flag()],
      ),
    ],
  )
}

///|
/// The default scheme over a white canvas, so standalone CLI output stays
/// readable on a bare page (the library default canvas is transparent).
fn cli_scheme() -> @style.ColorScheme {
  @style.ColorScheme::default().with_canvas("white")
}

///|
fn main {
  let code = run(@env.args()[1:])
  if code != 0 {
    @env.exit(code)
  }
}

///|
async fn run(args : ArrayView[String]) -> Int32 {
  let matches = @argparse.parse(uml_command(), argv=args, env=Map([])) catch {
    err => {
      println(err)
      return 2
    }
  }
  match matches.subcommand {
    Some(("render", child)) => dispatch_file(child, render_file)
    Some(("check", child)) => dispatch_file(child, check_file)
    Some(("mod", child)) => package_dep(child)
    Some((name, _)) => {
      println("error: unsupported command `\{name}`")
      2
    }
    None => dispatch_file(matches, render_file)
  }
}

///|
fn dispatch_file(
  matches : @argparse.Matches,
  action : (String, @argparse.Matches) -> Int32,
) -> Int32 {
  match matches.values.get("file") {
    Some([path]) => action(path, matches)
    _ => 2
  }
}

///|
fn render_file(path : String, matches : @argparse.Matches) -> Int32 {
  let source = @fs.read_file_to_string(path) catch {
    IOError(message) => {
      println("error: failed to read \{path}: \{message}")
      return 1
    }
  }
  let svg = @api.render_svg(
    source,
    measurer=text_measurer,
    graphviz_context~,
    color_scheme=cli_scheme(),
  ) catch {
    err => {
      println(render_error(path, "render", err))
      return 1
    }
  }
  match matches.values.get("output") {
    Some([target]) =>
      try @fs.write_string_to_file(target, svg) catch {
        IOError(message) => {
          println("error: failed to write \{target}: \{message}")
          1
        }
      } noraise {
        _ => 0
      }
    _ => {
      println(svg)
      0
    }
  }
}

///|
fn check_file(path : String, _matches : @argparse.Matches) -> Int32 {
  let source = @fs.read_file_to_string(path) catch {
    IOError(message) => {
      println("error: failed to read \{path}: \{message}")
      return 1
    }
  }
  let document = @api.parse(source) catch {
    err => {
      println(render_error(path, "parse", err))
      return 1
    }
  }
  println("\{path}: OK (\{kind_name(document.kind())} diagram)")
  0
}

///|
async fn package_dep(matches : @argparse.Matches) -> Int32 {
  let source = @stdio.stdin.text.read_all() catch {
    err => {
      let err : Error = err
      println("error: failed to read stdin: \{err}")
      return 1
    }
  }
  if matches.flags.get("stats").unwrap_or(false) {
    let stats = @api.package_dep_stats(source) catch {
      err => {
        println(render_error("<stdin>", "stats", err))
        return 1
      }
    }
    println("in: min \{stats.min_in}, max \{stats.max_in}")
    println("out: min \{stats.min_out}, max \{stats.max_out}")
    return 0
  }
  let format = match matches.values.get("format") {
    Some([value]) => value
    _ => "svg"
  }
  let related_edges = match matches.values.get("related_edges") {
    Some(["induced"]) => @api.RelatedEdges::Induced
    _ => @api.RelatedEdges::Neighborhood
  }
  let keep_node = match matches.values.get("keep") {
    Some(rules) => {
      let predicates = rules.map(parse_keep_rule) catch {
        KeepRuleError::Invalid(message~) => {
          println("error: invalid keep rule: \{message}")
          return 1
        }
      }
      Some((degrees : @api.InOutDegrees) => {
        predicates.any(predicate => predicate(degrees))
      })
    }
    None => None
  }
  let render = (src : String) => {
    match format {
      "d2" =>
        match keep_node {
          Some(keep_node) =>
            @api.render_package_dep_d2(src, keep_node~, related_edges~)
          None => @api.render_package_dep_d2(src, related_edges~)
        }
      _ =>
        match keep_node {
          Some(keep_node) =>
            @api.render_package_dep_svg(
              src,
              graphviz_context~,
              color_scheme=cli_scheme(),
              keep_node~,
              related_edges~,
            )
          None =>
            @api.render_package_dep_svg(
              src,
              graphviz_context~,
              color_scheme=cli_scheme(),
              related_edges~,
            )
        }
    }
  }
  let output = render(source) catch {
    err => {
      println(render_error("<stdin>", "render", err))
      return 1
    }
  }
  println(output)
  0
}

///|
fn render_error(path : String, action : String, err : Error) -> String {
  match err {
    @tokenizer.SyntaxError(line, message) =>
      "error: \{path}:\{line}: \{message}"
    _ => "error: failed to \{action} \{path}: \{err}"
  }
}

///|
fn kind_name(kind : @api.DiagramKind) -> String {
  match kind {
    Sequence => "sequence"
    Class => "class"
    Activity => "activity"
    State => "state"
    Component => "component"
    Deployment => "deployment"
    Object => "object"
    UseCase => "use case"
    Mindmap => "mindmap"
    Wbs => "wbs"
    Timing => "timing"
    Mbti => "mbti"
    Json => "json"
    Yaml => "yaml"
    Toml => "toml"
    Hcl => "hcl"
    Dot => "dot"
    Files => "files"
    Ebnf => "ebnf"
    Regex => "regex"
    Git => "git"
    Ditaa => "ditaa"
    Nwdiag => "nwdiag"
    Packet => "packet"
    Board => "board"
    Flow => "flow"
    Chart => "chart"
    Salt => "salt"
    Wire => "wire"
    Chen => "chen"
    Gantt => "gantt"
    Bpm => "bpm"
  }
}
