//// A command-line calculator built from the functions you implement in this
//// assignment.
////
//// Run it with `gleam run -m repl`, then type an arithmetic expression, such as
//// `1 + 2 * 3`. An expression can call a function written in Gleam's syntax,
//// such as `fn(x, y) { 2 * y - x }(1, 5)`, and a call's result can be an
//// operand or an argument of another call:
////
////   > fn(x) { x * x }(fn(x, y) { y - x }(1, 4)) + 1
////   10
////
//// A function's body is an arithmetic expression: it can't contain a call.
//// Variables can only appear in a function's body, where each must be one of
//// its parameters (anywhere else, `eval` reports NameNotFound), so a line that
//// is an expression computes a number with `eval`. A line that is just a
//// function, such as `fn(x) { x * (2 + 3) }`, prints that function using
//// `to_string` on its body. Numbers are non-negative; write `0 - 4` for -4.
//// When `eval`, `make_fn`, or `apply` returns an error, the calculator prints
//// it.
//// Press Ctrl-D (or type `exit`) to quit.
////
//// Run it with `gleam run -m repl -- --ast` to also print the AST of each line
//// that parses, above its value:
////
////   > 1 + 2 * 3
////   Binary(Add, N(1), Binary(Mul, N(2), N(3)))
////   7
////
//// A call is computed as soon as it is parsed, so in the AST it is just the
//// number it returned.

import gleam/dict
import gleam/int
import gleam/io
import gleam/list
import gleam/result
import gleam/string
import hw02.{
  type Expr, type Operator, type UserFn, Add, Binary, Div, Mul, N, Sub, Var,
  apply, eval, is_variable, make_fn, symbol, to_string,
}

pub fn main() -> Nil {
  io.println(
    "Type an expression such as 1 + 2 * 3 or fn(x, y) { 2 * y - x }(1, 5). "
    <> "Press Ctrl-D to quit.",
  )
  start("> ", case has_flag("--ast") {
    True -> run_with_ast
    False -> run
  })
}

/// Read lines from the terminal, printing `respond(line)` for each nonblank
/// one, until Ctrl-D or `exit`. Up and down arrows recall earlier lines.
@external(javascript, "./repl_ffi.mjs", "start")
fn start(prompt: String, respond: fn(String) -> String) -> Nil

/// Whether `flag` is on the command line.
@external(javascript, "./repl_ffi.mjs", "hasFlag")
fn has_flag(flag: String) -> Bool

/// What the calculator prints for one line of input with `--ast`: the line's
/// AST if it parses, above what `run` prints.
pub fn run_with_ast(line: String) -> String {
  case parse(line) {
    Ok(ParsedExpr(expr)) -> expr_ast(expr) <> "\n" <> run(line)
    Ok(ParsedFunction(params, body)) ->
      "UserFn("
      <> string.inspect(params)
      <> ", "
      <> expr_ast(body)
      <> ")\n"
      <> run(line)
    Error(_) -> run(line)
  }
}

/// An expression as the Gleam code that constructs it.
fn expr_ast(expr: Expr) -> String {
  case expr {
    Var(name) -> "Var(" <> string.inspect(name) <> ")"
    N(n) -> "N(" <> int.to_string(n) <> ")"
    Binary(operator, left, right) ->
      "Binary("
      <> string.inspect(operator)
      <> ", "
      <> expr_ast(left)
      <> ", "
      <> expr_ast(right)
      <> ")"
  }
}

/// What the calculator prints for one line of input.
pub fn run(line: String) -> String {
  case evaluate(line) {
    Ok(Number(n)) -> int.to_string(n)
    Ok(Function(f)) ->
      "fn("
      <> string.join(f.params, ", ")
      <> ") { "
      <> to_string(f.body)
      <> " }"
    Error(message) -> "error: " <> message
  }
}

/// What a line of input computes: a number, or a function that isn't called.
pub type Value {
  Number(Int)
  Function(UserFn)
}

