///|
/// Default condition-number threshold used by `estimate_condition_number`.
///
/// A value of `1.0e6` is a common heuristic boundary: beyond it, dense
/// single-precision workflows can lose most of their useful digits, so a
/// small residual alone is weak evidence for an accurate solution. It is a
/// policy threshold, not a theorem about every matrix.
pub let default_condition_threshold : Float = 1.0e6

///|
/// Relative change at which the power iteration is considered converged.
pub let condition_power_tolerance : Float = 1.0e-6

///|
/// Maximum number of power iterations for each eigenvalue estimate.
pub let condition_max_iterations : Int32 = 200

///|
/// Maximum number of iterations for the first, unshifted inverse stage.
pub let condition_first_stage_iterations : Int32 = 50

///|
/// Shifts whose reciprocal eigenvalue gap exceeds this boundary are rejected.
pub let condition_shift_condition_limit : Double = 1.0e8

///|
/// Fraction of the rough smallest eigenvalue kept as the shifted spectral gap.
let condition_shift_ratio : Double = 0.8

///|
/// Relative numerical floor used when estimating the shifted condition number.
let condition_shift_gap_floor_scale : Double = 1.0e-9

///|
/// Number of deterministic starts used for the smallest-eigenvalue estimate.
pub let condition_restarts : Int32 = 3

///|
/// Relative tolerance used when checking that a matrix is symmetric.
pub let condition_symmetry_tolerance : Float = 1.0e-6

///|
/// Lightweight estimate of the spectral condition number of a symmetric
/// positive-definite matrix.
///
/// `estimable` is false when the input is empty, ragged, non-square,
/// non-finite, non-symmetric, or when inverse iteration breaks down. In that
/// case `kappa` is positive infinity and the other numeric fields are best
/// effort diagnostics. `iterations` counts the total power and two-stage
/// inverse iterations. `converged` reports convergence of every restart and
/// stage, `sigma_used` records the second-stage shift, `residual` is the
/// final eigenpair residual, and `spread` is the max/min ratio of the refined
/// estimates.
///
/// κ̂_lower × 相对残差 是真实误差**下界**的估计，不是上界。
/// 真实误差可能显著大于此值。**本路径不提供误差上界保证**，
/// 仅用于 Rejected 判定。
pub struct ConditionEstimate {
  kappa : Float
  is_well_conditioned : Bool
  estimable : Bool
  lambda_max : Float
  lambda_min : Float
  iterations : Int32
  converged : Bool
  sigma_used : Double
  residual : Double
  spread : Double
}

///|
pub fn ConditionEstimate::new(
  kappa : Float,
  is_well_conditioned : Bool,
  estimable : Bool,
  lambda_max : Float,
  lambda_min : Float,
  iterations : Int32,
  converged : Bool,
  sigma_used : Double,
  residual : Double,
  spread : Double,
) -> ConditionEstimate {
  {
    kappa,
    is_well_conditioned,
    estimable,
    lambda_max,
    lambda_min,
    iterations,
    converged,
    sigma_used,
    residual,
    spread,
  }
}

///|
priv struct InverseIterationResult {
  lambda : Float
  residual : Float
  iterations : Int32
  converged : Bool
}

///|
fn dot(left : Array[Float], right : Array[Float]) -> Float {
  let mut total : Float = 0.0
  for i = 0; i < left.length(); i = i + 1 {
    total = total + left[i] * right[i]
  }
  total
}

///|
fn matvec(matrix : Array[Array[Float]], vector : Array[Float]) -> Array[Float] {
  let n = matrix.length()
  let product : Array[Float] = Array::make(n, 0.0)
  for i = 0; i < n; i = i + 1 {
    let row = matrix[i]
    let mut total : Float = 0.0
    for j = 0; j < n; j = j + 1 {
      total = total + row[j] * vector[j]
    }
    product[i] = total
  }
  product
}

///|
fn all_finite(values : Array[Float]) -> Bool {
  for value in values {
    if !is_finite(value) {
      return false
    }
  }
  true
}

