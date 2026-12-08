///|
fn iv_matvec(matrix : Array[Array[Float]], x : Array[Float]) -> Array[Float] {
  let n = matrix.length()
  let result : Array[Float] = Array::make(n, 0.0)
  for i = 0; i < n; i = i + 1 {
    let mut value : Float = 0.0
    for j = 0; j < n; j = j + 1 {
      value = value + matrix[i][j] * x[j]
    }
    result[i] = value
  }
  result
}

///|
fn iv_error_inf(left : Array[Float], right : Array[Float]) -> Float {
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
fn iv_shift(
  values : Array[Float],
  index : Int32,
  amount : Float,
) -> Array[Float] {
  let result : Array[Float] = Array::make(values.length(), 0.0)
  for i = 0; i < values.length(); i = i + 1 {
    result[i] = values[i]
  }
  result[index] = result[index] + amount
  result
}

///|
fn iv_verify_without_box(
  matrix : Array[Array[Float]],
  b : Array[Float],
  candidate : Array[Float],
  inverse : Array[Array[Float]],
  tolerance : Float,
) -> @verification.CredibilityReport {
  @verification.verify_solution_with_credibility(
    matrix,
    b,
    candidate,
    inverse_approx=inverse,
    tolerance~,
  )
}

///|
fn iv_certification_report(
  label : String,
  matrix : Array[Array[Float]],
  exact : Array[Float],
  candidate : Array[Float],
  inverse : Array[Array[Float]],
  tolerance : Float,
) -> (@verification.CredibilityReport, Float) {
  let b = iv_matvec(matrix, exact)
  let true_error = iv_error_inf(candidate, exact)
  let report = iv_verify_without_box(matrix, b, candidate, inverse, tolerance)
  println(
    "\{label}: verdict=\{report.verdict.label()} method=\{report.used_method.label()} reason=\{report.reason}",
  )
  (report, true_error)
}

///|
fn iv_hilbert3() -> Array[Array[Float]] {
  [
    [1.0, 1.0 / 2.0, 1.0 / 3.0],
    [1.0 / 2.0, 1.0 / 3.0, 1.0 / 4.0],
    [1.0 / 3.0, 1.0 / 4.0, 1.0 / 5.0],
  ]
}

///|
fn iv_hilbert3_inverse() -> Array[Array[Float]] {
  [[9.0, -36.0, 30.0], [-36.0, 192.0, -180.0], [30.0, -180.0, 180.0]]
}

///|
fn iv_hilbert4() -> Array[Array[Float]] {
  [
    [1.0, 1.0 / 2.0, 1.0 / 3.0, 1.0 / 4.0],
    [1.0 / 2.0, 1.0 / 3.0, 1.0 / 4.0, 1.0 / 5.0],
    [1.0 / 3.0, 1.0 / 4.0, 1.0 / 5.0, 1.0 / 6.0],
    [1.0 / 4.0, 1.0 / 5.0, 1.0 / 6.0, 1.0 / 7.0],
  ]
}

///|
fn iv_hilbert4_inverse() -> Array[Array[Float]] {
  [
    [16.0, -120.0, 240.0, -140.0],
    [-120.0, 1200.0, -2700.0, 1680.0],
    [240.0, -2700.0, 6480.0, -4200.0],
    [-140.0, 1680.0, -4200.0, 2800.0],
  ]
}

///|
fn iv_scaled_diagonal() -> Array[Array[Float]] {
  [[1.0e-4, 0.0], [0.0, 1.0]]
}

///|
fn iv_scaled_diagonal_inverse() -> Array[Array[Float]] {
  [[1.0e4, 0.0], [0.0, 1.0]]
}

///|
// Hilbert 3 is well posed but its inverse amplifies interval roundoff. The old
// no-box path cannot certify the candidate through the Neumann bound; the tiny
// box around the candidate can still be strictly certified by self-inflation.
test "self inflation certifies hilbert3 candidate without initial box" {
  let exact : Array[Float] = [1.0, 1.0, 1.0]
  let candidate = iv_shift(exact, 0, 5.0e-7)
  let (report, true_error) = iv_certification_report(
    "hilbert3",
    iv_hilbert3(),
    exact,
    candidate,
    iv_hilbert3_inverse(),
    2.5e-4,
  )
  assert_eq(report.verdict.label(), "NoContradictionFound")
  assert_eq(report.used_method.label(), "CandidateEnclosure")
  assert_true(report.reason.contains("distance_upper"))
  assert_true(report.reason.contains("radius"))
  assert_true(report.reason.contains("combined_error_upper"))
  assert_true(report.reason.contains("inflation_iterations"))
  match report.candidate_error_upper {
    Some(bound) => {
      assert_true(bound >= true_error)
      assert_true(bound <= 2.5e-4)
      println(
        "hilbert3: true_error=\{true_error.to_string()} certified_upper=\{bound.to_string()}",
      )
    }
    None =>
      abort("hilbert3: self-inflation acceptance must report an upper bound")
  }
}

///|
test "self inflation certifies hilbert4 candidate without initial box" {
  let exact : Array[Float] = [1.0, 1.0, 1.0, 1.0]
  let candidate = iv_shift(exact, 0, 5.0e-7)
  let (report, true_error) = iv_certification_report(
    "hilbert4",
    iv_hilbert4(),
    exact,
    candidate,
    iv_hilbert4_inverse(),
    1.0e-2,
  )
  assert_eq(report.verdict.label(), "NoContradictionFound")
  assert_eq(report.used_method.label(), "CandidateEnclosure")
  assert_true(report.reason.contains("distance_upper"))
  assert_true(report.reason.contains("radius"))
  assert_true(report.reason.contains("combined_error_upper"))
  assert_true(report.reason.contains("inflation_iterations"))
  match report.candidate_error_upper {
    Some(bound) => {
      assert_true(bound >= true_error)
      assert_true(bound <= 1.0e-2)
      println(
        "hilbert4: true_error=\{true_error.to_string()} certified_upper=\{bound.to_string()}",
      )
    }
    None =>
      abort("hilbert4: self-inflation acceptance must report an upper bound")
  }
}

///|
test "self inflation certifies badly scaled diagonal candidate" {
  let exact : Array[Float] = [2.0, 3.0]
  let candidate = iv_shift(exact, 0, 5.0e-7)
  let (report, true_error) = iv_certification_report(
    "scaled-diagonal",
    iv_scaled_diagonal(),
    exact,
    candidate,
    iv_scaled_diagonal_inverse(),
    1.0e-5,
  )
  assert_eq(report.verdict.label(), "NoContradictionFound")
  assert_eq(report.used_method.label(), "CandidateEnclosure")
  assert_true(report.reason.contains("distance_upper"))
  assert_true(report.reason.contains("radius"))
  assert_true(report.reason.contains("combined_error_upper"))
  assert_true(report.reason.contains("inflation_iterations"))
  match report.candidate_error_upper {
    Some(bound) => {
      assert_true(bound >= true_error)
      assert_true(bound <= 1.0e-5)
      println(
        "scaled-diagonal: true_error=\{true_error.to_string()} certified_upper=\{bound.to_string()}",
      )
    }
    None =>
      abort(
        "scaled-diagonal: self-inflation acceptance must report an upper bound",
      )
  }
}

///|
fn iv_corpus_value(seed : Int32, index : Int32, modulus : Int32) -> Int32 {
  let mixed = (seed * 41 + index * 73 + index * index * 11) % modulus
  if mixed < 0 {
    mixed + modulus
  } else {
    mixed
  }
}

///|
// A large-error candidate must be stopped by the interval-residual veto before
// inflation can run. This corpus includes badly scaled and non-diagonal cases.
test "self inflation never rescues large-error candidates" {
  let seed : Int32 = 20261208
  let corpus_size : Int32 = 240
  let tolerance : Float = 1.0e-5
  let diagonals : Array[Float] = [1.0e-4, 1.0e-3, 1.0, 3.0]
  let mut checked : Int32 = 0
  let mut rejected_count : Int32 = 0
  let mut inflation_accepts : Int32 = 0
  for case_index = 0; case_index < corpus_size; case_index = case_index + 1 {
    let first = diagonals[iv_corpus_value(seed, case_index, diagonals.length())]
    let second = diagonals[iv_corpus_value(
        seed,
        case_index * 17 + 5,
        diagonals.length(),
      )]
    let off_diagonal = if case_index % 3 == 0 {
      Float::from_int(iv_corpus_value(seed, case_index * 23 + 7, 3) - 1)
    } else {
      0.0
    }
    let matrix : Array[Array[Float]] = [[first, off_diagonal], [0.0, second]]
    let inverse : Array[Array[Float]] = [
      [1.0 / first, 0.0],
      [0.0, 1.0 / second],
    ]
    let exact : Array[Float] = [1.5, -2.0]
    let b = iv_matvec(matrix, exact)
    let candidate = iv_shift(exact, 0, 1000.0)
    let report = iv_verify_without_box(matrix, b, candidate, inverse, tolerance)
    if report.verdict.is_rejected() {
      rejected_count = rejected_count + 1
    }
    if report.verdict.is_no_contradiction_found() &&
      report.used_method.label() == "CandidateEnclosure" {
      inflation_accepts = inflation_accepts + 1
    }
    checked = checked + 1
  }
  println(
    "self-inflation large-error corpus: checked=\{checked.to_string()} rejected=\{rejected_count.to_string()} inflation_accepts=\{inflation_accepts.to_string()}",
  )
  assert_true(corpus_size >= 200)
  assert_eq(checked, corpus_size)
  assert_eq(rejected_count, corpus_size)
  assert_eq(inflation_accepts, 0)
}

///|
// A singular inconsistent system whose finite residual is below tolerance must
// not panic. A centered box cannot be strictly contracted, so the iteration has
// to stop at the configured radius limit with bounded work.
test "self inflation stops on singular inconsistent input without panic" {
  let matrix : Array[Array[Float]] = [[1.0, 0.0], [0.0, 0.0]]
  let b : Array[Float] = [1.0, 1.0e-7]
  let candidate : Array[Float] = [1.0, 0.0]
  let inverse : Array[Array[Float]] = [[1.0, 0.0], [0.0, 0.0]]
  let report = iv_verify_without_box(matrix, b, candidate, inverse, 1.0e-5)
  println(
    "self-inflation singular case: verdict=\{report.verdict.label()} method=\{report.used_method.label()} reason=\{report.reason}",
  )
  assert_eq(report.verdict.label(), "NotVerifiableFromResidual")
  assert_true(report.reason.contains("inflation_iterations"))
  assert_true(report.reason.contains("Rmax"))
}

///|
fn iv_float_option_equal(left : Float?, right : Float?) -> Bool {
  match (left, right) {
    (Some(a), Some(b)) => a == b
    (None, None) => true
    _ => false
  }
}

///|
fn iv_double_option_equal(left : Double?, right : Double?) -> Bool {
  match (left, right) {
    (Some(a), Some(b)) => a == b
    (None, None) => true
    _ => false
  }
}

///|
fn iv_reports_identical(
  left : @verification.CredibilityReport,
  right : @verification.CredibilityReport,
) -> Bool {
  left.verdict.label() == right.verdict.label() &&
  left.residual_norm == right.residual_norm &&
  left.relative_residual == right.relative_residual &&
  left.condition_estimate.kappa == right.condition_estimate.kappa &&
  left.condition_estimate.is_well_conditioned ==
  right.condition_estimate.is_well_conditioned &&
  left.condition_estimate.estimable == right.condition_estimate.estimable &&
  left.condition_estimate.lambda_max == right.condition_estimate.lambda_max &&
  left.condition_estimate.lambda_min == right.condition_estimate.lambda_min &&
  left.condition_estimate.iterations == right.condition_estimate.iterations &&
  left.condition_estimate.converged == right.condition_estimate.converged &&
  left.condition_estimate.sigma_used == right.condition_estimate.sigma_used &&
  left.condition_estimate.residual == right.condition_estimate.residual &&
  left.condition_estimate.spread == right.condition_estimate.spread &&
  iv_double_option_equal(left.error_upper_bound, right.error_upper_bound) &&
  left.reason == right.reason &&
  left.used_method.label() == right.used_method.label() &&
  iv_float_option_equal(left.kappa_upper, right.kappa_upper) &&
  iv_float_option_equal(left.interval_radius, right.interval_radius) &&
  iv_float_option_equal(
    left.candidate_distance_upper,
    right.candidate_distance_upper,
  ) &&
  iv_float_option_equal(left.candidate_error_upper, right.candidate_error_upper)
}

///|
test "self inflation is deterministic" {
  let exact : Array[Float] = [1.0, 1.0, 1.0]
  let candidate = iv_shift(exact, 0, 5.0e-7)
  let b = iv_matvec(iv_hilbert3(), exact)
  let first = iv_verify_without_box(
    iv_hilbert3(),
    b,
    candidate,
    iv_hilbert3_inverse(),
    2.5e-4,
  )
  let second = iv_verify_without_box(
    iv_hilbert3(),
    b,
    candidate,
    iv_hilbert3_inverse(),
    2.5e-4,
  )
  assert_true(first.verdict.is_no_contradiction_found())
  assert_true(second.verdict.is_no_contradiction_found())
  assert_true(iv_reports_identical(first, second))
}

///|
// Fixed corpus for the no-initial-box acceptance-rate audit. The old
// strict-only path returns NotVerifiable for every case because the residual
// bound is amplified by the scale disparity; self-inflation can certify the
// nearby candidate from its own tiny box.
test "self inflation no-box acceptance corpus" {
  let seed : Int32 = 20261208
  let corpus_size : Int32 = 240
  let tolerance : Float = 1.0e-5
  let scales : Array[Float] = [
    1.0 / 8192.0,
    1.0 / 4096.0,
    1.0 / 1024.0,
    1.0 / 256.0,
  ]
  let solutions : Array[Float] = [1.0, 2.0, 3.0]
  let offsets : Array[Float] = [2.5e-7, 5.0e-7, 7.5e-7]
  let mut checked : Int32 = 0
  let mut accepted : Int32 = 0
  let mut not_verifiable : Int32 = 0
  let mut rejected : Int32 = 0
  let mut bound_violations : Int32 = 0
  for case_index = 0; case_index < corpus_size; case_index = case_index + 1 {
    let scale = scales[iv_corpus_value(seed, case_index, scales.length())]
    let first = solutions[iv_corpus_value(
        seed,
        case_index * 13 + 1,
        solutions.length(),
      )]
    let second = solutions[iv_corpus_value(
        seed,
        case_index * 29 + 3,
        solutions.length(),
      )]
    let matrix : Array[Array[Float]] = [[scale, 0.0], [0.0, 1.0]]
    let inverse : Array[Array[Float]] = [[1.0 / scale, 0.0], [0.0, 1.0]]
    let exact : Array[Float] = [first, second]
    let b = iv_matvec(matrix, exact)
    let offset = offsets[iv_corpus_value(
        seed,
        case_index * 37 + 7,
        offsets.length(),
      )]
    let candidate = iv_shift(exact, 1, offset)
    let true_error = iv_error_inf(candidate, exact)
    let report = iv_verify_without_box(matrix, b, candidate, inverse, tolerance)
    if report.verdict.is_no_contradiction_found() {
      accepted = accepted + 1
      match report.candidate_error_upper {
        Some(bound) =>
          if bound < true_error {
            bound_violations = bound_violations + 1
          }
        None => bound_violations = bound_violations + 1
      }
      if report.used_method.label() != "CandidateEnclosure" {
        bound_violations = bound_violations + 1
      }
    } else if report.verdict.is_not_verifiable() {
      not_verifiable = not_verifiable + 1
    } else if report.verdict.is_rejected() {
      rejected = rejected + 1
    }
    checked = checked + 1
  }
  println(
    "self-inflation acceptance corpus: checked=\{checked.to_string()} accepted=\{accepted.to_string()} not_verifiable=\{not_verifiable.to_string()} rejected=\{rejected.to_string()} bound_violations=\{bound_violations.to_string()}",
  )
  assert_true(corpus_size >= 200)
  assert_eq(checked, corpus_size)
  assert_eq(accepted, corpus_size)
  assert_eq(not_verifiable, 0)
  assert_eq(rejected, 0)
  assert_eq(bound_violations, 0)
}
