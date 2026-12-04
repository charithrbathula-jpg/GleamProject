//// Animator -- an application for program-generated drawings.

import builtins
import drawing
import editor
import errors
import examples
import gleam/float
import gleam/int
import gleam/list
import gleam/result
import lustre
import lustre/attribute as attr
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/event
import parser
import render
import shape.{type Path}

/// Your app's public address, once you've deployed it in Problem 13, such as
/// "https://your-username.github.io/animator/".
pub const public_url = ""

/// Set to True if you would like your app's URL included in the course gallery.
pub const include_app_in_gallery = False

/// A link to your video from Problem 14, which anyone with the link can watch.
pub const video_url = ""

/// Set to True if you would like your video included in the course gallery.
pub const include_video_in_gallery = False

const default_code = "fn draw(shape_slider: Int) -> List(Path) {\n  [Path(Line(Point(0, 0), Point(100, 100)), 0, 10, 2)]\n}\n"

// ── Model ──────────────────────────────────────────────────────────────────────

pub type Model {
  Model(
    // The code in the editor.
    source: String,
    // Whether the code editor is shown.
    code_open: Bool,
    // Empty when the current drawing evaluated, otherwise the error text.
    output: String,
    // The value passed to draw, in [0, 100].
    shape_slider: Int,
    // Playback rate. 1.0 is normal speed, 0 pauses, and negative plays backward.
    speed: Float,
    // The name of the drawing selected in the menu.
    drawing: String,
    // Whether neon glow mode is enabled on the canvas.
    glow: Bool,
  )
}

pub type Msg {
  SetCode(String)
  SetShapeSlider(String)
  SetSpeed(String)
  SelectDrawing(String)
  ToggleGlow
  Replay

  // Layout controls
  ToggleCode
}

// ── Init ───────────────────────────────────────────────────────────────────────

pub fn init(_flags: Nil) -> #(Model, Effect(Msg)) {
  let #(name, source) = initial_drawing()
  #(
    Model(
      source: source,
      code_open: True,
      output: "",
      shape_slider: 50,
      speed: 1.0,
      drawing: name,
      glow: False,
    ),
    // Effects that happen automatically at the start go here.
    effect.batch([
      editor.mount(source, SetCode),
      effect.from(fn(dispatch) { dispatch(SetCode(source)) }),
    ]),
  )
}

fn initial_drawing() -> #(String, String) {
  case examples.all {
    [#(name, source), ..] -> #(name, source)
    [] -> #("line", default_code)
  }
}

// Parse and evaluate a draw function at the given shape-slider value, returning
// the rendered paths on success, or a human-readable message on failure.
fn run_source(shape_slider: Int, source: String) -> Result(List(Path), String) {
  case parser.parse_program(source, builtins.global_frame()) {
    Error(msg) -> Error(msg)
    Ok(program) ->
      drawing.try_draw(shape_slider, program)
      // Convert Error(EvalError) to Error(String) with a useful error message.
      |> result.map_error(errors.error_message)
  }
}

// ── Update ─────────────────────────────────────────────────────────────────────

pub fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    ToggleCode -> #(Model(..model, code_open: !model.code_open), effect.none())

    // After each keystroke in the editor, evaluate user code and report errors.
    SetCode(text) -> present(model, text, model.shape_slider)

    SetShapeSlider(text) ->
      case int.parse(text) {
        Ok(n) -> present(model, model.source, n)
        Error(Nil) -> #(model, effect.none())
      }

    SetSpeed(text) ->
      case float.parse(text) {
        Ok(rate) -> #(
          Model(..model, speed: rate),
          effect.from(fn(_) { render.set_speed(rate) }),
        )
        Error(Nil) -> #(model, effect.none())
      }

    SelectDrawing(name) ->
      case list.key_find(examples.all, name) {
        Error(Nil) -> #(model, effect.none())
        Ok(source) -> {
          let #(next, draw) =
            present(Model(..model, drawing: name), source, model.shape_slider)
          #(next, effect.batch([editor.mount(source, SetCode), draw]))
        }
      }

    ToggleGlow -> {
      let next_glow = !model.glow
      #(
        Model(..model, glow: next_glow),
        effect.from(fn(_) { render.set_glow(next_glow) }),
      )
    }

    Replay -> #(model, effect.from(fn(_) { render.reset_clock() }))
  }
}