///|
fn initial_component(index : Int32, restart : Int32) -> Float {
  match (index + restart * 3) % 8 {
    0 => 1.0
    1 => -0.75
    2 => 0.5
    3 => 1.25
    4 => -1.0
    5 => 0.25
    6 => 0.75
    _ => -0.5
  }
}

///|
fn initial_vector(n : Int32, restart : Int32) -> Array[Float] {
  let vector : Array[Float] = Array::make(n, 0.0)
  for i = 0; i < n; i = i + 1 {
    vector[i] = initial_component(i, restart)
  }
  let norm = stable_norm(vector)
  if norm > 0.0 {
    for i = 0; i < n; i = i + 1 {
      vector[i] = vector[i] / norm
    }
  }
  vector
}

///|
fn power_iteration(
  matrix : Array[Array[Float]],
  n : Int32,
  max_iterations : Int32,
  tolerance : Float,
) -> (Float, Int32, Bool) {
  let vector = initial_vector(n, 0)
  let mut lambda : Float = 0.0
  let mut iterations : Int32 = 0
  for iteration = 0; iteration < max_iterations; iteration = iteration + 1 {
    let product = matvec(matrix, vector)
    if !all_finite(product) {
      return (lambda, iterations, false)
    }
    let norm = stable_norm(product)
    if !is_finite(norm) || norm <= 1.0e-30 {
      return (lambda, iterations, false)
    }
    let next_lambda = dot(vector, product)
    if !is_finite(next_lambda) {
      return (lambda, iterations, false)
    }
    for i = 0; i < n; i = i + 1 {
      vector[i] = product[i] / norm
    }
    iterations = iteration + 1
    let scale = Float::max(1.0, Float::abs(next_lambda))
    if Float::abs(next_lambda - lambda) <= tolerance * scale {
      return (next_lambda, iterations, true)
    }
    lambda = next_lambda
  }
  (lambda, iterations, false)
}

///|
fn stable_norm_double(values : Array[Double]) -> Double {
  let mut scale : Double = 0.0
  let mut sum_squares : Double = 1.0
  for value in values {
    let magnitude = Double::abs(value)
    if magnitude != 0.0 {
      if scale < magnitude {
        let ratio = scale / magnitude
        sum_squares = 1.0 + sum_squares * ratio * ratio
        scale = magnitude
      } else {
        let ratio = magnitude / scale
        sum_squares = sum_squares + ratio * ratio
      }
    }
  }
  if scale == 0.0 {
    0.0
  } else {
    scale * Double::sqrt(sum_squares)
  }
}

///|
fn solve_shifted_system(
  matrix : Array[Array[Float]],
  shift : Double,
  rhs : Array[Float],
) -> Array[Double]? {
  let n = matrix.length()
  let coefficients : Array[Array[Double]] = Array::make(n, [])
  let values : Array[Double] = Array::make(n, 0.0)
  for i = 0; i < n; i = i + 1 {
    coefficients[i] = Array::make(n, 0.0)
    for j = 0; j < n; j = j + 1 {
      coefficients[i][j] = matrix[i][j].to_double()
    }
    coefficients[i][i] = coefficients[i][i] - shift
    values[i] = rhs[i].to_double()
  }
  for column = 0; column < n; column = column + 1 {
    let mut pivot_row = column
    let mut pivot_size = Double::abs(coefficients[column][column])
    for row = column + 1; row < n; row = row + 1 {
      let size = Double::abs(coefficients[row][column])
      if size > pivot_size {
        pivot_size = size
        pivot_row = row
      }
    }
    if !is_finite_double(pivot_size) || pivot_size <= 1.0e-300 {
      return None
    }
    if pivot_row != column {
      let row_tmp = coefficients[column]
      coefficients[column] = coefficients[pivot_row]
      coefficients[pivot_row] = row_tmp
      let value_tmp = values[column]
      values[column] = values[pivot_row]
      values[pivot_row] = value_tmp
    }
    let pivot = coefficients[column][column]
    for row = column + 1; row < n; row = row + 1 {
      let factor = coefficients[row][column] / pivot
      if factor != 0.0 {
        for j = column; j < n; j = j + 1 {
          coefficients[row][j] = coefficients[row][j] -
            factor * coefficients[column][j]
        }
        values[row] = values[row] - factor * values[column]
      }
    }
  }
  let solution : Array[Double] = Array::make(n, 0.0)
  for reverse = 0; reverse < n; reverse = reverse + 1 {
    let row = n - 1 - reverse
    let mut total = values[row]
    for j = row + 1; j < n; j = j + 1 {
      total = total - coefficients[row][j] * solution[j]
    }
    let pivot = coefficients[row][row]
    if !is_finite_double(pivot) || Double::abs(pivot) <= 1.0e-300 {
      return None
    }
    solution[row] = total / pivot
  }
  for value in solution {
    if !is_finite_double(value) {
      return None
    }
  }
  Some(solution)
}

