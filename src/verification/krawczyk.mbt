///|
/// Result of a Krawczyk interval-Newton verification run.
pub(all) enum VerificationResult {
  ProvenBounded(IntervalVector)
  ProvenContradiction
  NotVerifiable
}

///|
priv struct IntervalNewtonOutcome {
  result : VerificationResult
  /// For `ProvenBounded`, the strict-inclusion pre-image. For
  /// `ProvenContradiction`, the box `X` whose naive image is disjoint.
  proof_box : IntervalVector?
}

///|
/// Backend selection for the Krawczyk iteration.
pub(all) enum KrawczykBackend {
  Naive
  Affine
}

///|
pub let krawczyk_backend_naive : KrawczykBackend = KrawczykBackend::Naive

///|
pub let krawczyk_backend_affine : KrawczykBackend = KrawczykBackend::Affine

///|
pub let default_krawczyk_backend : KrawczykBackend = KrawczykBackend::Affine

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
fn try_krawczyk_operator_with_backend(
  matrix : Array[Array[Interval]],
  b : IntervalVector,
  inverse_approx : Array[Array[Float]],
  box : IntervalVector,
  backend : KrawczykBackend,
) -> Result[IntervalVector, IntervalError] {
  match backend {
    Naive => try_krawczyk_operator(matrix, b, inverse_approx, box)
    Affine => try_krawczyk_operator_affine(matrix, b, inverse_approx, box)
  }
}

///|
fn affine_constant_form(
  value : Float,
  pool_size : Int32,
) -> Result[AffineForm, IntervalError] {
  AffineForm::new(value, Array::make(pool_size, 0.0))
}

///|
fn affine_scale(
  form : AffineForm,
  scalar : Float,
) -> Result[AffineForm, IntervalError] {
  if !is_finite_float(scalar) || !is_finite_float(form.center) {
    return Err(InvalidInterval)
  }
  let coeffs : Array[Float] = Array::make(form.coeffs.length(), 0.0)
  for i = 0; i < form.coeffs.length(); i = i + 1 {
    let exact = form.coeffs[i].to_double() * scalar.to_double()
    coeffs[i] = match af_round_outward(Float::from_double(exact)) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
  }
  let center_exact = form.center.to_double() * scalar.to_double()
  let center = match af_round_outward(Float::from_double(center_exact)) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  AffineForm::new(center, coeffs)
}

///|
fn affine_vector_add_forms(
  left : Array[AffineForm],
  right : Array[AffineForm],
) -> Result[Array[AffineForm], IntervalError] {
  let n = left.length()
  if right.length() != n {
    return Err(DimensionMismatch)
  }
  let result : Array[AffineForm] = Array::make(
    n,
    match affine_constant_form(0.0, 0) {
      Ok(value) => value
      Err(error) => return Err(error)
    },
  )
  for i = 0; i < n; i = i + 1 {
    result[i] = match left[i].add(right[i]) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
  }
  Ok(result)
}

///|
fn affine_vector_sub_forms(
  left : Array[AffineForm],
  right : Array[AffineForm],
) -> Result[Array[AffineForm], IntervalError] {
  let n = left.length()
  if right.length() != n {
    return Err(DimensionMismatch)
  }
  let result : Array[AffineForm] = Array::make(
    n,
    match affine_constant_form(0.0, 0) {
      Ok(value) => value
      Err(error) => return Err(error)
    },
  )
  for i = 0; i < n; i = i + 1 {
    result[i] = match left[i].sub(right[i]) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
  }
  Ok(result)
}

///|
fn affine_vector_add_points(
  points : Array[Float],
  forms : Array[AffineForm],
) -> Result[Array[AffineForm], IntervalError] {
  let n = points.length()
  if forms.length() != n {
    return Err(DimensionMismatch)
  }
  let result : Array[AffineForm] = Array::make(
    n,
    match affine_constant_form(0.0, 0) {
      Ok(value) => value
      Err(error) => return Err(error)
    },
  )
  for i = 0; i < n; i = i + 1 {
    let constant = match
      affine_constant_form(points[i], forms[i].coeffs.length()) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
    result[i] = match forms[i].add(constant) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
  }
  Ok(result)
}