fn present(
  model: Model,
  source: String,
  shape_slider: Int,
) -> #(Model, Effect(Msg)) {
  case run_source(shape_slider, source) {
    Ok(paths) -> #(
      Model(..model, source: source, shape_slider: shape_slider, output: ""),
      show_drawing(paths),
    )
    Error(message) -> #(
      Model(
        ..model,
        source: source,
        shape_slider: shape_slider,
        output: message,
      ),
      show_drawing([]),
    )
  }
}

fn show_drawing(paths: List(Path)) -> Effect(Msg) {
  let rendered = list.map(paths, render.render_path(_, "#e8d8b0"))
  effect.from(fn(_) { render.set_drawing(rendered) })
}

// ── View ──────────────────────────────────────────────────────────────────
//
// Two side-by-side panes: the code editor on the left and its rendered output on
// the right. The code column can be hidden to expand the right pane.

pub fn view(model: Model) -> Element(Msg) {
  let app_class = case model.code_open {
    True -> "app"
    False -> "app code-hidden"
  }
  // The code column still exists even when hidden (CSS collapses it) so the
  // mounted CodeMirror editor keeps its state across show/hide.
  html.div([attr.class(app_class)], [
    html.div([attr.class("code-col")], [
      editor.view_panel(ToggleCode),
    ]),
    view_anim(model),
  ])
}

fn view_anim(model: Model) -> Element(Msg) {
  html.div([attr.class("canvas-area")], [
    view_reveal_code(model),
    html.div([attr.class("stage")], [
      view_controls(model),
      html.div([attr.class("canvas-frame")], [
        html.canvas([
          attr.id("animation-canvas"),
          attr.class("canvas"),
        ]),
      ]),
      view_error(model),
    ]),
  ])
}

fn view_controls(model: Model) -> Element(Msg) {
  html.div([attr.class("controls")], [
    html.label([attr.class("control")], [
      html.text("Drawing"),
      html.select(
        [
          attr.attribute("data-test-id", "drawing-select"),
          event.on_change(SelectDrawing),
        ],
        list.map(examples.all, fn(entry) {
          let #(name, _source) = entry
          html.option(
            [attr.value(name), attr.selected(name == model.drawing)],
            name,
          )
        }),
      ),
    ]),
    html.label([attr.class("control")], [
      html.text("Shape " <> int.to_string(model.shape_slider)),
      html.input([
        attr.type_("range"),
        attr.min("0"),
        attr.max("100"),
        attr.step("1"),
        attr.value(int.to_string(model.shape_slider)),
        attr.attribute("data-test-id", "shape-slider"),
        event.on_input(SetShapeSlider),
      ]),
    ]),
    html.label([attr.class("control")], [
      html.text("Speed " <> float.to_string(model.speed)),
      html.input([
        attr.type_("range"),
        attr.min("-2"),
        attr.max("3"),
        attr.step("0.1"),
        attr.value(float.to_string(model.speed)),
        attr.attribute("data-test-id", "speed-slider"),
        event.on_input(SetSpeed),
      ]),
    ]),
    html.button(
      [
        attr.class(case model.glow {
          True -> "icon-btn active"
          False -> "icon-btn"
        }),
        attr.attribute("title", "Toggle neon glow"),
        event.on_click(ToggleGlow),
      ],
      [html.text("Glow")],
    ),
    html.button(
      [
        attr.class("icon-btn"),
        attr.attribute("title", "Replay animation"),
        event.on_click(Replay),
      ],
      [html.text("Replay")],
    ),
  ])
}

fn view_error(model: Model) -> Element(Msg) {
  case model.output {
    "" -> element.none()
    message ->
      html.pre([attr.class("draw-error")], [html.text(message)])
  }
}

// The button that brings the code column back, overlaid on the top-left of the
// right pane. Nothing is rendered while the column is already showing (its own
// header holds the button that hides it).
fn view_reveal_code(model: Model) -> Element(Msg) {
  case model.code_open {
    True -> element.none()
    False ->
      html.button(
        [
          attr.class("icon-btn reveal-code"),
          attr.attribute("title", "Show code"),
          event.on_click(ToggleCode),
        ],
        [html.text("⟩")],
      )
  }
}

// ── Main ───────────────────────────────────────────────────────────────────────

pub fn main() -> Nil {
  let app = lustre.application(init, update, view)
  let assert Ok(_) = lustre.start(app, "#app", Nil)
  Nil
}
