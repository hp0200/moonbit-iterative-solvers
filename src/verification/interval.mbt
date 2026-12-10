///|
/// Error returned by interval operations when their preconditions fail.
pub(all) enum IntervalError {
  InvalidInterval
  DivisionByZero
  DimensionMismatch
}

///|
/// Closed floating-point interval `[lower, upper]`.
///
/// Valid intervals have finite endpoints and `lower <= upper`. NaN, either
/// infinity, or an inverted pair is an invalid interval. Interval operations do
/// not propagate such values: they return `Err(InvalidInterval)` before any
/// arithmetic. A finite operation whose outward rounding cannot be represented
/// (overflow to infinity) also returns `Err(InvalidInterval)`. There is no path
/// that silently turns NaN into zero.
pub struct Interval {
  lower : Float
  upper : Float
}

///|
/// Construct an unchecked interval. This is a plain pair constructor; call
/// `is_valid()` when the provenance is not already known. Every arithmetic
/// entry point performs the validity check itself.
pub fn Interval::new(lower : Float, upper : Float) -> Interval {
  { lower, upper, }
}

///|
fn is_finite_float(value : Float) -> Bool {
  !value.is_nan() && !value.is_inf()
}

///|
fn next_up(value : Float) -> Float {
  if value.is_nan() {
    return value
  }
  if value.is_inf() && value > 0.0 {
    return value
  }
  if value == 0.0 {
    return Float::reinterpret_from_uint(0x00000001U)
  }
  let bits = value.reinterpret_as_uint()
  if value > 0.0 {
    Float::reinterpret_from_uint(bits + 1U)
  } else {
    Float::reinterpret_from_uint(bits - 1U)
  }
}

///|
fn next_down(value : Float) -> Float {
  if value.is_nan() {
    return value
  }
  if value.is_inf() && value < 0.0 {
    return value
  }
  if value == 0.0 {
    return Float::reinterpret_from_uint(0x80000001U)
  }
  let bits = value.reinterpret_as_uint()
  if value > 0.0 {
    Float::reinterpret_from_uint(bits - 1U)
  } else {
    Float::reinterpret_from_uint(bits + 1U)
  }
}

///|
fn rounded_interval(
  lower : Float,
  upper : Float,
) -> Result[Interval, IntervalError] {
  let result = Interval::new(next_down(lower), next_up(upper))
  if is_finite_float(result.lower) &&
    is_finite_float(result.upper) &&
    result.lower <= result.upper {
    Ok(result)
  } else {
    Err(InvalidInterval)
  }
}

///|
/// Return whether this interval is finite and non-empty. Invalid intervals are
/// rejected by all arithmetic entry points; they are never treated as `[0,0]`.
pub fn Interval::is_valid(self : Interval) -> Bool {
  is_finite_float(self.lower) &&
  is_finite_float(self.upper) &&
  self.lower <= self.upper
}

///|
/// Add two intervals with outward rounding. Invalid inputs and unrepresentable
/// outward bounds return `Err(InvalidInterval)`.
pub fn Interval::add(
  self : Interval,
  other : Interval,
) -> Result[Interval, IntervalError] {
  if !self.is_valid() || !other.is_valid() {
    return Err(InvalidInterval)
  }
  rounded_interval(self.lower + other.lower, self.upper + other.upper)
}

///|
/// Subtract two intervals with outward rounding. Invalid inputs and
/// unrepresentable outward bounds return `Err(InvalidInterval)`.
pub fn Interval::sub(
  self : Interval,
  other : Interval,
) -> Result[Interval, IntervalError] {
  if !self.is_valid() || !other.is_valid() {
    return Err(InvalidInterval)
  }
  rounded_interval(self.lower - other.upper, self.upper - other.lower)
}

///|
/// Multiply two intervals with outward rounding. Invalid inputs and
/// unrepresentable outward bounds return `Err(InvalidInterval)`.
pub fn Interval::mul(
  self : Interval,
  other : Interval,
) -> Result[Interval, IntervalError] {
  if !self.is_valid() || !other.is_valid() {
    return Err(InvalidInterval)
  }
  let ac = self.lower * other.lower
  let ad = self.lower * other.upper
  let bc = self.upper * other.lower
  let bd = self.upper * other.upper
  let lower = Float::min(Float::min(ac, ad), Float::min(bc, bd))
  let upper = Float::max(Float::max(ac, ad), Float::max(bc, bd))
  rounded_interval(lower, upper)
}