///|
fn inverse_iteration(
  matrix : Array[Array[Float]],
  n : Int32,
  shift : Double,
  max_iterations : Int32,
  tolerance : Float,
  restart : Int32,
) -> InverseIterationResult {
  let vector = initial_vector(n, restart)
  let mut lambda : Float = 0.0
  let mut residual : Float = positive_infinity()
  let mut iterations : Int32 = 0
  for iteration = 0; iteration < max_iterations; iteration = iteration + 1 {
    let solution = match solve_shifted_system(matrix, shift, vector) {
      Some(values) => values
      None => return { lambda, residual, iterations, converged: false, }
    }
    let norm = stable_norm_double(solution)
    if !is_finite_double(norm) || norm <= 1.0e-300 {
      return { lambda, residual, iterations, converged: false, }
    }
    for i = 0; i < n; i = i + 1 {
      let normalized = solution[i] / norm
      if !is_finite_double(normalized) {
        return { lambda, residual, iterations, converged: false, }
      }
      vector[i] = Float::from_double(normalized)
    }
    let (next_lambda, next_residual) = rayleigh_eigenpair(matrix, vector)
    if !is_finite(next_lambda) || !is_finite(next_residual) {
      return { lambda, residual, iterations, converged: false, }
    }
    iterations = iteration + 1
    residual = next_residual
    let scale = Float::max(1.0, Float::abs(next_lambda))
    if iteration > 0 && Float::abs(next_lambda - lambda) <= tolerance * scale {
      return { lambda: next_lambda, residual, iterations, converged: true, }
    }
    lambda = next_lambda
  }
  { lambda, residual, iterations, converged: false, }
}

///|
fn rayleigh_eigenpair(
  matrix : Array[Array[Float]],
  vector : Array[Float],
) -> (Float, Float) {
  let product = matvec(matrix, vector)
  if !all_finite(product) {
    return (positive_infinity(), positive_infinity())
  }
  let lambda = dot(vector, product)
  if !is_finite(lambda) {
    return (positive_infinity(), positive_infinity())
  }
  let residual_vector : Array[Float] = Array::make(vector.length(), 0.0)
  for i = 0; i < vector.length(); i = i + 1 {
    residual_vector[i] = product[i] - lambda * vector[i]
  }
  let vector_norm = stable_norm(vector)
  let residual_norm = stable_norm(residual_vector)
  if !is_finite(vector_norm) ||
    !is_finite(residual_norm) ||
    vector_norm <= 1.0e-30 {
    return (lambda, positive_infinity())
  }
  (lambda, residual_norm / vector_norm)
}

///|
fn matrix_shape_is_valid(matrix : Array[Array[Float]]) -> Bool {
  let n = matrix.length()
  if n == 0 {
    return false
  }
  for i = 0; i < n; i = i + 1 {
    if matrix[i].length() != n {
      return false
    }
  }
  true
}

///|
fn matrix_is_finite(matrix : Array[Array[Float]]) -> Bool {
  for row in matrix {
    for value in row {
      if !is_finite(value) {
        return false
      }
    }
  }
  true
}

