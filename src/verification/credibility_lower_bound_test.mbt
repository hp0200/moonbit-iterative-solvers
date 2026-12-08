///|
fn lb_corpus_value(seed : Int32, index : Int32, modulus : Int32) -> Int32 {
  let mixed = (seed * 37 + index * 101 + index * index * 13) % modulus
  if mixed < 0 {
    mixed + modulus
  } else {
    mixed
  }
}

///|
fn lb_corpus_float(seed : Int32, index : Int32) -> Float {
  let values : Array[Float] = [-2.0, -1.5, -1.0, -0.5, 0.0, 0.5, 1.0, 1.5, 2.0]
  values[lb_corpus_value(seed, index, values.length())]
}

///|
fn lb_corpus_matrix(
  seed : Int32,
  case_index : Int32,
  n : Int32,
) -> Array[Array[Float]] {
  let matrix : Array[Array[Float]] = Array::make(n, [])
  for i = 0; i < n; i = i + 1 {
    let row : Array[Float] = Array::make(n, 0.0)
    for j = 0; j < n; j = j + 1 {
      let index = case_index * 97 + i * 13 + j * 7
      if i == j {
        row[j] = 6.0 + Float::abs(lb_corpus_float(seed, index)) * 0.25
      } else {
        row[j] = lb_corpus_float(seed, index) * 0.25
      }
    }
    matrix[i] = row
  }
  matrix
}

///|
fn lb_corpus_solution(
  seed : Int32,
  case_index : Int32,
  n : Int32,
) -> Array[Float] {
  let values : Array[Float] = [-1.5, -1.0, -0.5, 0.5, 1.0, 1.5]
  let first_values : Array[Float] = [1.0, 1.25, 1.5, 2.0]
  let solution : Array[Float] = Array::make(n, 0.0)
  for i = 0; i < n; i = i + 1 {
    solution[i] = values[lb_corpus_value(
        seed,
        case_index * 31 + i,
        values.length(),
      )]
  }
  solution[0] = first_values[lb_corpus_value(
      seed,
      case_index * 43,
      first_values.length(),
    )]
  solution
}

///|
fn lb_matvec(matrix : Array[Array[Float]], x : Array[Float]) -> Array[Float] {
  let n = matrix.length()
  let result : Array[Float] = Array::make(n, 0.0)
  for i = 0; i < n; i = i + 1 {
    let row = matrix[i]
    let mut value : Float = 0.0
    for j = 0; j < n; j = j + 1 {
      value = value + row[j] * x[j]
    }
    result[i] = value
  }
  result
}

///|
fn lb_norm_inf(values : Array[Float]) -> Float {
  let mut norm : Float = 0.0
  for value in values {
    let magnitude = Float::abs(value)
    if magnitude > norm {
      norm = magnitude
    }
  }
  norm
}

///|
fn lb_error_inf(left : Array[Float], right : Array[Float]) -> Float {
  let mut error : Float = 0.0
  for i = 0; i < left.length(); i = i + 1 {
    let magnitude = Float::abs(left[i] - right[i])
    if magnitude > error {
      error = magnitude
    }
  }
  error
}

///|
fn lb_shift_first(values : Array[Float], amount : Float) -> Array[Float] {
  let result : Array[Float] = Array::make(values.length(), 0.0)
  for i = 0; i < values.length(); i = i + 1 {
    result[i] = values[i]
  }
  result[0] = result[0] + amount
  result
}

///|
fn lb_zero_inverse(n : Int32) -> Array[Array[Float]] {
  let result : Array[Array[Float]] = Array::make(n, [])
  for i = 0; i < n; i = i + 1 {
    result[i] = Array::make(n, 0.0)
  }
  result
}