/// The value of a line of input, or a message describing why it has none.
///
///   line     := function | expr
///   function := "fn" "(" names ")" "{" body "}"
///   expr     := term (("+" | "-") term)*
///   term     := factor (("*" | "/") factor)*
///   factor   := number | name | "(" expr ")" | call
///   call     := function "(" exprs ")"
///
/// A function's body is an expr that contains no calls (like an `Expr`, which
/// has no variant for one), so it has no "fn" and ends at the first "}".
/// A call is computed as soon as it is parsed, so the call's result is just a
/// number to the expression around it. Variables are parsed anywhere, but the
/// calculator's functions reject them outside a function's body: `make_fn`
/// requires a body's variables to be parameters, and `eval` (with no
/// bindings) finds no value for a variable in a call's argument or at the top
/// of a line.
pub fn evaluate(line: String) -> Result(Value, String) {
  use parsed <- result.try(parse(line))
  case parsed {
    ParsedFunction(params, body) ->
      make_fn(params, body)
      |> result.map(Function)
      |> result.map_error(string.inspect)
    ParsedExpr(expr) -> result.map(to_int(expr), Number)
  }
}

/// A line of input once it is parsed, before `make_fn` or `eval` has checked it.
type Parsed {
  ParsedFunction(params: List(String), body: Expr)
  ParsedExpr(Expr)
}