///|
fn matrix_is_symmetric(matrix : Array[Array[Float]]) -> Bool {
  if !matrix_shape_is_valid(matrix) {
    return false
  }
  let n = matrix.length()
  for i = 0; i < n; i = i + 1 {
    for j = 0; j < n; j = j + 1 {
      let left = matrix[i][j]
      let right = matrix[j][i]
      if !is_finite(left) || !is_finite(right) {
        return false
      }
      let scale = Float::max(
        1.0,
        Float::max(Float::abs(left), Float::abs(right)),
      )
      if Float::abs(left - right) > condition_symmetry_tolerance * scale {
        return false
      }
    }
  }
  true
}

///|
fn condition_input_is_valid(matrix : Array[Array[Float]]) -> Bool {
  matrix_shape_is_valid(matrix) && matrix_is_finite(matrix)
}

///|
fn unestimable_condition(iterations : Int32) -> ConditionEstimate {
  ConditionEstimate::new(
    positive_infinity(),
    false,
    false,
    0.0,
    0.0,
    iterations,
    false,
    0.0,
    positive_infinity().to_double(),
    1.0,
  )
}

///|
/// Estimate the spectral condition number with power and inverse iteration.
///
/// The largest eigenvalue is estimated on `A` with power iteration. For the
/// smallest eigenvalue, each deterministic start runs an unshifted inverse
/// stage followed by a shift near the rough estimate. The shifted dense solve
/// is guarded by an approximate condition check; a shift that is too close to
/// an eigenvalue is reported as non-converged. Non-symmetric, non-square,
/// empty, or non-finite matrices return `estimable = false` instead of
/// panicking.
///
/// κ̂_lower × 相对残差 是真实误差**下界**的估计，不是上界。
/// 真实误差可能显著大于此值。**本路径不提供误差上界保证**，
/// 仅用于 Rejected 判定。
pub fn estimate_condition_number_with_threshold(
  matrix : Array[Array[Float]],
  threshold : Float,
) -> ConditionEstimate {
  let safe_threshold = if is_finite(threshold) && threshold > 0.0 {
    threshold
  } else {
    default_condition_threshold
  }
  if !condition_input_is_valid(matrix) || !matrix_is_symmetric(matrix) {
    return unestimable_condition(0)
  }
  let n = matrix.length()
  let (lambda_max, max_iterations, max_ok) = power_iteration(
    matrix, n, condition_max_iterations, condition_power_tolerance,
  )
  if !max_ok || !is_finite(lambda_max) || lambda_max <= 0.0 {
    return ConditionEstimate::new(
      positive_infinity(),
      false,
      false,
      lambda_max,
      0.0,
      max_iterations,
      false,
      0.0,
      positive_infinity().to_double(),
      1.0,
    )
  }
  let mut min_iterations : Int32 = 0
  let mut valid_restarts : Int32 = 0
  let mut all_converged = true
  let mut best_lambda_min = positive_infinity()
  let mut best_residual = positive_infinity()
  let mut best_sigma : Double = 0.0
  let mut refined_restarts : Int32 = 0
  let mut best_refined_lambda = positive_infinity()
  let mut best_refined_residual = positive_infinity()
  let mut best_refined_sigma : Double = 0.0
  let mut lowest_lambda_min = positive_infinity()
  let mut highest_lambda_min : Float = 0.0
  for restart = 0; restart < condition_restarts; restart = restart + 1 {
    let first_stage = inverse_iteration(
      matrix, n, 0.0, condition_first_stage_iterations, condition_power_tolerance,
      restart,
    )
    min_iterations = min_iterations + first_stage.iterations
    let mut selected_lambda = first_stage.lambda
    let mut selected_residual = first_stage.residual
    let mut selected_sigma : Double = 0.0
    let mut refined = false
    let mut restart_converged = first_stage.converged
    if !first_stage.converged ||
      !is_finite(first_stage.lambda) ||
      first_stage.lambda <= 0.0 {
      all_converged = false
    } else {
      selected_sigma = first_stage.lambda.to_double() * condition_shift_ratio
      let gap = Double::abs(first_stage.lambda.to_double() - selected_sigma)
      let floor = lambda_max.to_double() * condition_shift_gap_floor_scale
      let guarded_gap = if gap <= 0.0 { 0.0 } else { Double::max(gap, floor) }
      let shifted_kappa = if guarded_gap <= 0.0 {
        1.0e300
      } else {
        1.0 / guarded_gap
      }
      if shifted_kappa > condition_shift_condition_limit {
        restart_converged = false
        all_converged = false
      } else {
        let second_stage = inverse_iteration(
          matrix, n, selected_sigma, condition_max_iterations, condition_power_tolerance,
          restart,
        )
        min_iterations = min_iterations + second_stage.iterations
        selected_lambda = second_stage.lambda
        selected_residual = second_stage.residual
        refined = true
        if !second_stage.converged {
          restart_converged = false
          all_converged = false
        }
      }
    }
    if !is_finite(selected_lambda) ||
      !is_finite(selected_residual) ||
      selected_lambda <= 0.0 {
      all_converged = false
      continue
    }
    valid_restarts = valid_restarts + 1
    if selected_lambda < best_lambda_min {
      best_lambda_min = selected_lambda
      best_residual = selected_residual
      best_sigma = selected_sigma
    }
    if refined {
      refined_restarts = refined_restarts + 1
      if selected_lambda < best_refined_lambda {
        best_refined_lambda = selected_lambda
        best_refined_residual = selected_residual
        best_refined_sigma = selected_sigma
      }
    }
    if selected_lambda < lowest_lambda_min {
      lowest_lambda_min = selected_lambda
    }
    if selected_lambda > highest_lambda_min {
      highest_lambda_min = selected_lambda
    }
    if !restart_converged {
      all_converged = false
    }
  }
  let iterations = max_iterations + min_iterations
  let spread : Float = if valid_restarts == 0 || lowest_lambda_min <= 0.0 {
    1.0
  } else {
    Float::max(1.0, highest_lambda_min / lowest_lambda_min)
  }
  if refined_restarts > 0 {
    best_lambda_min = best_refined_lambda
    best_residual = best_refined_residual
    best_sigma = best_refined_sigma
  }
  if !all_converged ||
    valid_restarts != condition_restarts ||
    refined_restarts != condition_restarts {
    return ConditionEstimate::new(
      positive_infinity(),
      false,
      false,
      lambda_max,
      if is_finite(best_lambda_min) {
        best_lambda_min
      } else {
        0.0
      },
      iterations,
      false,
      best_sigma,
      if is_finite(best_residual) {
        best_residual.to_double()
      } else {
        positive_infinity().to_double()
      },
      spread.to_double(),
    )
  }
  let lambda_min = best_lambda_min
  if lambda_min <= 0.0 {
    return ConditionEstimate::new(
      positive_infinity(),
      false,
      true,
      lambda_max,
      lambda_min,
      iterations,
      true,
      best_sigma,
      best_residual.to_double(),
      spread.to_double(),
    )
  }
  let kappa = lambda_max / lambda_min
  if !is_finite(kappa) {
    return ConditionEstimate::new(
      positive_infinity(),
      false,
      true,
      lambda_max,
      lambda_min,
      iterations,
      true,
      best_sigma,
      best_residual.to_double(),
      spread.to_double(),
    )
  }
  ConditionEstimate::new(
    kappa,
    kappa <= safe_threshold,
    true,
    lambda_max,
    lambda_min,
    iterations,
    true,
    best_sigma,
    best_residual.to_double(),
    spread.to_double(),
  )
}

