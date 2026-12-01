///|
/// Result of a Krawczyk interval-Newton verification run.
pub(all) enum VerificationResult {
  ProvenBounded(IntervalVector)
  ProvenContradiction
  NotVerifiable
}

///|
fn point_interval(value : Float) -> Interval {
  Interval::new(value, value)
}

///|
fn interval_vector_add(
  left : IntervalVector,
  right : IntervalVector,
) -> Result[IntervalVector, IntervalError] {
  let n = left.length()
  if right.length() != n {
    return Err(DimensionMismatch)
  }
  let result : Array[Interval] = Array::make(n, Interval::new(0.0, 0.0))
  for i = 0; i < n; i = i + 1 {
    result[i] = match left.values[i].add(right.values[i]) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
  }
  Ok(IntervalVector::new(result))
}

///|
fn interval_vector_sub(
  left : IntervalVector,
  right : IntervalVector,
) -> Result[IntervalVector, IntervalError] {
  let n = left.length()
  if right.length() != n {
    return Err(DimensionMismatch)
  }
  let result : Array[Interval] = Array::make(n, Interval::new(0.0, 0.0))
  for i = 0; i < n; i = i + 1 {
    result[i] = match left.values[i].sub(right.values[i]) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
  }
  Ok(IntervalVector::new(result))
}

///|
fn point_interval_vector(values : Array[Float]) -> IntervalVector {
  let result : Array[Interval] = Array::make(
    values.length(),
    point_interval(0.0),
  )
  for i = 0; i < values.length(); i = i + 1 {
    result[i] = point_interval(values[i])
  }
  IntervalVector::new(result)
}

///|
fn real_matrix_as_intervals(
  matrix : Array[Array[Float]],
) -> Result[Array[Array[Interval]], IntervalError] {
  let n = matrix.length()
  let result : Array[Array[Interval]] = Array::make(n, [])
  for i = 0; i < n; i = i + 1 {
    if matrix[i].length() != n {
      return Err(DimensionMismatch)
    }
    let row : Array[Interval] = Array::make(n, point_interval(0.0))
    for j = 0; j < n; j = j + 1 {
      let value = matrix[i][j]
      if !is_finite_float(value) {
        return Err(InvalidInterval)
      }
      row[j] = point_interval(value)
    }
    result[i] = row
  }
  Ok(result)
}

///|
fn interval_identity_matrix(n : Int32) -> Array[Array[Interval]] {
  let result : Array[Array[Interval]] = Array::make(n, [])
  for i = 0; i < n; i = i + 1 {
    let row : Array[Interval] = Array::make(n, Interval::new(0.0, 0.0))
    row[i] = Interval::new(1.0, 1.0)
    result[i] = row
  }
  result
}

///|
fn interval_matrix_mul(
  left : Array[Array[Interval]],
  right : Array[Array[Interval]],
) -> Result[Array[Array[Interval]], IntervalError] {
  let n = left.length()
  if right.length() != n {
    return Err(DimensionMismatch)
  }
  for i = 0; i < n; i = i + 1 {
    if left[i].length() != n || right[i].length() != n {
      return Err(DimensionMismatch)
    }
    for j = 0; j < n; j = j + 1 {
      if !left[i][j].is_valid() || !right[i][j].is_valid() {
        return Err(InvalidInterval)
      }
    }
  }
  let result : Array[Array[Interval]] = Array::make(n, [])
  for i = 0; i < n; i = i + 1 {
    let row : Array[Interval] = Array::make(n, Interval::new(0.0, 0.0))
    result[i] = row
  }
  for i = 0; i < n; i = i + 1 {
    for j = 0; j < n; j = j + 1 {
      let mut sum = Interval::new(0.0, 0.0)
      for k = 0; k < n; k = k + 1 {
        let product = match left[i][k].mul(right[k][j]) {
          Ok(value) => value
          Err(error) => return Err(error)
        }
        sum = if k == 0 {
          product
        } else {
          match sum.add(product) {
            Ok(value) => value
            Err(error) => return Err(error)
          }
        }
      }
      result[i][j] = sum
    }
  }
  Ok(result)
}

