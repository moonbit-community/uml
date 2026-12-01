///|
/// The parsed PlantUML document. Diagram-specific state stays in its own package.
pub enum Diagram {
  Sequence(@seq.SequenceDiagram)
  Activity(@flow.ActivityDiagram)
  LegacyActivity(@flow.StateDiagram)
  Entity(@entity.EntityDiagram)
  State(@flow.StateDiagram)
  Mindmap(@tree.MindmapDiagram)
  Wbs(@tree.WbsDiagram)
  Timing(@flow.TimingDiagram)
  Mbti(@entity.MbtiDiagram)
  Json(@structured.StructuredDiagram)
  Yaml(@structured.StructuredDiagram)
  Toml(@structured.StructuredDiagram)
  Hcl(@structured.StructuredDiagram)
  Dot(DotDiagram)
  Files(@files.FilesDiagram)
  Ebnf(@railroad.EbnfDiagram)
  Regex(@railroad.RegexDiagram)
  Git(@gitdiagram.GitDiagram)
  Ditaa(@ditaa.DitaaDiagram)
  Nwdiag(@nwdiag.NwdiagDiagram)
  Packet(@packet.PacketDiagram)
  Board(@board.BoardDiagram)
  Flow(@flowdiagram.FlowDiagram)
  Chart(@chart.ChartDiagram)
  Salt(@salt.SaltDiagram)
  Wire(@wire.WireDiagram)
  Chen(@chen.ChenDiagram)
  Gantt(@gantt.GanttDiagram)
  Bpm(@bpm.BpmDiagram)
}

///|
pub struct Document {
  diagram : Diagram
}

///|
/// Major PlantUML diagram families supported by the document dispatcher.
pub(all) enum DiagramKind {
  Sequence
  Class
  Activity
  State
  Component
  Deployment
  Object
  UseCase
  Mindmap
  Wbs
  Timing
  Mbti
  Json
  Yaml
  Toml
  Hcl
  Dot
  Files
  Ebnf
  Regex
  Git
  Ditaa
  Nwdiag
  Packet
  Board
  Flow
  Chart
  Salt
  Wire
  Chen
  Gantt
  Bpm
}

///|
/// Render a parsed document to standalone SVG without host-managed controls.
pub fn Document::render_svg(
  self : Document,
  measurer~ : @metrics.Measurer,
  graphviz_context~ : @graphviz_text.Context,
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
) -> String raise {
  self.diagram.render_svg(measurer~, graphviz_context~, color_scheme~)
}

///|
/// Parse a PlantUML source with the document heuristics and render the
/// selected diagram family to SVG.
///
/// The host provides both UML's `measurer` and Graphviz's `graphviz_context`.
/// Parsing uses neither, and parsed styles are not mutated by rendering.
/// Raw DOT uses the supplied Graphviz context, not UML's measurer.
///
/// `color_scheme` is the cross-diagram theme boundary. `text` and `line` are
/// required (the ink colors that become unreadable in a dark theme), and every
/// other role may be a CSS variable or a literal color. Diagram renderers own
/// skinparam precedence and the mapping from their role group to SVG elements.
pub fn render_svg(
  source : String,
  measurer~ : @metrics.Measurer,
  graphviz_context~ : @graphviz_text.Context,
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
) -> String raise {
  parse(source).render_svg(measurer~, graphviz_context~, color_scheme~)
}

///|
/// Render a source as an inline SVG for a host that handles member toggles.
/// See `Document::render_embedded_svg` for the host contract.
pub fn render_embedded_svg(
  source : String,
  measurer~ : @metrics.Measurer,
  graphviz_context~ : @graphviz_text.Context,
  member_states~ : Map[String, @entity.ClassMemberState],
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
  mbti_render_options~ : @entity.MbtiRenderOptions = @entity.MbtiRenderOptions::default(),
) -> String raise {
  parse(source).render_embedded_svg(
    measurer~,
    graphviz_context~,
    member_states~,
    color_scheme~,
    mbti_render_options~,
  )
}

