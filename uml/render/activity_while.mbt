///|
priv struct LoopMeasure {
  entry : TileMeasure
  exit : TileMeasure
  body : TileMeasure
  body_axis : Double
}

///|
fn measure_loop(
  text_context : @style.RenderContext,
  entry : Int32,
  body : Array[Tile],
  exit : Int32,
  nodes : Array[@flow.ActivityNode],
  metrics : @metrics.FontMetrics,
  small_metrics : @metrics.FontMetrics,
) -> LoopMeasure {
  {
    entry: nodes[entry].size(text_context, metrics, small_metrics),
    exit: nodes[exit].size(text_context, metrics, small_metrics),
    body: measure_sequence(text_context, body, nodes, metrics, small_metrics),
    body_axis: sequence_axis(text_context, body, nodes, metrics, small_metrics),
  }
}

///|
/// FtileWhile.calculateDimensionFtile stacks the condition and body on one axis.
fn while_columns(
  measured : LoopMeasure,
  exit_label : String?,
  enter_label : String?,
  small_metrics : @metrics.FontMetrics,
) -> (Double, Double) {
  let { entry: entry_size, exit: exit_size, body: body_size, body_axis, } = measured
  let label_width = exit_label.map_or(0.0, label => {
    activity_measure(small_metrics, label).width
  })
  let left = body_axis
    .max(entry_size.width / 2 + label_width)
    .max(exit_size.width / 2)
  let down_width = enter_label.map_or(0.0, label => {
    EDGE_LABEL_OFFSET + activity_measure(small_metrics, label).width
  })
  let right = (body_size.width - body_axis)
    .max(down_width)
    .max(entry_size.width - entry_size.width / 2)
    .max(exit_size.width - exit_size.width / 2)
  (left + right + WHILE_BACK_MARGIN * 3, left + WHILE_BACK_MARGIN * 2)
}
