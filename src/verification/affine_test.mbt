///|
fn af_test_value(seed : Int32, index : Int32, modulus : Int32) -> Int32 {
  let mixed = (seed * 29 + index * 73 + index * index * 11) % modulus
  if mixed < 0 {
    mixed + modulus
  } else {
    mixed
  }
}

///|
fn af_test_center(seed : Int32, index : Int32) -> Float {
  let values : Array[Float] = [
    -2.0, -1.25, -0.5, 0.0, 0.25, 0.75, 1.0, 1.75, 2.0,
  ]
  values[af_test_value(seed, index, values.length())]
}

///|
fn af_test_coeffs(
  seed : Int32,
  index : Int32,
  pool_size : Int32,
  salt : Int32,
) -> Array[Float] {
  let values : Array[Float] = [
    -1.0, -0.75, -0.5, -0.25, 0.0, 0.25, 0.5, 0.75, 1.0,
  ]
  let result : Array[Float] = Array::make(pool_size, 0.0)
  for i = 0; i < pool_size; i = i + 1 {
    result[i] = values[af_test_value(
        seed,
        index * 13 + i + salt * 101,
        values.length(),
      )]
  }
  result
}

///|
fn af_test_epsilon(
  seed : Int32,
  index : Int32,
  pool_size : Int32,
) -> Array[Float] {
  let values : Array[Float] = [-1.0, -0.8, -0.5, -0.2, 0.0, 0.2, 0.5, 0.8, 1.0]
  let result : Array[Float] = Array::make(pool_size, 0.0)
  for i = 0; i < pool_size; i = i + 1 {
    result[i] = values[af_test_value(seed, index * 19 + i * 7, values.length())]
  }
  result
}

///|
fn af_new_or_abort(
  center : Float,
  coeffs : Array[Float],
) -> @verification.AffineForm {
  match @verification.AffineForm::new(center, coeffs) {
    Ok(value) => value
    Err(_) => abort("valid affine form construction failed")
  }
}

///|
fn af_mul_or_abort(
  left : @verification.AffineForm,
  right : @verification.AffineForm,
  new_symbol_start : Int32,
) -> @verification.AffineForm {
  match left.mul(right, new_symbol_start) {
    Ok(value) => value
    Err(_) => abort("valid affine multiplication failed")
  }
}

///|
fn af_concrete_or_abort(
  form : @verification.AffineForm,
) -> @verification.Interval {
  match form.concrete() {
    Ok(value) => value
    Err(_) => abort("valid affine concretization failed")
  }
}

///|
fn af_interval_mul_or_abort(
  left : @verification.Interval,
  right : @verification.Interval,
) -> @verification.Interval {
  match left.mul(right) {
    Ok(value) => value
    Err(_) => abort("valid interval multiplication failed")
  }
}

///|
test "affine multiplication preserves shared symbol dependence" {
  let x = af_new_or_abort(0.0, [1.0])
  let y = af_new_or_abort(0.0, [1.0])
  let product = af_mul_or_abort(x, y, 1)
  let affine = af_concrete_or_abort(product)
  let naive = af_interval_mul_or_abort(
    af_concrete_or_abort(x),
    af_concrete_or_abort(y),
  )
  let affine_width = affine.upper - affine.lower
  let naive_width = naive.upper - naive.lower
  println(
    "shared-symbol width: affine=\{affine_width.to_string()} naive=\{naive_width.to_string()}",
  )
  assert_true(affine.lower <= 0.0)
  assert_true(affine.upper >= 1.0)
  assert_true(affine_width > 0.0)
  assert_true(affine_width < naive_width * 0.75)
}