///|
// 固定种子语料：对角占优矩阵保证可逆，候选扰动不超过 1e-9 * ||x*||_inf。
// 前置误差下界门不得把这些近真解误杀。
test "candidate lower bound does not reject near-solution corpus" {
  let seed : Int32 = 20261207
  let corpus_size : Int32 = 240
  let mut checked : Int32 = 0
  let mut rejected_count : Int32 = 0
  let mut bound_violations : Int32 = 0
  for case_index = 0; case_index < corpus_size; case_index = case_index + 1 {
    let n = 2 + lb_corpus_value(seed, case_index * 5 + 1, 3)
    let matrix = lb_corpus_matrix(seed, case_index, n)
    let exact = lb_corpus_solution(seed, case_index, n)
    let b = lb_matvec(matrix, exact)
    let norm_x = lb_norm_inf(exact)
    let delta = norm_x * 1.0e-9
    let candidate = lb_shift_first(exact, delta)
    if lb_error_inf(candidate, exact) > norm_x * 1.0e-8 {
      bound_violations = bound_violations + 1
    }
    let report = @verification.verify_solution_with_credibility(
      matrix,
      b,
      candidate,
      tolerance=1.0e-5,
    )
    if report.verdict.is_rejected() {
      rejected_count = rejected_count + 1
    }
    checked = checked + 1
  }
  println(
    "near-solution corpus: checked=\{checked.to_string()} rejected=\{rejected_count.to_string()} bound_violations=\{bound_violations.to_string()}",
  )
  assert_true(corpus_size >= 200)
  assert_eq(checked, corpus_size)
  assert_eq(bound_violations, 0)
  assert_eq(rejected_count, 0)
}

///|
// With a zero inverse, the Neumann path is unavailable. Setting tolerance to
// the true candidate error isolates the interval residual veto: any rejection
// proves d_lower > ||x_hat - x*||_inf.
test "interval lower bound never exceeds true near-solution error" {
  let seed : Int32 = 20261207
  let corpus_size : Int32 = 240
  let mut checked : Int32 = 0
  let mut rejected_count : Int32 = 0
  let mut zero_error_count : Int32 = 0
  for case_index = 0; case_index < corpus_size; case_index = case_index + 1 {
    let n = 2 + lb_corpus_value(seed, case_index * 5 + 1, 3)
    let matrix = lb_corpus_matrix(seed, case_index, n)
    let exact = lb_corpus_solution(seed, case_index, n)
    let b = lb_matvec(matrix, exact)
    let candidate = lb_shift_first(exact, lb_norm_inf(exact) * 1.0e-6)
    let true_error = lb_error_inf(candidate, exact)
    if true_error == 0.0 {
      zero_error_count = zero_error_count + 1
    }
    let report = @verification.verify_solution_with_credibility(
      matrix,
      b,
      candidate,
      inverse_approx=lb_zero_inverse(n),
      tolerance=true_error,
    )
    if report.verdict.is_rejected() {
      rejected_count = rejected_count + 1
    }
    checked = checked + 1
  }
  println(
    "interval-lower-bound corpus: checked=\{checked.to_string()} rejected=\{rejected_count.to_string()} zero_error=\{zero_error_count.to_string()}",
  )
  assert_true(corpus_size >= 200)
  assert_eq(checked, corpus_size)
  assert_eq(zero_error_count, 0)
  assert_eq(rejected_count, 0)
}

///|
// 同一固定种子语料的大误差候选必须全部由前置下界门拒绝。
test "candidate lower bound rejects large-error corpus" {
  let seed : Int32 = 20261207
  let corpus_size : Int32 = 240
  let mut checked : Int32 = 0
  let mut rejected_count : Int32 = 0
  let mut bound_violations : Int32 = 0
  for case_index = 0; case_index < corpus_size; case_index = case_index + 1 {
    let n = 2 + lb_corpus_value(seed, case_index * 5 + 1, 3)
    let matrix = lb_corpus_matrix(seed, case_index, n)
    let exact = lb_corpus_solution(seed, case_index, n)
    let b = lb_matvec(matrix, exact)
    let candidate = lb_shift_first(exact, 1000.0)
    if lb_error_inf(candidate, exact) < 100.0 {
      bound_violations = bound_violations + 1
    }
    let report = @verification.verify_solution_with_credibility(
      matrix,
      b,
      candidate,
      tolerance=1.0e-5,
    )
    if report.verdict.is_rejected() {
      rejected_count = rejected_count + 1
    }
    checked = checked + 1
  }
  println(
    "large-error corpus: checked=\{checked.to_string()} rejected=\{rejected_count.to_string()} bound_violations=\{bound_violations.to_string()}",
  )
  assert_true(corpus_size >= 200)
  assert_eq(checked, corpus_size)
  assert_eq(bound_violations, 0)
  assert_eq(rejected_count, corpus_size)
}

