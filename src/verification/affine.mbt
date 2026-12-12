///|
/// Affine form `center + sum(coeffs[i] * epsilon[i])` with every
/// `epsilon[i]` in `[-1, 1]`.
///
/// Coefficient positions are the shared implicit symbol pool. Operations
/// zero-pad the shorter operand to the larger pool and never choose a new
/// symbol for the caller. Multiplication and division require the caller to
/// pass the first new symbol index explicitly.
pub struct AffineForm {
  center : Float
  coeffs : Array[Float]
}

///|
fn af_is_finite(value : Float) -> Bool {
  is_finite_float(value)
}

///|
fn af_is_valid(center : Float, coeffs : Array[Float]) -> Bool {
  if !af_is_finite(center) {
    return false
  }
  for coeff in coeffs {
    if !af_is_finite(coeff) {
      return false
    }
  }
  true
}

///|
fn af_coeff_at(form : AffineForm, index : Int32) -> Float {
  if index < form.coeffs.length() {
    form.coeffs[index]
  } else {
    0.0
  }
}

///|
fn af_aligned_pool_size(left : AffineForm, right : AffineForm) -> Int32 {
  if left.coeffs.length() >= right.coeffs.length() {
    left.coeffs.length()
  } else {
    right.coeffs.length()
  }
}

///|
fn af_round_outward(value : Float) -> Result[Float, IntervalError] {
  if !af_is_finite(value) {
    return Err(InvalidInterval)
  }
  if value > 0.0 {
    let rounded = next_up(value)
    if af_is_finite(rounded) {
      Ok(rounded)
    } else {
      Err(InvalidInterval)
    }
  } else if value < 0.0 {
    let rounded = next_down(value)
    if af_is_finite(rounded) {
      Ok(rounded)
    } else {
      Err(InvalidInterval)
    }
  } else {
    Ok(0.0)
  }
}

///|
fn af_round_up_nonnegative(value : Float) -> Result[Float, IntervalError] {
  if !af_is_finite(value) || value < 0.0 {
    return Err(InvalidInterval)
  }
  if value == 0.0 {
    Ok(0.0)
  } else {
    let rounded = next_up(value)
    if af_is_finite(rounded) {
      Ok(rounded)
    } else {
      Err(InvalidInterval)
    }
  }
}

///|
/// Float32 unit roundoff `u = 2^-24`. The significand has 24 bits, so one
/// relative rounding step is bounded by `u`.
let affine_float_unit_roundoff : Double = 1.0 / 16777216.0

///|
/// Explicit relative safety factor for a residual sum with `term_count`
/// floating-point additions.
///
/// For `n` rounded additions the standard gamma bound is
///
/// ```text
/// gamma_n = n*u / (1 - n*u),    u = 2^-24
/// ```
///
/// The factor is `next_up(1 + gamma_n)`, so multiplying the accumulated
/// residual by it can only widen the certificate. This is derived from the
/// IEEE-754 rounding model and the summation length; it is not a tuned
/// constant. The `n*u >= 0.5` guard fails closed to 2.0 rather than dividing by
/// a near-zero denominator.
pub fn affine_residual_safety_factor(term_count : Int32) -> Float {
  if term_count <= 0 {
    return 1.0
  }
  let n = Float::from_int(term_count).to_double()
  let nu = n * affine_float_unit_roundoff
  if nu >= 0.5 {
    return 2.0
  }
  let gamma = nu / (1.0 - nu)
  let rounded = next_up(Float::from_double(1.0 + gamma))
  if af_is_finite(rounded) {
    rounded
  } else {
    2.0
  }
}

///|
fn af_sum_abs_upper(
  form : AffineForm,
  size : Int32,
) -> Result[Float, IntervalError] {
  let mut sum : Float = 0.0
  for i = 0; i < size; i = i + 1 {
    let magnitude = Float::abs(af_coeff_at(form, i))
    if !af_is_finite(magnitude) {
      return Err(InvalidInterval)
    }
    // Use the zero-preserving upward helper. A raw next_up(0 + 0) would turn a
    // genuinely zero coefficient radius into the minimum subnormal, which can
    // make a harmless divisor look like it reaches zero (WP-5).
    sum = match af_round_up_nonnegative(sum + magnitude) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
  }
  Ok(sum)
}