///|
fn interval_matrix_sub(
  left : Array[Array[Interval]],
  right : Array[Array[Interval]],
) -> Result[Array[Array[Interval]], IntervalError] {
  let n = left.length()
  if right.length() != n {
    return Err(DimensionMismatch)
  }
  let result : Array[Array[Interval]] = Array::make(n, [])
  for i = 0; i < n; i = i + 1 {
    if left[i].length() != n || right[i].length() != n {
      return Err(DimensionMismatch)
    }
    let row : Array[Interval] = Array::make(n, Interval::new(0.0, 0.0))
    for j = 0; j < n; j = j + 1 {
      row[j] = match left[i][j].sub(right[i][j]) {
        Ok(value) => value
        Err(error) => return Err(error)
      }
    }
    result[i] = row
  }
  Ok(result)
}

///|
fn validate_krawczyk_inputs(
  matrix : Array[Array[Interval]],
  b : IntervalVector,
  inverse_approx : Array[Array[Float]],
  box : IntervalVector,
) -> Result[Unit, IntervalError] {
  let n = matrix.length()
  if n == 0 {
    return Err(DimensionMismatch)
  }
  if b.length() != n || inverse_approx.length() != n || box.length() != n {
    return Err(DimensionMismatch)
  }
  for i = 0; i < n; i = i + 1 {
    if matrix[i].length() != n || inverse_approx[i].length() != n {
      return Err(DimensionMismatch)
    }
    if !b.values[i].is_valid() || !box.values[i].is_valid() {
      return Err(InvalidInterval)
    }
    for j = 0; j < n; j = j + 1 {
      if !matrix[i][j].is_valid() {
        return Err(InvalidInterval)
      }
      if !is_finite_float(inverse_approx[i][j]) {
        return Err(InvalidInterval)
      }
    }
  }
  Ok(())
}