///|
/// Divide two intervals with outward rounding.
///
/// The divisor must not contain zero. Invalid inputs and unrepresentable
/// outward bounds return `Err(InvalidInterval)`; a divisor containing zero
/// returns `Err(DivisionByZero)`.
pub fn Interval::div(
  self : Interval,
  other : Interval,
) -> Result[Interval, IntervalError] {
  if !self.is_valid() || !other.is_valid() {
    return Err(InvalidInterval)
  }
  if other.lower <= 0.0 && other.upper >= 0.0 {
    return Err(DivisionByZero)
  }
  let ac = self.lower / other.lower
  let ad = self.lower / other.upper
  let bc = self.upper / other.lower
  let bd = self.upper / other.upper
  let lower = Float::min(Float::min(ac, ad), Float::min(bc, bd))
  let upper = Float::max(Float::max(ac, ad), Float::max(bc, bd))
  rounded_interval(lower, upper)
}

///|
fn Interval::midpoint_value(self : Interval) -> Float {
  Float::from_double((self.lower.to_double() + self.upper.to_double()) * 0.5)
}

///|
fn Interval::radius_upper(self : Interval) -> Float {
  let radius = Float::from_double(
    (self.upper.to_double() - self.lower.to_double()) * 0.5,
  )
  next_up(radius)
}

///|
/// Array wrapper for an interval vector.
pub struct IntervalVector {
  values : Array[Interval]
  error : IntervalError?
}

///|
pub fn IntervalVector::new(values : Array[Interval]) -> IntervalVector {
  { values, error: None, }
}

///|
fn IntervalVector::failed(error : IntervalError) -> IntervalVector {
  { values: [], error: Some(error), }
}

///|
/// Return the construction error carried by this vector, if any. Arithmetic
/// helpers return `Result`; this status is used by total public wrappers.
pub fn IntervalVector::error_status(self : IntervalVector) -> IntervalError? {
  self.error
}

///|
pub fn IntervalVector::length(self : IntervalVector) -> Int32 {
  self.values.length()
}

///|
/// Multiply an interval matrix by an interval vector with outward rounding.
/// Shape mismatches, empty/inverted/non-finite intervals, and overflow all
/// return an error. No partially computed vector is returned.
pub fn interval_matvec(
  matrix : Array[Array[Interval]],
  vector : IntervalVector,
) -> Result[IntervalVector, IntervalError] {
  let n = matrix.length()
  if vector.values.length() != n {
    return Err(DimensionMismatch)
  }
  for row in matrix {
    if row.length() != n {
      return Err(DimensionMismatch)
    }
  }
  for row in matrix {
    for value in row {
      if !value.is_valid() {
        return Err(InvalidInterval)
      }
    }
  }
  for value in vector.values {
    if !value.is_valid() {
      return Err(InvalidInterval)
    }
  }
  let result : Array[Interval] = Array::make(n, Interval::new(0.0, 0.0))
  for i = 0; i < n; i = i + 1 {
    let mut sum = Interval::new(0.0, 0.0)
    for j = 0; j < n; j = j + 1 {
      let product = match matrix[i][j].mul(vector.values[j]) {
        Ok(value) => value
        Err(error) => return Err(error)
      }
      if j == 0 {
        sum = product
      } else {
        sum = match sum.add(product) {
          Ok(value) => value
          Err(error) => return Err(error)
        }
      }
    }
    result[i] = sum
  }
  Ok(IntervalVector::new(result))
}

///|
/// Maximum component interval radius, rounded upward. An empty vector has norm
/// zero. Invalid components and an outward radius that overflows to infinity
/// return `Err(InvalidInterval)`; this diagnostic never reports a successful
/// infinite norm.
pub fn IntervalVector::norm_inf(
  self : IntervalVector,
) -> Result[Float, IntervalError] {
  let mut result : Float = 0.0
  for value in self.values {
    if !value.is_valid() {
      return Err(InvalidInterval)
    }
    let radius = value.radius_upper()
    if !is_finite_float(radius) {
      return Err(InvalidInterval)
    }
    if radius > result {
      result = radius
    }
  }
  Ok(result)
}

///|
/// Component midpoints.
pub fn IntervalVector::midpoint(
  self : IntervalVector,
) -> Result[Array[Float], IntervalError] {
  let result : Array[Float] = Array::make(self.values.length(), 0.0)
  for i = 0; i < self.values.length(); i = i + 1 {
    if !self.values[i].is_valid() {
      return Err(InvalidInterval)
    }
    result[i] = self.values[i].midpoint_value()
  }
  Ok(result)
}

///|
/// Component radii, each rounded upward. Invalid components and radii that
/// overflow to infinity return `Err(InvalidInterval)`.
pub fn IntervalVector::radius(
  self : IntervalVector,
) -> Result[Array[Float], IntervalError] {
  let result : Array[Float] = Array::make(self.values.length(), 0.0)
  for i = 0; i < self.values.length(); i = i + 1 {
    if !self.values[i].is_valid() {
      return Err(InvalidInterval)
    }
    let radius = self.values[i].radius_upper()
    if !is_finite_float(radius) {
      return Err(InvalidInterval)
    }
    result[i] = radius
  }
  Ok(result)
}