///|
fn affine_vector_sub_points(
  forms : Array[AffineForm],
  points : Array[Float],
) -> Result[Array[AffineForm], IntervalError] {
  let n = forms.length()
  if points.length() != n {
    return Err(DimensionMismatch)
  }
  let result : Array[AffineForm] = Array::make(
    n,
    match affine_constant_form(0.0, 0) {
      Ok(value) => value
      Err(error) => return Err(error)
    },
  )
  for i = 0; i < n; i = i + 1 {
    let constant = match
      affine_constant_form(points[i], forms[i].coeffs.length()) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
    result[i] = match forms[i].sub(constant) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
  }
  Ok(result)
}

///|
fn affine_matvec_point(
  matrix : Array[Array[AffineForm]],
  vector : Array[Float],
) -> Result[Array[AffineForm], IntervalError] {
  let n = matrix.length()
  if vector.length() != n {
    return Err(DimensionMismatch)
  }
  let zero = match affine_constant_form(0.0, 0) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let result : Array[AffineForm] = Array::make(n, zero)
  for i = 0; i < n; i = i + 1 {
    if matrix[i].length() != n {
      return Err(DimensionMismatch)
    }
    let mut sum = zero
    for j = 0; j < n; j = j + 1 {
      let term = match affine_scale(matrix[i][j], vector[j]) {
        Ok(value) => value
        Err(error) => return Err(error)
      }
      sum = match sum.add(term) {
        Ok(value) => value
        Err(error) => return Err(error)
      }
    }
    result[i] = sum
  }
  Ok(result)
}

///|
fn affine_matvec_real(
  matrix : Array[Array[Float]],
  vector : Array[AffineForm],
) -> Result[Array[AffineForm], IntervalError] {
  let n = matrix.length()
  if vector.length() != n {
    return Err(DimensionMismatch)
  }
  let zero = match affine_constant_form(0.0, 0) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let result : Array[AffineForm] = Array::make(n, zero)
  for i = 0; i < n; i = i + 1 {
    if matrix[i].length() != n {
      return Err(DimensionMismatch)
    }
    let mut sum = zero
    for j = 0; j < n; j = j + 1 {
      let term = match affine_scale(vector[j], matrix[i][j]) {
        Ok(value) => value
        Err(error) => return Err(error)
      }
      sum = match sum.add(term) {
        Ok(value) => value
        Err(error) => return Err(error)
      }
    }
    result[i] = sum
  }
  Ok(result)
}

///|
fn affine_matrix_real_mul(
  left : Array[Array[Float]],
  right : Array[Array[AffineForm]],
) -> Result[Array[Array[AffineForm]], IntervalError] {
  let n = left.length()
  if right.length() != n {
    return Err(DimensionMismatch)
  }
  let zero = match affine_constant_form(0.0, 0) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let result : Array[Array[AffineForm]] = Array::make(n, [])
  for i = 0; i < n; i = i + 1 {
    if left[i].length() != n || right[i].length() != n {
      return Err(DimensionMismatch)
    }
    let row : Array[AffineForm] = Array::make(n, zero)
    for j = 0; j < n; j = j + 1 {
      let mut sum = zero
      for k = 0; k < n; k = k + 1 {
        if right[k].length() != n {
          return Err(DimensionMismatch)
        }
        let term = match affine_scale(right[k][j], left[i][k]) {
          Ok(value) => value
          Err(error) => return Err(error)
        }
        sum = match sum.add(term) {
          Ok(value) => value
          Err(error) => return Err(error)
        }
      }
      row[j] = sum
    }
    result[i] = row
  }
  Ok(result)
}

///|
fn affine_matvec_affine(
  matrix : Array[Array[AffineForm]],
  vector : Array[AffineForm],
  new_symbol_start : Int32,
) -> Result[(Array[AffineForm], Int32), IntervalError] {
  let n = matrix.length()
  if vector.length() != n {
    return Err(DimensionMismatch)
  }
  let zero = match affine_constant_form(0.0, 0) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let result : Array[AffineForm] = Array::make(n, zero)
  let mut next_symbol = new_symbol_start
  for i = 0; i < n; i = i + 1 {
    if matrix[i].length() != n {
      return Err(DimensionMismatch)
    }
    let mut sum = zero
    for j = 0; j < n; j = j + 1 {
      let product = match matrix[i][j].mul(vector[j], next_symbol) {
        Ok(value) => value
        Err(error) => return Err(error)
      }
      next_symbol = next_symbol + 1
      sum = match sum.add(product) {
        Ok(value) => value
        Err(error) => return Err(error)
      }
    }
    result[i] = sum
  }
  Ok((result, next_symbol))
}