///|
/// Evaluate Krawczyk operator `K(X)` for an interval linear system.
///
/// For `x0 = mid(X)`, this computes
/// `x0 + R (b - A x0) + (I - R A) (X - x0)`, with every interval operation
/// rounded outward. `A` and `b` may themselves be intervals.
///
/// `inverse_approx` is the supplied real matrix `R`; this function never forms
/// or stores an inverse of `A`. Invalid dimensions, invalid intervals, or
/// floating-point overflow return `Err` rather than a NaN or infinite `Ok`
/// value.
pub fn try_krawczyk_operator(
  matrix : Array[Array[Interval]],
  b : IntervalVector,
  inverse_approx : Array[Array[Float]],
  box : IntervalVector,
) -> Result[IntervalVector, IntervalError] {
  match validate_krawczyk_inputs(matrix, b, inverse_approx, box) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  let midpoint = match box.midpoint() {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let x0 = point_interval_vector(midpoint)
  let ax0 = match interval_matvec(matrix, x0) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let residual = match interval_vector_sub(b, ax0) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let r_intervals = match real_matrix_as_intervals(inverse_approx) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let r_residual = match interval_matvec(r_intervals, residual) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let center = match interval_vector_add(x0, r_residual) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let ra = match interval_matrix_mul(r_intervals, matrix) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let m = match
    interval_matrix_sub(interval_identity_matrix(matrix.length()), ra) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let delta = match interval_vector_sub(box, x0) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let correction = match interval_matvec(m, delta) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  interval_vector_add(center, correction)
}

///|
/// Total form of `try_krawczyk_operator`.
///
/// Valid inputs return the outward-rounded interval enclosure. Invalid inputs
/// return an `IntervalVector` whose `error_status()` is `Some(error)` and whose
/// component array is empty; no NaN or infinite interval is returned as a
/// successful value.
pub fn krawczyk_operator(
  matrix : Array[Array[Interval]],
  b : IntervalVector,
  inverse_approx : Array[Array[Float]],
  box : IntervalVector,
) -> IntervalVector {
  match try_krawczyk_operator(matrix, b, inverse_approx, box) {
    Ok(value) => value
    Err(error) => IntervalVector::failed(error)
  }
}

///|
fn interval_intersection(left : Interval, right : Interval) -> Interval? {
  let lower = Float::max(left.lower, right.lower)
  let upper = Float::min(left.upper, right.upper)
  if lower > upper {
    None
  } else {
    Some(Interval::new(lower, upper))
  }
}

///|
fn intersect_interval_vectors(
  left : IntervalVector,
  right : IntervalVector,
) -> Result[IntervalVector?, IntervalError] {
  let n = left.length()
  if right.length() != n {
    return Err(DimensionMismatch)
  }
  let result : Array[Interval] = Array::make(n, Interval::new(0.0, 0.0))
  for i = 0; i < n; i = i + 1 {
    match interval_intersection(left.values[i], right.values[i]) {
      None => return Ok(None)
      Some(value) => result[i] = value
    }
  }
  Ok(Some(IntervalVector::new(result)))
}

///|
fn interval_is_strictly_inside(left : Interval, right : Interval) -> Bool {
  left.lower > right.lower && left.upper < right.upper
}

///|
fn vector_is_strictly_inside(
  left : IntervalVector,
  right : IntervalVector,
) -> Bool {
  if left.length() != right.length() {
    false
  } else {
    for i = 0; i < left.length(); i = i + 1 {
      if !interval_is_strictly_inside(left.values[i], right.values[i]) {
        return false
      }
    }
    true
  }
}

///|
fn all_radii_below(vector : IntervalVector, tolerance : Float) -> Bool {
  match vector.radius() {
    Err(_) => false
    Ok(radii) => {
      for radius in radii {
        if !(radius < tolerance) {
          return false
        }
      }
      true
    }
  }
}

///|
fn radii_not_larger(next : IntervalVector, current : IntervalVector) -> Bool {
  let next_radii = match next.radius() {
    Ok(value) => value
    Err(_) => return false
  }
  let current_radii = match current.radius() {
    Ok(value) => value
    Err(_) => return false
  }
  for i = 0; i < next_radii.length(); i = i + 1 {
    if next_radii[i] > current_radii[i] {
      return false
    }
  }
  true
}

///|
/// Run the Krawczyk interval-Newton iteration.
///
/// Starting from `X`, the iteration computes `K(X)` and then `X := X ∩ K(X)`.
/// The uniqueness claim in `ProvenBounded` has the standard Krawczyk
/// precondition `K(X) ⊂ int(X)` in every component. Mere intersection
/// containment cannot establish uniqueness: `X ∩ K(X)` is a subset of `X` by
/// construction. If the radii become smaller than `tol` without strict
/// containment, the run stops as `NotVerifiable` rather than asserting a proof.
pub fn interval_newton(
  matrix : Array[Array[Interval]],
  b : IntervalVector,
  inverse_approx : Array[Array[Float]],
  initial_box : IntervalVector,
  max_iter : Int32,
  tol : Float,
) -> VerificationResult {
  if max_iter <= 0 || !is_finite_float(tol) || tol < 0.0 {
    return NotVerifiable
  }
  match validate_krawczyk_inputs(matrix, b, inverse_approx, initial_box) {
    Err(_) => return NotVerifiable
    Ok(_) => ()
  }
  let mut current = initial_box
  for _iter = 0; _iter < max_iter; _iter = _iter + 1 {
    let image = match
      try_krawczyk_operator(matrix, b, inverse_approx, current) {
      Ok(value) => value
      Err(_) => return NotVerifiable
    }
    let next = match intersect_interval_vectors(current, image) {
      Ok(None) => return ProvenContradiction
      Ok(Some(value)) => value
      Err(_) => return NotVerifiable
    }
    if !radii_not_larger(next, current) {
      return NotVerifiable
    }
    if vector_is_strictly_inside(image, current) {
      return ProvenBounded(next)
    }
    if all_radii_below(next, tol) {
      return NotVerifiable
    }
    current = next
  }
  NotVerifiable
}
