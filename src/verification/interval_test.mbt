///|
fn interval_contains(interval : @verification.Interval, value : Float) -> Bool {
  interval.lower <= value && value <= interval.upper
}

///|
fn interval_result_is_invalid(
  result : Result[@verification.Interval, @verification.IntervalError],
) -> Bool {
  match result {
    Err(@verification.IntervalError::InvalidInterval) => true
    _ => false
  }
}

///|
fn interval_vector_result_is_invalid(
  result : Result[
    @verification.IntervalVector,
    @verification.IntervalError,
  ],
) -> Bool {
  match result {
    Err(@verification.IntervalError::InvalidInterval) => true
    _ => false
  }
}

///|
fn interval_float_result_is_invalid(
  result : Result[Float, @verification.IntervalError],
) -> Bool {
  match result {
    Err(@verification.IntervalError::InvalidInterval) => true
    _ => false
  }
}

///|
fn interval_float_array_result_is_invalid(
  result : Result[Array[Float], @verification.IntervalError],
) -> Bool {
  match result {
    Err(@verification.IntervalError::InvalidInterval) => true
    _ => false
  }
}

///|
test "interval add and sub round outward" {
  let left = @verification.Interval::new(0.1, 0.2)
  let right = @verification.Interval::new(0.2, 0.3)
  let sum = match left.add(right) {
    Ok(value) => value
    Err(_) => abort("interval addition failed")
  }
  assert_true(sum.lower <= 0.1 + 0.2)
  assert_true(sum.upper >= 0.2 + 0.3)
  let difference = match left.sub(right) {
    Ok(value) => value
    Err(_) => abort("interval subtraction failed")
  }
  assert_true(difference.lower <= 0.1 - 0.3)
  assert_true(difference.upper >= 0.2 - 0.2)
}

///|
test "interval multiplication handles sign changes" {
  let left = @verification.Interval::new(-2.0, 3.0)
  let right = @verification.Interval::new(-4.0, 5.0)
  let product = match left.mul(right) {
    Ok(value) => value
    Err(_) => abort("interval multiplication failed")
  }
  assert_true(product.lower <= -12.0)
  assert_true(product.upper >= 15.0)
}

///|
test "interval division rejects divisors containing zero" {
  let numerator = @verification.Interval::new(1.0, 2.0)
  let contains_zero = @verification.Interval::new(-1.0, 1.0)
  match numerator.div(contains_zero) {
    Err(@verification.IntervalError::DivisionByZero) => ()
    _ => abort("division by an interval containing zero must fail")
  }
  let positive = @verification.Interval::new(2.0, 4.0)
  let quotient = match numerator.div(positive) {
    Ok(value) => value
    Err(_) => abort("valid interval division failed")
  }
  assert_true(interval_contains(quotient, 0.25))
  assert_true(interval_contains(quotient, 1.0))
}

///|
test "interval matrix-vector multiplication" {
  let matrix : Array[Array[@verification.Interval]] = [
    [
      @verification.Interval::new(1.0, 1.0),
      @verification.Interval::new(2.0, 2.0),
    ],
    [
      @verification.Interval::new(3.0, 3.0),
      @verification.Interval::new(4.0, 4.0),
    ],
  ]
  let vector = @verification.IntervalVector::new([
    @verification.Interval::new(1.0, 1.0),
    @verification.Interval::new(1.0, 1.0),
  ])
  let product = match @verification.interval_matvec(matrix, vector) {
    Ok(value) => value
    Err(_) => abort("interval matrix-vector multiplication failed")
  }
  assert_true(interval_contains(product.values[0], 3.0))
  assert_true(interval_contains(product.values[1], 7.0))
}

///|
test "interval vector norm midpoint and radius" {
  let vector = @verification.IntervalVector::new([
    @verification.Interval::new(1.0, 3.0),
    @verification.Interval::new(-2.0, 2.0),
  ])
  let norm = match vector.norm_inf() {
    Ok(value) => value
    Err(_) => abort("interval norm failed")
  }
  assert_true(norm >= 2.0)
  assert_true(norm < 2.001)
  let midpoint = match vector.midpoint() {
    Ok(value) => value
    Err(_) => abort("interval midpoint failed")
  }
  let radius = match vector.radius() {
    Ok(value) => value
    Err(_) => abort("interval radius failed")
  }
  assert_eq(midpoint.length(), 2)
  assert_eq(radius.length(), 2)
  assert_true(Float::abs(midpoint[0] - 2.0) < 1.0e-6)
  assert_true(Float::abs(midpoint[1]) < 1.0e-6)
  assert_true(radius[0] >= 1.0)
  assert_true(radius[1] >= 2.0)
}