///|
test "affine multiplication corpus contains sampled truths" {
  let seed : Int32 = 20261208
  let corpus_size : Int32 = 500
  let samples_per_case : Int32 = 9
  let mut checked : Int32 = 0
  let mut violations : Int32 = 0
  for case_index = 0; case_index < corpus_size; case_index = case_index + 1 {
    let pool_size = 1 + af_test_value(seed, case_index * 7 + 1, 4)
    let left_center = af_test_center(seed, case_index * 17)
    let right_center = af_test_center(seed, case_index * 17 + 5)
    let left_coeffs = af_test_coeffs(seed, case_index, pool_size, 1)
    let right_coeffs = af_test_coeffs(seed, case_index, pool_size, 2)
    let left = af_new_or_abort(left_center, left_coeffs)
    let right = af_new_or_abort(right_center, right_coeffs)
    let product = af_mul_or_abort(left, right, pool_size)
    let concrete = af_concrete_or_abort(product)
    for sample_index = 0
        sample_index < samples_per_case
        sample_index = sample_index + 1 {
      let epsilon = af_test_epsilon(
        seed,
        case_index * 101 + sample_index,
        pool_size,
      )
      let mut left_value = left_center.to_double()
      let mut right_value = right_center.to_double()
      for i = 0; i < pool_size; i = i + 1 {
        let symbol = epsilon[i].to_double()
        left_value = left_value + left_coeffs[i].to_double() * symbol
        right_value = right_value + right_coeffs[i].to_double() * symbol
      }
      let truth = left_value * right_value
      if truth < concrete.lower.to_double() ||
        truth > concrete.upper.to_double() {
        violations = violations + 1
      }
      checked = checked + 1
    }
  }
  println(
    "containment corpus: cases=\{corpus_size.to_string()} samples=\{checked.to_string()} violations=\{violations.to_string()}",
  )
  assert_true(corpus_size >= 500)
  assert_eq(checked, corpus_size * samples_per_case)
  assert_eq(violations, 0)
}

///|
test "affine multiplication width excess stays at rounding scale" {
  let seed : Int32 = 20261209
  let corpus_size : Int32 = 500
  let mut checked : Int32 = 0
  let mut violations : Int32 = 0
  let mut raw_width_misses : Int32 = 0
  let mut max_relative_excess : Double = 0.0
  for case_index = 0; case_index < corpus_size; case_index = case_index + 1 {
    let pool_size = 1 + af_test_value(seed, case_index * 7 + 1, 4)
    let left = af_new_or_abort(
      af_test_center(seed, case_index * 17),
      af_test_coeffs(seed, case_index, pool_size, 3),
    )
    let right = af_new_or_abort(
      af_test_center(seed, case_index * 17 + 5),
      af_test_coeffs(seed, case_index, pool_size, 4),
    )
    let product = af_mul_or_abort(left, right, pool_size)
    let affine = af_concrete_or_abort(product)
    let left_interval = af_concrete_or_abort(left)
    let right_interval = af_concrete_or_abort(right)
    let naive = af_interval_mul_or_abort(left_interval, right_interval)
    if affine.lower < naive.lower || affine.upper > naive.upper {
      raw_width_misses = raw_width_misses + 1
      let naive_width = naive.upper.to_double() - naive.lower.to_double()
      let excess = Float::max(
        naive.lower - affine.lower,
        affine.upper - naive.upper,
      ).to_double()
      let relative_excess = if naive_width > 0.0 {
        excess / naive_width
      } else {
        excess
      }
      if relative_excess > max_relative_excess {
        max_relative_excess = relative_excess
      }
      if relative_excess > 1.0e-6 {
        violations = violations + 1
      }
      if raw_width_misses <= 3 {
        println(
          "width miss: relative=\{relative_excess.to_string()} affine=[\{affine.lower.to_string()},\{affine.upper.to_string()}] naive=[\{naive.lower.to_string()},\{naive.upper.to_string()}] left=[\{left_interval.lower.to_string()},\{left_interval.upper.to_string()}] right=[\{right_interval.lower.to_string()},\{right_interval.upper.to_string()}]",
        )
      }
    }
    checked = checked + 1
  }
  println(
    "width corpus: cases=\{checked.to_string()} violations=\{violations.to_string()} raw_width_misses=\{raw_width_misses.to_string()} max_relative_excess=\{max_relative_excess.to_string()}",
  )
  assert_eq(checked, corpus_size)
  assert_eq(violations, 0)
}