fn parse(line: String) -> Result(Parsed, String) {
  let words = split(line)
  case words {
    ["fn", ..rest] ->
      case parse_function(rest) {
        // A function alone on the line, not called.
        Ok(#(params, body, [])) -> Ok(ParsedFunction(params, body))
        _ -> parse_whole_expr(words)
      }
    _ -> parse_whole_expr(words)
  }
}

fn parse_whole_expr(words: List(String)) -> Result(Parsed, String) {
  use #(expr, rest) <- result.try(parse_expr(words))
  use Nil <- result.try(expect_end(rest))
  Ok(ParsedExpr(expr))
}

/// The words of `line`: each bracket, comma, and operator is a word of its
/// own, and spaces separate the rest.
fn split(line: String) -> List(String) {
  ["(", ")", "{", "}", ",", "+", "-", "*", "/"]
  |> list.fold(line, fn(text, c) { string.replace(text, c, " " <> c <> " ") })
  |> string.replace("\t", " ")
  |> string.split(" ")
  |> list.filter(fn(word) { word != "" })
}

// ── Parsing ───────────────────────────────────────────────────────────────────
//
// Each parse function takes the words that remain and returns what it parsed
// along with the words after it.

fn parse_expr(words: List(String)) -> Result(#(Expr, List(String)), String) {
  use #(left, rest) <- result.try(parse_term(words))
  parse_more(left, rest, [Add, Sub], parse_term)
}

fn parse_term(words: List(String)) -> Result(#(Expr, List(String)), String) {
  use #(left, rest) <- result.try(parse_factor(words))
  parse_more(left, rest, [Mul, Div], parse_factor)
}

/// `left` followed by any number of `operators`, each applied to the result
/// so far and an operand parsed by `parse_operand`.
fn parse_more(
  left: Expr,
  words: List(String),
  operators: List(Operator),
  parse_operand: fn(List(String)) -> Result(#(Expr, List(String)), String),
) -> Result(#(Expr, List(String)), String) {
  let operator = case words {
    [word, ..] -> list.find(operators, fn(op) { symbol(op) == word })
    [] -> Error(Nil)
  }
  case operator, words {
    Ok(op), [_, ..rest] -> {
      use #(right, rest) <- result.try(parse_operand(rest))
      parse_more(Binary(op, left, right), rest, operators, parse_operand)
    }
    _, _ -> Ok(#(left, words))
  }
}

fn parse_factor(words: List(String)) -> Result(#(Expr, List(String)), String) {
  case words {
    ["(", ..rest] -> {
      use #(expr, rest) <- result.try(parse_expr(rest))
      use rest <- result.try(expect(rest, ")"))
      Ok(#(expr, rest))
    }
    ["fn", ..rest] -> parse_call(rest)
    [word, ..rest] ->
      case int.parse(word), is_variable(word) {
        Ok(n), _ -> Ok(#(N(n), rest))
        _, True -> Ok(#(Var(word), rest))
        _, False ->
          Error(
            word <> " is not a number or a variable (one letter from a to z)",
          )
      }
    [] -> Error("unexpected end of input")
  }
}

/// A function, after its "fn": its parameters, its body, and the words after
/// its closing "}".
fn parse_function(
  words: List(String),
) -> Result(#(List(String), Expr, List(String)), String) {
  use rest <- result.try(expect(words, "("))
  use #(params, rest) <- result.try(parse_params(rest, []))
  use rest <- result.try(expect(rest, "{"))
  let #(body_words, rest) = list.split_while(rest, fn(word) { word != "}" })
  use Nil <- result.try(case list.contains(body_words, "fn") {
    True -> Error("a function's body can't contain a function")
    False -> Ok(Nil)
  })
  use #(body, extra) <- result.try(parse_expr(body_words))
  use Nil <- result.try(expect_end(extra))
  use rest <- result.try(expect(rest, "}"))
  Ok(#(params, body, rest))
}

/// A call, after its "fn", computed to the number it returns.
fn parse_call(words: List(String)) -> Result(#(Expr, List(String)), String) {
  use #(params, body, rest) <- result.try(parse_function(words))
  case rest {
    ["(", ..rest] -> {
      use #(args, rest) <- result.try(parse_args(rest, []))
      use args <- result.try(list.try_map(args, to_int))
      use f <- result.try(
        make_fn(params, body) |> result.map_error(string.inspect),
      )
      use n <- result.try(apply(f, args) |> result.map_error(string.inspect))
      Ok(#(N(n), rest))
    }
    _ -> Error("a function in an expression must be called with arguments")
  }
}

/// The parameter names of a function, after its "(": names ")".
fn parse_params(
  words: List(String),
  names: List(String),
) -> Result(#(List(String), List(String)), String) {
  case words, names {
    [")", ..rest], [] -> Ok(#([], rest))
    [name, ..rest], _ ->
      case is_variable(name), rest {
        True, [",", ..rest] -> parse_params(rest, [name, ..names])
        True, [")", ..rest] -> Ok(#(list.reverse([name, ..names]), rest))
        True, _ -> Error("expected , or ) after " <> name)
        False, _ -> Error("expected a parameter name, not " <> name)
      }
    [], _ -> Error("unexpected end of input")
  }
}

/// The arguments of a call, after its "(": exprs ")".
fn parse_args(
  words: List(String),
  args: List(Expr),
) -> Result(#(List(Expr), List(String)), String) {
  case words, args {
    [")", ..rest], [] -> Ok(#([], rest))
    _, _ -> {
      use #(arg, rest) <- result.try(parse_expr(words))
      case rest {
        [",", ..rest] -> parse_args(rest, [arg, ..args])
        [")", ..rest] -> Ok(#(list.reverse([arg, ..args]), rest))
        [word, ..] -> Error("expected , or ) but found " <> word)
        [] -> Error("unexpected end of input")
      }
    }
  }
}

/// The number that `expr` evaluates to with no variables bound, so a variable
/// outside a function body is a NameNotFound error.
fn to_int(expr: Expr) -> Result(Int, String) {
  eval(expr, dict.new()) |> result.map_error(string.inspect)
}

fn expect(words: List(String), word: String) -> Result(List(String), String) {
  case words {
    [first, ..rest] if first == word -> Ok(rest)
    [first, ..] -> Error("expected " <> word <> " but found " <> first)
    [] -> Error("expected " <> word <> " at the end")
  }
}

fn expect_end(words: List(String)) -> Result(Nil, String) {
  case words {
    [] -> Ok(Nil)
    [word, ..] -> Error("unexpected " <> word)
  }
}
