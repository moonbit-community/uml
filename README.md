# uml

A MoonBit project that converts UML strings to SVG, aiming to align with PlantUML's behavior, including its layout.

| Sequence | Class |
|---|---|
| ![Sequence diagram](./uml/__snapshot__/sequence.svg) | ![Class diagram](./uml/__snapshot__/class.svg) |

| Mindmap | JSON |
|---|---|
| ![Mindmap diagram](./uml/__snapshot__/mindmap.svg) | ![JSON diagram](./uml/__snapshot__/json.svg) |

Every image above is a snapshot of an executable example in the
[library README](./uml/README.mbt.md). Run `moon test -p moonbit-community/uml --update`
from the `uml/` directory to update [`uml/__snapshot__/`](./uml/__snapshot__/)
using the local implementation. See the library README for the full gallery
and API walkthrough.

## Supported diagrams

These statuses describe SVG rendering support, not full PlantUML syntax,
style, or layout compatibility.

### Standard UML diagrams

| Diagram | Kind | Status |
|---|---|---|
| Class | structure | supported |
| Object | structure | supported |
| Component | structure | supported |
| Deployment | structure | supported |
| Package | structure | supported via class grammar |
| Composite Structure | structure | no dedicated implementation |
| Profile | structure | no dedicated implementation |
| Use Case | behavior | supported |
| Activity | behavior | supported |
| State Machine | behavior | supported |
| Sequence | interaction | supported |
| Timing | interaction | main SVG pipeline implemented |
| Communication | interaction | no dedicated implementation |
| Interaction Overview | interaction | no dedicated implementation |

### Project extensions

TOML and MBTI are supported by this project and are not PlantUML diagram types.

### PlantUML extensions

| Diagram | Status |
|---|---|
| Mindmap | supported |
| WBS | main SVG pipeline implemented |
| JSON | supported |
| YAML | supported |
| DOT | supported |
| IE entity-relationship | `entity` declarations and crow's-foot relations supported via class grammar |
| BPM (`@startbpm`) | actions, branches, and named gateways; not full BPMN |
| Gantt (`@startgantt`, `@startproject`) | dated tasks, dependencies, milestones, a daily ruler, and work calendars |
| Nwdiag (`@startnwdiag`) | network rows, shared hosts, and addresses |
| Salt | grid wireframes, form controls, menus, tabs, and tree tables |
| Wire | nested components, connectors, ports, and buses |
| Packet | bit ranges, wrapping, and bidirectional scales |
| Chart | bars, lines, areas, scatter points, stacking, and a secondary value axis |
| Chen entity-relationship (`@startchen`) | entities, relationships, attributes, cardinality, specialization, and unions |
| EBNF | railroad diagrams for productions |
| Regex | railroad diagrams; patterns are not executed |
| Git | commits, refs, and merges from source text |
| Files | directory trees and notes |
| Board | activity columns and release cards |
| HCL | configuration blocks rendered as data trees |
| Flow | directional tiles and links |
| Ditaa | native SVG for common ASCII shapes and connectors |

PlantUML's Nwdiag renderer is not the broader blockdiag suite (`seqdiag`,
`actdiag`, `blockdiag`, and `rackdiag`). Chronology and JCCKit are not listed
as compatibility gaps because their factories are disabled in the reference
PlantUML checkout.

WBS sources use `@startwbs` / `@endwbs` and render through
`moonbit-community/uml/api.render_svg`. The main SVG pipeline includes the root fork,
left/right subtrees, boxed and boxless nodes, pseudo nodes, multiline labels,
sibling auto width, cross links, and document text. Its layout follows
PlantUML's `Fork`, `ITFComposed`, and `ITFLeaf`; this status does not claim full
PlantUML syntax or style compatibility. Runnable sources are in
[`live/public/examples/wbs/`](./live/public/examples/wbs/).

Timing diagrams render through the same API using `@startuml` with `robust`,
`concise`, `rectangle`, `binary`, `clock`, or `analog` player declarations.
The main SVG pipeline follows PlantUML's `TimingRuler`, player frames, and
individual panel algorithms, including constraints, message projections,
notes, highlights, compact mode, and manual/hidden time axes. This status
does not claim full PlantUML syntax or style compatibility. Sources are in
[`live/public/examples/timing/`](./live/public/examples/timing/).