///|
test "zero-center multiplication encloses the square image" {
  let x = af_new_or_abort(0.0, [1.0])
  let product = af_mul_or_abort(x, x, 1)
  let concrete = af_concrete_or_abort(product)
  let probes : Array[Float] = [-1.0, -0.5, 0.0, 0.5, 1.0]
  for epsilon in probes {
    let truth = epsilon * epsilon
    assert_true(concrete.lower <= truth)
    assert_true(concrete.upper >= truth)
  }
}

///|
test "affine arithmetic fails closed at division poles and non-finite values" {
  let numerator = af_new_or_abort(1.0, [0.0])
  let denominator = af_new_or_abort(0.0, [1.0])
  match numerator.div(denominator, 1) {
    Err(@verification.IntervalError::DivisionByZero) => ()
    _ => abort("a denominator containing zero must fail")
  }
  let infinity = Float::reinterpret_from_int(0x7F800000)
  match @verification.AffineForm::new(infinity, [1.0]) {
    Err(@verification.IntervalError::InvalidInterval) => ()
    _ => abort("a non-finite center must fail")
  }
  match @verification.AffineForm::new(0.0, [infinity]) {
    Err(@verification.IntervalError::InvalidInterval) => ()
    _ => abort("a non-finite coefficient must fail")
  }
}

///|
test "affine boundary semantics match the interval fail-closed contract" {
  let nan = Float::reinterpret_from_int(0x7FC00000)
  let positive_infinity = Float::reinterpret_from_int(0x7F800000)
  let negative_infinity = Float::reinterpret_from_int(0xFF800000)
  let maximum = Float::reinterpret_from_int(0x7F7FFFFF)
  let minimum_subnormal = Float::reinterpret_from_int(0x00000001)
  let invalid_values : Array[Float] = [
    nan, positive_infinity, negative_infinity,
  ]
  for value in invalid_values {
    match @verification.AffineForm::new(value, [0.0]) {
      Err(@verification.IntervalError::InvalidInterval) => ()
      _ => abort("a non-finite affine center must fail closed")
    }
    match @verification.AffineForm::new(0.0, [value]) {
      Err(@verification.IntervalError::InvalidInterval) => ()
      _ => abort("a non-finite affine coefficient must fail closed")
    }
  }
  let signed_zero = af_new_or_abort(-0.0, [-0.0, 0.0])
  let zero_interval = af_concrete_or_abort(signed_zero)
  assert_true(zero_interval.lower <= 0.0)
  assert_true(zero_interval.upper >= 0.0)
  let tiny = af_new_or_abort(minimum_subnormal, [minimum_subnormal])
  let tiny_interval = af_concrete_or_abort(tiny)
  assert_true(tiny_interval.lower <= minimum_subnormal)
  assert_true(tiny_interval.upper >= minimum_subnormal)
  let huge = af_new_or_abort(maximum, [maximum, maximum])
  match huge.concrete() {
    Err(@verification.IntervalError::InvalidInterval) => ()
    _ => abort("affine radius overflow must fail closed")
  }
  let huge_one = af_new_or_abort(maximum, [maximum])
  match huge_one.add(huge_one) {
    Err(@verification.IntervalError::InvalidInterval) => ()
    _ => abort("affine addition overflow must fail closed")
  }
  match huge_one.mul(huge_one, 1) {
    Err(@verification.IntervalError::InvalidInterval) => ()
    _ => abort("affine multiplication overflow must fail closed")
  }
  let tiny_denominator = af_new_or_abort(minimum_subnormal, [0.0])
  match huge_one.div(tiny_denominator, 1) {
    Err(@verification.IntervalError::InvalidInterval) => ()
    Err(@verification.IntervalError::DivisionByZero) =>
      abort("affine division overflow was reported as DivisionByZero")
    Err(@verification.IntervalError::DimensionMismatch) =>
      abort("affine division overflow was reported as DimensionMismatch")
    _ => abort("affine division overflow must fail closed")
  }
  let pole = af_new_or_abort(0.0, [1.0])
  match huge_one.div(pole, 1) {
    Err(@verification.IntervalError::DivisionByZero) => ()
    _ => abort("affine division by a zero-containing form must fail")
  }
}