///|
// 非对角占优矩阵加零逆近似，使 Neumann 严格路径不可用。大误差候选仍必须
// 被免 kappa 下界门拒绝，不能落 NotVerifiableFromResidual。
test "candidate lower bound rejects with Neumann unavailable" {
  let matrix : Array[Array[Float]] = [[1.0, 2.0], [3.0, 1.0]]
  let exact : Array[Float] = [1.0, -1.0]
  let b = lb_matvec(matrix, exact)
  let candidate = lb_shift_first(exact, 1000.0)
  let zero_inverse : Array[Array[Float]] = [[0.0, 0.0], [0.0, 0.0]]
  match @verification.compute_kappa_upper(matrix, zero_inverse) {
    Some(_) => abort("zero inverse must make the Neumann bound unavailable")
    None => ()
  }
  assert_true(lb_error_inf(candidate, exact) >= 100.0)
  let report = @verification.verify_solution_with_credibility(
    matrix,
    b,
    candidate,
    inverse_approx=zero_inverse,
    tolerance=1.0e-5,
  )
  println(
    "neumann-unavailable case: rejected=\{report.verdict.is_rejected().to_string()}",
  )
  assert_true(report.verdict.is_rejected())
  assert_eq(report.used_method.label(), "None")
  assert_true(report.reason.contains("d_lower"))
  assert_true(report.reason.contains("r_lower"))
  assert_true(report.reason.contains("||A||∞ upper"))
}

///|
// Floating-point residual evaluation loses the cancellation in row 0:
// 1e8 * 1 + 1 * 1 + (-1e8) * 1 is exactly 1, but the sequential Float sum
// rounds the middle term away before subtracting the last term. The candidate
// differs from the true solution only by a representable perturbation near
// 1e-8, so the interval residual must enclose zero and skip the veto gate.
test "interval residual avoids catastrophic cancellation rejection" {
  let matrix : Array[Array[Float]] = [
    [1.0e8, 1.0, -1.0e8, 0.0],
    [0.0, 1.0, 0.0, 0.0],
    [0.0, 0.0, 1.0, 0.0],
    [0.0, 0.0, 0.0, 1.0],
  ]
  let exact : Array[Float] = [1.0, 1.0, 1.0, 1.0e-8]
  let b : Array[Float] = [1.0, 1.0, 1.0, 1.0e-8]
  let candidate : Array[Float] = [1.0, 1.0, 1.0, 1.0e-8 + 1.0e-13]
  let report = @verification.verify_solution_with_credibility(
    matrix,
    b,
    candidate,
    tolerance=1.0e-9,
  )
  println(
    "cancellation case: verdict=\{report.verdict.label()} method=\{report.used_method.label()} reason=\{report.reason}",
  )
  assert_true(lb_error_inf(candidate, exact) <= 1.0e-9)
  assert_eq(report.verdict.label(), "NotVerifiableFromResidual")
  assert_false(report.verdict.is_rejected())
}

///|
// Huge point intervals overflow during multiplication. The residual interval
// certificate becomes unavailable instead of panicking or fabricating a veto.
test "interval residual overflow falls back without panic" {
  let matrix : Array[Array[Float]] = [[3.4028235e38]]
  let b : Array[Float] = [3.4028235e38]
  let x : Array[Float] = [1.0]
  let report = @verification.verify_solution_with_credibility(
    matrix,
    b,
    x,
    tolerance=1.0e-5,
  )
  println(
    "interval overflow case: verdict=\{report.verdict.label()} method=\{report.used_method.label()}",
  )
  assert_eq(report.verdict.label(), "NotVerifiableFromResidual")
  assert_eq(report.used_method.label(), "None")
  assert_true(report.reason.contains("Neumann"))
}