///|
pub fn AffineForm::new(
  center : Float,
  coeffs : Array[Float],
) -> Result[AffineForm, IntervalError] {
  if !af_is_valid(center, coeffs) {
    return Err(InvalidInterval)
  }
  Ok({ center, coeffs, })
}

///|
pub fn AffineForm::add(
  self : AffineForm,
  other : AffineForm,
) -> Result[AffineForm, IntervalError] {
  if !af_is_valid(self.center, self.coeffs) ||
    !af_is_valid(other.center, other.coeffs) {
    return Err(InvalidInterval)
  }
  let size = af_aligned_pool_size(self, other)
  let coeffs : Array[Float] = Array::make(size, 0.0)
  for i = 0; i < size; i = i + 1 {
    let exact = af_coeff_at(self, i).to_double() +
      af_coeff_at(other, i).to_double()
    coeffs[i] = match af_round_outward(Float::from_double(exact)) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
  }
  let center = match
    af_round_outward(
      Float::from_double(self.center.to_double() + other.center.to_double()),
    ) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  Ok({ center, coeffs, })
}

///|
pub fn AffineForm::sub(
  self : AffineForm,
  other : AffineForm,
) -> Result[AffineForm, IntervalError] {
  if !af_is_valid(self.center, self.coeffs) ||
    !af_is_valid(other.center, other.coeffs) {
    return Err(InvalidInterval)
  }
  let size = af_aligned_pool_size(self, other)
  let coeffs : Array[Float] = Array::make(size, 0.0)
  for i = 0; i < size; i = i + 1 {
    let exact = af_coeff_at(self, i).to_double() -
      af_coeff_at(other, i).to_double()
    coeffs[i] = match af_round_outward(Float::from_double(exact)) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
  }
  let center = match
    af_round_outward(
      Float::from_double(self.center.to_double() - other.center.to_double()),
    ) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  Ok({ center, coeffs, })
}

///|
/// Outward-rounded coefficient radius `sum(abs(coeffs[i]))`.
pub fn AffineForm::radius(self : AffineForm) -> Result[Float, IntervalError] {
  if !af_is_valid(self.center, self.coeffs) {
    return Err(InvalidInterval)
  }
  af_sum_abs_upper(self, self.coeffs.length())
}

///|
/// Affine center. Enclosure width is reported by `radius` and `concrete`.
pub fn AffineForm::midpoint(self : AffineForm) -> Result[Float, IntervalError] {
  if !af_is_valid(self.center, self.coeffs) {
    return Err(InvalidInterval)
  }
  Ok(self.center)
}