///|
test "interval boundary values fail closed instead of propagating NaN" {
  let nan = Float::reinterpret_from_int(0x7FC00000)
  let positive_infinity = Float::reinterpret_from_int(0x7F800000)
  let negative_infinity = Float::reinterpret_from_int(0xFF800000)
  let valid = @verification.Interval::new(1.0, 2.0)
  let invalid_values : Array[Float] = [
    nan, positive_infinity, negative_infinity,
  ]
  for value in invalid_values {
    let malformed = @verification.Interval::new(value, value)
    assert_false(malformed.is_valid())
    assert_true(interval_result_is_invalid(valid.add(malformed)))
    assert_true(interval_result_is_invalid(valid.sub(malformed)))
    assert_true(interval_result_is_invalid(valid.mul(malformed)))
    assert_true(interval_result_is_invalid(valid.div(malformed)))
    assert_true(interval_result_is_invalid(malformed.add(valid)))
    assert_true(interval_result_is_invalid(malformed.mul(valid)))
  }
  let empty = @verification.Interval::new(2.0, 1.0)
  assert_false(empty.is_valid())
  assert_true(interval_result_is_invalid(valid.add(empty)))
  assert_true(interval_result_is_invalid(valid.mul(empty)))
}

///|
test "interval signed zero and subnormal boundaries stay enclosed" {
  let positive_zero = @verification.Interval::new(0.0, 0.0)
  let negative_zero = @verification.Interval::new(-0.0, -0.0)
  let zero_sum = match positive_zero.add(negative_zero) {
    Ok(value) => value
    Err(_) => abort("signed-zero interval addition failed")
  }
  assert_true(interval_contains(zero_sum, 0.0))
  let minimum_subnormal = Float::reinterpret_from_int(0x00000001)
  let tiny = @verification.Interval::new(minimum_subnormal, minimum_subnormal)
  let one = @verification.Interval::new(1.0, 1.0)
  let tiny_product = match tiny.mul(one) {
    Ok(value) => value
    Err(_) => abort("subnormal interval multiplication failed")
  }
  assert_true(interval_contains(tiny_product, minimum_subnormal))
  let tiny_sum = match tiny.add(tiny) {
    Ok(value) => value
    Err(_) => abort("subnormal interval addition failed")
  }
  assert_true(interval_contains(tiny_sum, minimum_subnormal + minimum_subnormal))
  assert_false(tiny_product.lower.is_nan() || tiny_product.upper.is_nan())
  assert_false(tiny_sum.lower.is_nan() || tiny_sum.upper.is_nan())
}

///|
test "interval arithmetic reports overflow as InvalidInterval" {
  let maximum = Float::reinterpret_from_int(0x7F7FFFFF)
  let minimum_subnormal = Float::reinterpret_from_int(0x00000001)
  let huge = @verification.Interval::new(maximum, maximum)
  let tiny = @verification.Interval::new(minimum_subnormal, minimum_subnormal)
  assert_true(interval_result_is_invalid(huge.add(huge)))
  assert_true(interval_result_is_invalid(huge.mul(huge)))
  assert_true(interval_result_is_invalid(huge.div(tiny)))
}

///|
test "interval matrix-vector boundary inputs fail closed" {
  let nan = Float::reinterpret_from_int(0x7FC00000)
  let infinity = Float::reinterpret_from_int(0x7F800000)
  let maximum = Float::reinterpret_from_int(0x7F7FFFFF)
  let valid_vector = @verification.IntervalVector::new([
    @verification.Interval::new(1.0, 1.0),
  ])
  let malformed_matrix : Array[Array[@verification.Interval]] = [
    [@verification.Interval::new(nan, nan)],
  ]
  assert_true(interval_vector_result_is_invalid(
    @verification.interval_matvec(malformed_matrix, valid_vector),
  ))
  let overflow_matrix : Array[Array[@verification.Interval]] = [
    [@verification.Interval::new(maximum, maximum)],
  ]
  let large_vector = @verification.IntervalVector::new([
    @verification.Interval::new(2.0, 2.0),
  ])
  assert_true(interval_vector_result_is_invalid(
    @verification.interval_matvec(overflow_matrix, large_vector),
  ))
  let valid_matrix : Array[Array[@verification.Interval]] = [
    [@verification.Interval::new(1.0, 1.0)],
  ]
  let invalid_vector = @verification.IntervalVector::new([
    @verification.Interval::new(infinity, infinity),
  ])
  assert_true(interval_vector_result_is_invalid(
    @verification.interval_matvec(valid_matrix, invalid_vector),
  ))
}

///|
test "interval vector diagnostics reject invalid components and radius overflow" {
  let nan = Float::reinterpret_from_int(0x7FC00000)
  let maximum = Float::reinterpret_from_int(0x7F7FFFFF)
  let invalid_vector = @verification.IntervalVector::new([
    @verification.Interval::new(nan, nan),
  ])
  assert_true(interval_float_result_is_invalid(invalid_vector.norm_inf()))
  assert_true(interval_float_array_result_is_invalid(invalid_vector.midpoint()))
  assert_true(interval_float_array_result_is_invalid(invalid_vector.radius()))
  let extreme = @verification.IntervalVector::new([
    @verification.Interval::new(-maximum, maximum),
  ])
  assert_true(extreme.values[0].is_valid())
  // Outward radius of [-max,max] is +inf in Float. A diagnostic must not emit
  // that as a successful finite result; it fails closed like arithmetic.
  assert_true(interval_float_result_is_invalid(extreme.norm_inf()))
  assert_true(interval_float_array_result_is_invalid(extreme.radius()))
}
