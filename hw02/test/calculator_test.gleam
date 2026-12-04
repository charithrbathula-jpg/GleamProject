//// Tests for `to_string`, `eval`, `make_fn`, and `apply`.

import gleam/dict
import gleam/list
import gleam/string
import hw02.{
  Add, Binary, Div, DuplicateParameterNames, Mul, N, NameNotFound, Sub, UserFn,
  Var, VariablesNotBound, WrongArgumentCount, apply, eval, find_duplicates,
  find_unbound, make_fn, to_string,
}

pub fn to_string_atoms_test() {
  assert to_string(N(3)) == "3"
  assert to_string(N(-4)) == "-4"
  assert to_string(Var("x")) == "x"
}

pub fn to_string_binary_test() {
  assert to_string(Binary(Add, N(1), Var("x"))) == "(1 + x)"
  assert to_string(Binary(Div, Var("y"), N(2))) == "(y / 2)"
  assert to_string(Binary(Mul, Binary(Sub, Var("x"), N(1)), Var("x")))
    == "((x - 1) * x)"
    as "Every Binary expression is written in parentheses, including nested ones"
  assert to_string(Binary(Add, Binary(Add, N(1), N(2)), Binary(Add, N(3), N(4))))
    == "((1 + 2) + (3 + 4))"
    as "Both operands can be Binary expressions, each in its own parentheses"
}

pub fn eval_integers_test() {
  let none = dict.new()
  assert eval(N(5), none) == Ok(5)
  assert eval(Binary(Add, N(2), N(3)), none) == Ok(5)
  assert eval(
      Binary(Mul, Binary(Sub, N(7), N(2)), Binary(Div, N(9), N(2))),
      none,
    )
    == Ok(20)
    as "(7 - 2) * (9 / 2) is 5 * 4 = 20, since / divides integers"
}

pub fn eval_variables_test() {
  let bindings = dict.from_list([#("x", 3), #("y", 10)])
  assert eval(Var("x"), bindings) == Ok(3)
  assert eval(Binary(Mul, Var("x"), Binary(Add, N(2), N(3))), bindings)
    == Ok(15)
  assert eval(Binary(Sub, Var("y"), Var("x")), bindings) == Ok(7)
  assert eval(Binary(Add, N(1), Binary(Mul, Var("x"), N(2))), bindings) == Ok(7)
    as "A variable nested in the right operand is looked up too: 1 + 3 * 2 = 7"
}

pub fn eval_name_not_found_test() {
  assert eval(Var("z"), dict.new()) == Error(NameNotFound("z"))
  assert eval(Binary(Add, N(1), Var("z")), dict.from_list([#("x", 3)]))
    == Error(NameNotFound("z"))
    as "z is not bound, even though x is"
  assert eval(Binary(Add, Var("a"), Var("b")), dict.new())
    == Error(NameNotFound("a"))
    as "The left operand is evaluated first, so its error is the result"
}

/// The distinct names in a list, sorted: find_duplicates and find_unbound may
/// list a name more than once, in any order.
fn distinct(names: List(String)) -> List(String) {
  names |> list.unique |> list.sort(string.compare)
}

pub fn find_duplicates_test() {
  assert find_duplicates([]) == []
  assert find_duplicates(["x", "y", "z"]) == []
    as "No name appears more than once"
  assert distinct(find_duplicates(["x", "y", "x"])) == ["x"]
  assert distinct(find_duplicates(["x", "x", "x"])) == ["x"]
    as "A name that appears three times is a duplicate"
  assert distinct(find_duplicates(["y", "x", "z", "x", "y"])) == ["x", "y"]
    as "Every repeated name is found (in any order)"
}

pub fn find_unbound_test() {
  assert find_unbound(N(1), []) == []
  assert find_unbound(Var("x"), ["x"]) == []
  assert find_unbound(Var("y"), ["x"]) == ["y"]
  assert find_unbound(Binary(Sub, Var("y"), Var("x")), ["x", "y"]) == []
    as "Every variable in the body is a parameter"
  assert find_unbound(Binary(Add, Var("x"), Var("y")), ["x"]) == ["y"]
    as "The variables in both operands are checked"
  assert distinct(
      find_unbound(Binary(Add, Var("a"), Binary(Mul, Var("b"), Var("x"))), ["x"]),
    )
    == ["a", "b"]
    as "Variables nested inside a Binary operand are found too (in any order)"
}

pub fn make_fn_valid_test() {
  let body = Binary(Mul, Var("x"), Var("x"))
  assert make_fn(["x"], body) == Ok(UserFn(["x"], body))
  let body = Binary(Sub, Var("y"), Var("x"))
  assert make_fn(["x", "y"], body) == Ok(UserFn(["x", "y"], body))
    as "Parameters can appear in any order in the body"
  let body = Binary(Add, Var("x"), N(1))
  assert make_fn(["x", "y"], body) == Ok(UserFn(["x", "y"], body))
    as "A parameter does not have to appear in the body"
  let body = Binary(Add, N(1), N(2))
  assert make_fn([], body) == Ok(UserFn([], body))
    as "A function with no parameters can have a body with no variables"
}

pub fn make_fn_duplicates_test() {
  assert make_fn(["x", "x"], Binary(Add, Var("x"), Var("x")))
    == Error(DuplicateParameterNames(["x"]))
  assert make_fn(["x", "y", "x", "x"], Var("y"))
    == Error(DuplicateParameterNames(["x"]))
    as "Each repeated parameter is listed once"
  assert make_fn(["x", "x"], Var("z")) == Error(DuplicateParameterNames(["x"]))
    as "Repeated parameters are reported before unbound variables"
}

pub fn make_fn_unbound_test() {
  assert make_fn(["x"], Binary(Add, Var("x"), Var("y")))
    == Error(VariablesNotBound(["y"]))
    as "y appears in the body but is not a parameter"
  assert make_fn([], Binary(Mul, Var("z"), Var("z")))
    == Error(VariablesNotBound(["z"]))
    as "Each unbound variable is listed once"
  let assert Error(VariablesNotBound(names)) =
    make_fn([], Binary(Add, Var("a"), Binary(Mul, Var("b"), Var("a"))))
    as "a and b appear in the body but are not parameters"
  assert list.sort(names, string.compare) == ["a", "b"]
    as "Every unbound variable is listed (in any order), each once"
}

pub fn apply_test() {
  let square = UserFn(["x"], Binary(Mul, Var("x"), Var("x")))
  assert apply(square, [3]) == Ok(9)
  assert apply(square, [-4]) == Ok(16)
  let f = UserFn(["x", "y"], Binary(Sub, Binary(Mul, N(2), Var("y")), Var("x")))
  assert apply(f, [1, 5]) == Ok(9)
    as "Arguments are matched to parameters in order: 2 * 5 - 1 = 9"
  assert apply(UserFn([], Binary(Add, N(1), N(2))), []) == Ok(3)
}

pub fn apply_errors_test() {
  let f = UserFn(["x", "y"], Binary(Add, Var("x"), Var("y")))
  assert apply(f, [3]) == Error(WrongArgumentCount(want: 2, got: 1))
  assert apply(f, [3, 4, 5]) == Error(WrongArgumentCount(want: 2, got: 3))
  assert apply(UserFn(["x"], Binary(Add, Var("x"), Var("y"))), [1])
    == Error(NameNotFound("y"))
    as "y is not a parameter, so it is not bound when the body is evaluated"
}