///|
/// Render a parsed document for an interactive host. Class and MBTI controls
/// expose `data-member-node`, `data-member-section`, and `aria-expanded`.
/// The host handles activation and rerenders with `member_states` keyed by
/// qualified node code. Class members default closed; MBTI uses its options.
/// The markup remains SVG; no HTML or event handlers are embedded.
pub fn Document::render_embedded_svg(
  self : Document,
  measurer~ : @metrics.Measurer,
  graphviz_context~ : @graphviz_text.Context,
  member_states~ : Map[String, @entity.ClassMemberState],
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
  mbti_render_options~ : @entity.MbtiRenderOptions = @entity.MbtiRenderOptions::default(),
) -> String raise {
  self.diagram.render_svg_with(
    @style.RenderContext::new(measurer, graphviz_context~),
    color_scheme,
    member_interaction={
      states: member_states,
      mbti_defaults: mbti_render_options,
    },
  )
}

///|
/// Render a parsed diagram family to standalone SVG.
pub fn Diagram::render_svg(
  self : Diagram,
  measurer~ : @metrics.Measurer,
  graphviz_context~ : @graphviz_text.Context,
  color_scheme~ : @style.ColorScheme = @style.ColorScheme::default(),
) -> String raise {
  self.render_svg_with(
    @style.RenderContext::new(measurer, graphviz_context~),
    color_scheme,
  )
}

///|
fn Diagram::render_svg_with(
  self : Diagram,
  text_context : @style.RenderContext,
  color_scheme : @style.ColorScheme,
  member_interaction? : @render.MemberInteraction,
) -> String raise {
  match self {
    Sequence(diagram) =>
      @render.render_sequence_svg(text_context, diagram, color_scheme~)
    Activity(diagram) =>
      @render.render_activity_svg(text_context, diagram, color_scheme~)
    LegacyActivity(diagram) =>
      @render.render_legacy_activity_svg(text_context, diagram, color_scheme~)
    Entity(diagram) =>
      @render.render_entity_svg(
        text_context,
        diagram,
        color_scheme~,
        member_interaction?,
      )
    State(diagram) =>
      @render.render_state_svg(text_context, diagram, color_scheme~)
    Mindmap(diagram) =>
      @render.render_mindmap_svg(text_context, diagram, color_scheme~)
    Wbs(diagram) => @render.render_wbs_svg(text_context, diagram, color_scheme~)
    Timing(diagram) =>
      @render.render_timing_svg(text_context, diagram, color_scheme~)
    Mbti(diagram) =>
      @render.render_mbti_svg(
        text_context,
        diagram,
        color_scheme~,
        member_interaction?,
      )
    Json(diagram) | Yaml(diagram) | Toml(diagram) | Hcl(diagram) =>
      @render.render_structured_svg(text_context, diagram, color_scheme~)
    Dot(diagram) =>
      diagram.render_svg(
        graphviz_context=text_context.graphviz_context,
        color_scheme~,
      )
    Files(diagram) => diagram.render_svg(text_context, color_scheme~)
    Ebnf(diagram) => diagram.render_svg(text_context, color_scheme~)
    Regex(diagram) => diagram.render_svg(text_context, color_scheme~)
    Git(diagram) => diagram.render_svg(text_context, color_scheme~)
    Ditaa(diagram) => diagram.render_svg(color_scheme~)
    Nwdiag(diagram) => diagram.render_svg(text_context, color_scheme~)
    Packet(diagram) => diagram.render_svg(text_context, color_scheme~)
    Board(diagram) => diagram.render_svg(text_context, color_scheme~)
    Flow(diagram) => diagram.render_svg(text_context, color_scheme~)
    Chart(diagram) => diagram.render_svg(text_context, color_scheme~)
    Salt(diagram) => diagram.render_svg(text_context, color_scheme~)
    Wire(diagram) => diagram.render_svg(text_context, color_scheme~)
    Chen(diagram) => diagram.render_svg(text_context, color_scheme~)
    Gantt(diagram) => diagram.render_svg(text_context, color_scheme~)
    Bpm(diagram) => diagram.render_svg(text_context, color_scheme~)
  }
}