///|
fn affine_vector_concrete(
  vector : Array[AffineForm],
) -> Result[IntervalVector, IntervalError] {
  let result : Array[Interval] = Array::make(
    vector.length(),
    Interval::new(0.0, 0.0),
  )
  for i = 0; i < vector.length(); i = i + 1 {
    result[i] = match vector[i].concrete() {
      Ok(value) => value
      Err(error) => return Err(error)
    }
  }
  Ok(IntervalVector::new(result))
}

///|
fn affine_entry(
  interval : Interval,
  symbol_index : Int32,
  pool_size : Int32,
) -> Result[AffineForm, IntervalError] {
  let radius = if interval.lower < interval.upper {
    interval.radius_upper()
  } else {
    0.0
  }
  let coeffs : Array[Float] = Array::make(pool_size, 0.0)
  if symbol_index >= 0 && symbol_index < pool_size {
    coeffs[symbol_index] = radius
  }
  AffineForm::new(interval.midpoint_value(), coeffs)
}

///|
/// Affine twin of `try_krawczyk_operator`.
///
/// Each interval entry of `A` is lifted exactly once and the same lifted forms
/// supply both `A * x0` and `R * A`. Thus the `-R*A*x0` centre contribution and
/// the `-R*A*delta` correction share identical `A` symbols; their coefficient
/// terms merge to `-R*A*X` instead of double-counting independent uses of `A`.
/// `b` and `box` each receive their own component symbols.
///
/// The computation follows
/// `x0 + R(b-Ax0) + (I-RA)(X-x0)`. Intermediate affine vectors are projected
/// through `concrete()` for finite/valid checks, and the final projection is
/// returned as the Krawczyk image used by the interval-Newton criterion.
fn try_krawczyk_operator_affine_inner(
  matrix : Array[Array[Interval]],
  b : IntervalVector,
  inverse_approx : Array[Array[Float]],
  box : IntervalVector,
) -> Result[IntervalVector, IntervalError] {
  match validate_krawczyk_inputs(matrix, b, inverse_approx, box) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  let n = matrix.length()
  let midpoint = match box.midpoint() {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let mut matrix_symbol_count : Int32 = 0
  for i = 0; i < n; i = i + 1 {
    for j = 0; j < n; j = j + 1 {
      if matrix[i][j].lower < matrix[i][j].upper {
        matrix_symbol_count = matrix_symbol_count + 1
      }
    }
  }
  let pool_size = matrix_symbol_count + 2 * n
  let a_forms : Array[Array[AffineForm]] = Array::make(n, [])
  let mut a_symbol : Int32 = 0
  for i = 0; i < n; i = i + 1 {
    let row : Array[AffineForm] = Array::make(
      n,
      match affine_constant_form(0.0, pool_size) {
        Ok(value) => value
        Err(error) => return Err(error)
      },
    )
    for j = 0; j < n; j = j + 1 {
      let entry = if matrix[i][j].lower < matrix[i][j].upper {
        let symbol = a_symbol
        a_symbol = a_symbol + 1
        match affine_entry(matrix[i][j], symbol, pool_size) {
          Ok(value) => value
          Err(error) => return Err(error)
        }
      } else {
        match affine_entry(matrix[i][j], -1, pool_size) {
          Ok(value) => value
          Err(error) => return Err(error)
        }
      }
      row[j] = entry
    }
    a_forms[i] = row
  }
  let b_forms : Array[AffineForm] = Array::make(
    n,
    match affine_constant_form(0.0, pool_size) {
      Ok(value) => value
      Err(error) => return Err(error)
    },
  )
  for i = 0; i < n; i = i + 1 {
    b_forms[i] = match
      affine_entry(b.values[i], matrix_symbol_count + i, pool_size) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
  }
  let box_forms : Array[AffineForm] = Array::make(
    n,
    match affine_constant_form(0.0, pool_size) {
      Ok(value) => value
      Err(error) => return Err(error)
    },
  )
  for i = 0; i < n; i = i + 1 {
    box_forms[i] = match
      affine_entry(box.values[i], matrix_symbol_count + n + i, pool_size) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
  }
  let ax0 = match affine_matvec_point(a_forms, midpoint) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let _ = match affine_vector_concrete(ax0) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let residual = match affine_vector_sub_forms(b_forms, ax0) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let _ = match affine_vector_concrete(residual) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let r_residual = match affine_matvec_real(inverse_approx, residual) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let center = match affine_vector_add_points(midpoint, r_residual) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let _ = match affine_vector_concrete(center) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let ra = match affine_matrix_real_mul(inverse_approx, a_forms) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let identity : Array[Array[AffineForm]] = Array::make(n, [])
  for i = 0; i < n; i = i + 1 {
    let row : Array[AffineForm] = Array::make(
      n,
      match affine_constant_form(0.0, pool_size) {
        Ok(value) => value
        Err(error) => return Err(error)
      },
    )
    row[i] = match affine_constant_form(1.0, pool_size) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
    identity[i] = row
  }
  let m : Array[Array[AffineForm]] = Array::make(n, [])
  for i = 0; i < n; i = i + 1 {
    let row : Array[AffineForm] = Array::make(
      n,
      match affine_constant_form(0.0, pool_size) {
        Ok(value) => value
        Err(error) => return Err(error)
      },
    )
    for j = 0; j < n; j = j + 1 {
      row[j] = match identity[i][j].sub(ra[i][j]) {
        Ok(value) => value
        Err(error) => return Err(error)
      }
    }
    m[i] = row
  }
  let delta = match affine_vector_sub_points(box_forms, midpoint) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let _ = match affine_vector_concrete(delta) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let correction_result = match affine_matvec_affine(m, delta, pool_size) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let correction = correction_result.0
  let _ = match affine_vector_concrete(correction) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let image = match affine_vector_add_forms(center, correction) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  affine_vector_concrete(image)
}

///|
/// Affine Krawczyk image with a conservative naive fallback.
///
/// A valid input whose affine intermediate cannot be concretized safely falls
/// back to the naive interval operator rather than turning a numerical
/// overestimate into a verification failure. Invalid inputs still fail through
/// the naive path with their original error.
pub fn try_krawczyk_operator_affine(
  matrix : Array[Array[Interval]],
  b : IntervalVector,
  inverse_approx : Array[Array[Float]],
  box : IntervalVector,
) -> Result[IntervalVector, IntervalError] {
  match try_krawczyk_operator_affine_inner(matrix, b, inverse_approx, box) {
    Ok(value) => Ok(value)
    Err(_) => try_krawczyk_operator(matrix, b, inverse_approx, box)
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
/// Internal Krawczyk re-entry point that also returns the strict-inclusion
/// pre-image `X` satisfying `K(X) subset int(X)`. Certificate issuance uses
/// that box as the enclosure witness; the public result remains unchanged.
fn interval_newton_with_proof(
  matrix : Array[Array[Interval]],
  b : IntervalVector,
  inverse_approx : Array[Array[Float]],
  initial_box : IntervalVector,
  max_iter : Int32,
  tol : Float,
  backend : KrawczykBackend,
) -> IntervalNewtonOutcome {
  if max_iter <= 0 || !is_finite_float(tol) || tol < 0.0 {
    return { result: NotVerifiable, proof_box: Option::None, }
  }
  match validate_krawczyk_inputs(matrix, b, inverse_approx, initial_box) {
    Err(_) => return { result: NotVerifiable, proof_box: Option::None, }
    Ok(_) => ()
  }
  let mut current = initial_box
  for _iter = 0; _iter < max_iter; _iter = _iter + 1 {
    let image = match
      try_krawczyk_operator_with_backend(
        matrix, b, inverse_approx, current, backend,
      ) {
      Ok(value) => value
      Err(_) => return { result: NotVerifiable, proof_box: Option::None, }
    }
    let next = match intersect_interval_vectors(current, image) {
      Ok(None) =>
        return {
          result: ProvenContradiction,
          proof_box: Option::Some(current),
        }
      Ok(Some(value)) => value
      Err(_) => return { result: NotVerifiable, proof_box: Option::None, }
    }
    if !radii_not_larger(next, current) {
      return { result: NotVerifiable, proof_box: Option::None, }
    }
    if vector_is_strictly_inside(image, current) {
      return { result: ProvenBounded(next), proof_box: Option::Some(current), }
    }
    if all_radii_below(next, tol) {
      return { result: NotVerifiable, proof_box: Option::None, }
    }
    current = next
  }
  { result: NotVerifiable, proof_box: Option::None, }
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
  krawczyk_backend? : KrawczykBackend,
) -> VerificationResult {
  let backend = match krawczyk_backend {
    Some(value) => value
    Option::None => default_krawczyk_backend
  }
  interval_newton_with_proof(
    matrix, b, inverse_approx, initial_box, max_iter, tol, backend,
  ).result
}
