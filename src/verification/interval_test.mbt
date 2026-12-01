///|
fn interval_contains(interval : @verification.Interval, value : Float) -> Bool {
  interval.lower <= value && value <= interval.upper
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