///|
/// Concrete interval `center +/- sum(abs(coeffs[i]))`, rounded outward.
pub fn AffineForm::concrete(
  self : AffineForm,
) -> Result[Interval, IntervalError] {
  let radius = match self.radius() {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  rounded_interval(self.center - radius, self.center + radius)
}

///|
/// The centered Chebyshev product is sound but is not always a subset of the
/// naive interval product when operand signs are correlated. The earlier
/// implementation intersected the two enclosures and then shrank the
/// intersection inward. That loses a top sliver of an asymmetric intersection
/// and is unsound (B5[r3-affine]). Clipping is therefore disabled.
///
/// This helper is a hull fallback, not a clip: if the affine result is already
/// inside the naive product, keep it; otherwise return the naive product as a
/// sound interval hull. The naive product is independently proved, so the
/// fallback can only widen. The proof replay is always naive; the terminal
/// decision may use the affine backend only when `hull_safe` (in
/// `credibility.mbt`) accepts the enclosure.
fn af_sound_mul_hull(
  result : AffineForm,
  left : AffineForm,
  right : AffineForm,
  new_symbol_start : Int32,
) -> Result[AffineForm, IntervalError] {
  let affine_interval = match result.concrete() {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let left_interval = match left.concrete() {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let right_interval = match right.concrete() {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let naive = match left_interval.mul(right_interval) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  if affine_interval.lower >= naive.lower &&
    affine_interval.upper <= naive.upper {
    return Ok(result)
  }
  if !naive.is_valid() {
    return Err(InvalidInterval)
  }
  let lower = naive.lower
  let upper = naive.upper
  let midpoint = Float::from_double(
    (lower.to_double() + upper.to_double()) * 0.5,
  )
  if !af_is_finite(midpoint) {
    return Err(InvalidInterval)
  }
  let center = if midpoint < lower {
    lower
  } else if midpoint > upper {
    upper
  } else {
    midpoint
  }
  let left_gap = center - lower
  let right_gap = upper - center
  let radius = next_up(Float::max(left_gap, right_gap))
  if !af_is_finite(radius) || radius < left_gap || radius < right_gap {
    return Err(InvalidInterval)
  }
  let coeffs : Array[Float] = Array::make(new_symbol_start + 1, 0.0)
  coeffs[new_symbol_start] = radius
  let fallback = { center, coeffs, }
  let fallback_interval = match fallback.concrete() {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  if fallback_interval.lower <= lower && fallback_interval.upper >= upper {
    Ok(fallback)
  } else {
    Ok(result)
  }
}

///|
/// Multiply two affine forms using the centered Chebyshev affine product.
///
/// With `x = x0 + A`, `y = y0 + B`, `A = sum(a_i epsilon_i)` and
/// `B = sum(b_i epsilon_i)`,
///
/// ```text
/// x*y = x0*y0 + x0*B + y0*A + A*B
/// A*B = sum_i a_i*b_i*epsilon_i^2 + sum_{i != j} a_i*b_j*epsilon_i*epsilon_j
/// ```
///
/// Each squared term is enclosed by its midpoint `a_i*b_i/2` plus an
/// independent radius `abs(a_i*b_i)/2`; all off-diagonal cross terms have
/// aggregate radius `sum_{i != j} abs(a_i*b_j)`. The aggregate is stored in
/// the caller-selected new symbol. Keeping the quadratic residual independent
/// is what makes the result both sound and tighter than naive interval
/// multiplication. An artificial outward center shift is deliberately not
/// applied: it would widen a zero-center form and lose the shared-symbol gain.
///
/// The new symbol index must not overwrite an existing aligned coefficient.
///
/// Inductive invariant: if each input interval contains its true value, then
/// `concrete()` of the returned form contains the true product. When the affine
/// result is wider than the naive product, the fallback uses the naive product
/// as a sound interval hull; intersection with a non-superset is forbidden.
pub fn AffineForm::mul(
  self : AffineForm,
  other : AffineForm,
  new_symbol_start : Int32,
) -> Result[AffineForm, IntervalError] {
  if !af_is_valid(self.center, self.coeffs) ||
    !af_is_valid(other.center, other.coeffs) {
    return Err(InvalidInterval)
  }
  let size = af_aligned_pool_size(self, other)
  if new_symbol_start < 0 || new_symbol_start < size {
    return Err(DimensionMismatch)
  }
  let result_size = new_symbol_start + 1
  let coeffs : Array[Float] = Array::make(result_size, 0.0)
  let x0 = self.center.to_double()
  let y0 = other.center.to_double()
  let mut center = x0 * y0
  let mut residual : Float = 0.0
  for i = 0; i < size; i = i + 1 {
    let left_coeff = af_coeff_at(self, i)
    let right_coeff = af_coeff_at(other, i)
    let a = left_coeff.to_double()
    let b = right_coeff.to_double()
    let diagonal = a * b
    center = center + 0.5 * diagonal
    residual = match
      af_round_up_nonnegative(
        Float::from_double(residual.to_double() + 0.5 * Double::abs(diagonal)),
      ) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
    let linear = x0 * b + y0 * a
    coeffs[i] = match af_round_outward(Float::from_double(linear)) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
  }
  for i = 0; i < size; i = i + 1 {
    let a = af_coeff_at(self, i).to_double()
    for j = 0; j < size; j = j + 1 {
      if i != j {
        let b = af_coeff_at(other, j).to_double()
        residual = match
          af_round_up_nonnegative(
            Float::from_double(residual.to_double() + Double::abs(a * b)),
          ) {
          Ok(value) => value
          Err(error) => return Err(error)
        }
      }
    }
  }
  let rounded_center = match af_round_outward(Float::from_double(center)) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  residual = match
    af_round_up_nonnegative(
      Float::from_double(
        residual.to_double() + Double::abs(rounded_center.to_double() - center),
      ),
    ) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let residual_terms = size + size * (size - 1) + 1
  let residual_factor = affine_residual_safety_factor(residual_terms)
  residual = match
    af_round_up_nonnegative(
      Float::from_double(residual.to_double() * residual_factor.to_double()),
    ) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  coeffs[new_symbol_start] = residual
  af_sound_mul_hull(
    { center: rounded_center, coeffs, },
    self,
    other,
    new_symbol_start,
  )
}

///|
/// Divide by a denominator whose center dominates its coefficient radius.
///
/// The precondition is `sum(abs(b_i)) / abs(d0) < 1`, so the denominator
/// interval cannot contain zero. The first-order quotient is centered by
/// `c/d0` and uses coefficient `a_i/d0 - c*b_i/d0^2`. The discarded terms are
///
/// ```text
/// - A*B/d0 + x*u^2/(d0*(1+u)),   u = B/d0,  abs(u) <= rho < 1,
/// ```
///
/// bounded in absolute value by
///
/// ```text
/// sum|a_i|*sum|b_i|/abs(d0)
///   + (abs(c)+sum|a_i|)*rho^2/(abs(d0)*(1-rho)).
/// ```
///
/// That bound is rounded upward into the caller-selected new symbol.
pub fn AffineForm::div(
  self : AffineForm,
  other : AffineForm,
  new_symbol_start : Int32,
) -> Result[AffineForm, IntervalError] {
  if !af_is_valid(self.center, self.coeffs) ||
    !af_is_valid(other.center, other.coeffs) {
    return Err(InvalidInterval)
  }
  let size = af_aligned_pool_size(self, other)
  if new_symbol_start < 0 || new_symbol_start < size {
    return Err(DimensionMismatch)
  }
  if other.center == 0.0 {
    return Err(DivisionByZero)
  }
  let denominator_radius = match af_sum_abs_upper(other, size) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let denominator_center = Double::abs(other.center.to_double())
  let rho = denominator_radius.to_double() / denominator_center
  if !af_is_finite(denominator_radius) || !(rho < 1.0) {
    return Err(DivisionByZero)
  }
  let numerator_radius = match af_sum_abs_upper(self, size) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let result_size = new_symbol_start + 1
  let coeffs : Array[Float] = Array::make(result_size, 0.0)
  let center_value = self.center.to_double()
  let inverse_center = 1.0 / other.center.to_double()
  let inverse_square = inverse_center * inverse_center
  for i = 0; i < size; i = i + 1 {
    let left_coeff = af_coeff_at(self, i).to_double()
    let right_coeff = af_coeff_at(other, i).to_double()
    let exact = left_coeff * inverse_center -
      center_value * right_coeff * inverse_square
    coeffs[i] = match af_round_outward(Float::from_double(exact)) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
  }
  let first_order = numerator_radius.to_double() *
    denominator_radius.to_double() /
    denominator_center
  let remainder = (Double::abs(center_value) + numerator_radius.to_double()) *
    rho *
    rho /
    (denominator_center * (1.0 - rho))
  let residual = match
    af_round_up_nonnegative(Float::from_double(first_order + remainder)) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let center = match
    af_round_outward(Float::from_double(center_value * inverse_center)) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let center_gap = Double::abs(
    center.to_double() - center_value * inverse_center,
  )
  let residual_sum = match
    af_round_up_nonnegative(
      Float::from_double(residual.to_double() + center_gap),
    ) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let residual_factor = affine_residual_safety_factor(size + 4)
  let rounded_residual = match
    af_round_up_nonnegative(
      Float::from_double(residual_sum.to_double() * residual_factor.to_double()),
    ) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  coeffs[new_symbol_start] = rounded_residual
  Ok({ center, coeffs, })
}
