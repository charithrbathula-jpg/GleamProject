//// Homework 1.

import gleam/int

/// `base` raised to the power `exp`, where `exp` is a nonnegative integer.
pub fn pow(base: Int, exp: Int) -> Int {
  case exp {
    0 -> 1
    _ ->
      case exp % 2 == 0 {
        True -> {
          let half = pow(base, exp / 2)
          half * half
        }
        False -> base * pow(base, exp - 1)
      }
  }
}

/// The smallest factor of `n` greater than 1, where `n` is greater than 1.
pub fn smallest_factor(n: Int) -> Int {
  factor_from(n, 2)
}

fn factor_from(n: Int, d: Int) -> Int {
  case d * d > n {
    True -> n
    False ->
      case n % d == 0 {
        True -> d
        False -> factor_from(n, d + 1)
      }
  }
}

/// The integer `k` from `start` up to (but not including) `end` for
/// which `key(k)` is smallest. If several integers tie for the smallest key
/// value, return the smallest of them. Assume `start` is less than `end`.
pub fn min(start: Int, end: Int, key: fn(Int) -> Int) -> Int {
  min_loop(start + 1, end, key, start, key(start))
}

fn min_loop(
  k: Int,
  end: Int,
  key: fn(Int) -> Int,
  best_k: Int,
  best_val: Int,
) -> Int {
  case k >= end {
    True -> best_k
    False -> {
      let val = key(k)
      case val < best_val {
        True -> min_loop(k + 1, end, key, k, val)
        False -> min_loop(k + 1, end, key, best_k, best_val)
      }
    }
  }
}

/// The positive integer whose square is closest to `n`, where `n` is positive.
pub fn sqrt(n: Int) -> Int {
  min(1, n + 1, fn(k) { int.absolute_value(k * k - n) })
}

pub fn main() {
  echo "Try calling your functions here, then run this code with gleam run"
}