///|
pub fn Document::kind(self : Document) -> DiagramKind {
  match self.diagram {
    Sequence(_) => Sequence
    Activity(_) | LegacyActivity(_) => Activity
    Entity(diagram) =>
      match diagram.family {
        ClassDiagram => Class
        ObjectDiagram => Object
        ComponentDiagram => Component
        DeploymentDiagram => Deployment
        UseCaseDiagram => UseCase
        Mbti => Mbti
      }
    State(_) => State
    Mindmap(_) => Mindmap
    Wbs(_) => Wbs
    Timing(_) => Timing
    Mbti(_) => Mbti
    Json(_) => Json
    Yaml(_) => Yaml
    Toml(_) => Toml
    Hcl(_) => Hcl
    Dot(_) => Dot
    Files(_) => Files
    Ebnf(_) => Ebnf
    Regex(_) => Regex
    Git(_) => Git
    Ditaa(_) => Ditaa
    Nwdiag(_) => Nwdiag
    Packet(_) => Packet
    Board(_) => Board
    Flow(_) => Flow
    Chart(_) => Chart
    Salt(_) => Salt
    Wire(_) => Wire
    Chen(_) => Chen
    Gantt(_) => Gantt
    Bpm(_) => Bpm
  }
}

///|
/// Parse a source into the diagram family its syntax selects.
///
/// The `is_*_source` heuristics run in priority order, mirroring PlantUML's
/// per-diagram factory selection; the entity-grammar facades are selected by
/// one classifier scan. A source matching none of them fails.
pub fn parse(source : String) -> Document raise {
  if parse_text_tool(source) is Some(diagram) {
    return { diagram, }
  }
  match () {
    _ if @parser.is_mbti_source(source) =>
      { diagram: Mbti(@parser.parse_mbti(source)), }
    _ if is_json_source(source) =>
      { diagram: Json(@parser.parse_structured_json(source)), }
    _ if is_yaml_source(source) =>
      { diagram: Yaml(@parser.parse_structured_yaml(source)), }
    _ if is_toml_source(source) =>
      { diagram: Toml(@parser.parse_structured_toml(source)), }
    _ if is_dot_source(source) => { diagram: Dot(parse_dot_source(source)), }
    _ if is_mindmap_source(source) =>
      { diagram: Mindmap(@parser.parse_mindmap(source)), }
    _ if is_wbs_source(source) => { diagram: Wbs(@parser.parse_wbs(source)), }
    _ if is_timing_source(source) =>
      { diagram: Timing(@parser.parse_timing(source)), }
    _ if try_parse_sequence(source) is Some(diagram) =>
      { diagram: Sequence(diagram), }
    _ if meaningful_source_lines(source).any(is_mixing_directive) =>
      {
        diagram: Entity(
          @parser.parse_entity(source, family=@entity.ClassDiagram),
        ),
      }
    _ if @parser.is_legacy_activity(meaningful_source_lines(source).join("\n")) =>
      { diagram: LegacyActivity(@parser.parse_legacy_activity(source)), } catch {
        error => {
          guard is_state_source(source) else { raise error }
          { diagram: State(@parser.parse_state(source)), }
        }
      }
    _ if is_activity_source(source) =>
      { diagram: Activity(@parser.parse_activity(source)), }
    _ if is_state_source(source) =>
      { diagram: State(@parser.parse_state(source)), }
    _ if entity_family_from_lines(meaningful_source_lines(source))
      is Some(family) =>
      { diagram: Entity(@parser.parse_entity(source, family~)), }
    _ if has_sequence_commands(source) =>
      { diagram: Sequence(@parser.parse_sequence(source)), }
    _ => raise @tokenizer.SyntaxError(1, "unknown diagram")
  }
}