///|
/// Estimate the spectral condition number using the default threshold.
///
/// The returned `kappa` is a lower estimate. κ̂_lower × 相对残差 does not
/// provide an error upper bound; use `gershgorin_bound` for the strict upper
/// path.
pub fn estimate_condition_number(
  matrix : Array[Array[Float]],
) -> ConditionEstimate {
  estimate_condition_number_with_threshold(matrix, default_condition_threshold)
}

///|
/// A conservative condition-number bound derived from Gershgorin disks.
///
/// `lambda_max_upper` is the largest right endpoint of any row disk, and
/// `lambda_min_lower` is the smallest left endpoint. `kappa_upper` is present
/// only when every disk lies strictly to the right of zero. In that case,
/// `kappa_upper * relative_residual` is a strict upper bound on the relative
/// error, although the bound may be loose.
pub struct GershgorinBound {
  lambda_max_upper : Double
  lambda_min_lower : Double
  kappa_upper : Double?
  is_diagonally_dominant : Bool
}

///|
/// Bound the eigenvalues and condition number of a dense matrix with the
/// Gershgorin circle theorem.
///
/// 基于 Gershgorin 圆盘定理（每个特征值落在以对角元 a_ii 为心、行非对角元
/// 绝对值和 R_i 为半径的圆盘内），有严格数学证明，不存在遗漏特征方向的问题；
/// 代价是上界可能非常松，仅在对角占优较好时有实用价值。
///
/// κ̂_G × 相对残差 是真实误差的**严格上界**（基于 Gershgorin 圆盘定理，
/// 有严格证明）。但该上界可能非常松，仅在对角占优较好时有实用价值。
///
/// For each row, `R_i` is the sum of the absolute off-diagonal entries,
/// `lambda_max_upper = max_i(a_ii + R_i)`, and
/// `lambda_min_lower = min_i(a_ii - R_i)`. The matrix is considered
/// diagonally dominant for this bound when `lambda_min_lower > 0.0`; only then
/// is `kappa_upper` the ratio `lambda_max_upper / lambda_min_lower` supplied.
///
/// The implementation makes one pass over the stored entries and performs no
/// iterative solve or matrix-vector product. Empty, ragged, non-square, or
/// non-finite inputs return an unavailable bound instead of panicking.
pub fn gershgorin_bound(matrix : Array[Array[Float]]) -> GershgorinBound {
  let n = matrix.length()
  if n == 0 {
    return {
      lambda_max_upper: 0.0,
      lambda_min_lower: 0.0,
      kappa_upper: None,
      is_diagonally_dominant: false,
    }
  }
  let mut lambda_max_upper : Double = 0.0
  let mut lambda_min_lower : Double = 0.0
  for i = 0; i < n; i = i + 1 {
    let row = matrix[i]
    if row.length() != n {
      return {
        lambda_max_upper: 0.0,
        lambda_min_lower: 0.0,
        kappa_upper: None,
        is_diagonally_dominant: false,
      }
    }
    let diagonal = row[i]
    if !is_finite(diagonal) {
      return {
        lambda_max_upper: 0.0,
        lambda_min_lower: 0.0,
        kappa_upper: None,
        is_diagonally_dominant: false,
      }
    }
    let mut radius : Double = 0.0
    for j = 0; j < n; j = j + 1 {
      if j != i {
        let value = row[j]
        if !is_finite(value) {
          return {
            lambda_max_upper: 0.0,
            lambda_min_lower: 0.0,
            kappa_upper: None,
            is_diagonally_dominant: false,
          }
        }
        radius = radius + Double::abs(value.to_double())
      }
    }
    let center = diagonal.to_double()
    let upper = center + radius
    let lower = center - radius
    if i == 0 || upper > lambda_max_upper {
      lambda_max_upper = upper
    }
    if i == 0 || lower < lambda_min_lower {
      lambda_min_lower = lower
    }
  }
  let is_diagonally_dominant = lambda_min_lower > 0.0
  let kappa_upper = if is_diagonally_dominant {
    Some(lambda_max_upper / lambda_min_lower)
  } else {
    None
  }
  { lambda_max_upper, lambda_min_lower, kappa_upper, is_diagonally_dominant, }
}
