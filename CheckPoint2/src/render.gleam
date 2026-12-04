//// Convert each shape into a list of points called a RenderPath.

import gleam/int
import shape.{
  type Path, type Point, Circle, ColorCircle, ColorLine, ColorPolygon, Line,
  Point, Polygon,
}

/// One path as canvas.mjs setDrawing consumes it (field by field): the
/// polyline, stroke colour/width, and the start and end times (in tenths of a second)
/// between which the reveal runs — so the renderer's clock needs no shape
/// knowledge.
pub type RenderPath {
  RenderPath(
    points: List(Point),
    thickness: Float,
    color: String,
    start: Float,
    end: Float,
  )
}

// ── The canvas (canvas.mjs) ───────────────────────────────────────────────────

/// Replace the drawing being animated in the page's
/// `<canvas id="animation-canvas">` element. If that element doesn't appear within
/// about 10 seconds, this logs an error to the browser console. This keeps the
/// current time, so a drawing that replaces a finished one appears complete. To
/// animate it from the start, also call reset_clock.
@external(javascript, "./canvas.mjs", "setDrawing")
pub fn set_drawing(paths: List(RenderPath)) -> Nil

/// Set the animation's speed, as a multiple of its normal speed: 1.0 is normal and
/// is where it starts, 0.0 pauses, and a negative rate plays it backward.
/// Time stops at the start of the drawing and when its last path finishes, so
/// playing a finished drawing again takes a call to reset_clock.
@external(javascript, "./canvas.mjs", "setSpeed")
pub fn set_speed(rate: Float) -> Nil

/// Jump the animation back to the start, where the canvas is empty.
@external(javascript, "./canvas.mjs", "resetClock")
pub fn reset_clock() -> Nil

/// Enable or disable the neon glow effect on rendered strokes.
@external(javascript, "./canvas.mjs", "setGlow")
pub fn set_glow(enabled: Bool) -> Nil

@external(javascript, "./canvas.mjs", "cos")
fn cos(rad: Float) -> Float

@external(javascript, "./canvas.mjs", "sin")
fn sin(rad: Float) -> Float

const pi = 3.141592653589793

fn regular_polygon_points(
  center: Point,
  radius: Float,
  sides: Int,
  rotation_deg: Float,
) -> List(Point) {
  let n = int.max(3, sides)
  let base_rad = rotation_deg *. pi /. 180.0
  let step = 2.0 *. pi /. int.to_float(n)
  polygon_vertices(0, n, center, radius, base_rad, step, [])
}

fn polygon_vertices(
  i: Int,
  n: Int,
  center: Point,
  radius: Float,
  base_rad: Float,
  step: Float,
  acc: List(Point),
) -> List(Point) {
  case i > n {
    True -> acc
    False -> {
      let angle = base_rad +. int.to_float(i) *. step
      let pt =
        Point(
          center.x +. radius *. cos(angle),
          center.y +. radius *. sin(angle),
        )
      polygon_vertices(i + 1, n, center, radius, base_rad, step, [pt, ..acc])
    }
  }
}

fn hsl_color(hue: Int) -> String {
  let h = { { hue % 360 } + 360 } % 360
  "hsl(" <> int.to_string(h) <> ", 85%, 65%)"
}

pub fn render_path(path: Path, color: String) -> RenderPath {
  case path.shape {
    Line(a, b) ->
      RenderPath([a, b], path.thickness, color, path.start, path.end)
    Circle(center, radius) ->
      RenderPath(
        regular_polygon_points(center, radius, 64, 0.0),
        path.thickness,
        color,
        path.start,
        path.end,
      )
    Polygon(center, radius, sides, rotation) ->
      RenderPath(
        regular_polygon_points(center, radius, sides, rotation),
        path.thickness,
        color,
        path.start,
        path.end,
      )
    ColorLine(a, b, hue) ->
      RenderPath([a, b], path.thickness, hsl_color(hue), path.start, path.end)
    ColorCircle(center, radius, hue) ->
      RenderPath(
        regular_polygon_points(center, radius, 64, 0.0),
        path.thickness,
        hsl_color(hue),
        path.start,
        path.end,
      )
    ColorPolygon(center, radius, sides, rotation, hue) ->
      RenderPath(
        regular_polygon_points(center, radius, sides, rotation),
        path.thickness,
        hsl_color(hue),
        path.start,
        path.end,
      )
  }
}
