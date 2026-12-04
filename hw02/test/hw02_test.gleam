import calculator_test
import grader.{check, question}

pub fn main() -> Nil {
  grader.main([
    question("to_string", 0, [
      check("to_string_atoms_test", calculator_test.to_string_atoms_test),
      check("to_string_binary_test", calculator_test.to_string_binary_test),
    ]),
    question("eval", 0, [
      check("eval_integers_test", calculator_test.eval_integers_test),
      check("eval_variables_test", calculator_test.eval_variables_test),
      check(
        "eval_name_not_found_test",
        calculator_test.eval_name_not_found_test,
      ),
    ]),
    question("make_fn", 0, [
      check("find_duplicates_test", calculator_test.find_duplicates_test),
      check("find_unbound_test", calculator_test.find_unbound_test),
      check("make_fn_valid_test", calculator_test.make_fn_valid_test),
      check("make_fn_duplicates_test", calculator_test.make_fn_duplicates_test),
      check("make_fn_unbound_test", calculator_test.make_fn_unbound_test),
    ]),
    question("apply", 0, [
      check("apply_test", calculator_test.apply_test),
      check("apply_errors_test", calculator_test.apply_errors_test),
    ]),
  ])
}
