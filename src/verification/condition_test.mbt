///|
test "gershgorin bound is tight for a diagonally dominant matrix" {
  let matrix : Array[Array[Float]] = [[4.0, 1.0], [1.0, 3.0]]
  let bound = @verification.gershgorin_bound(matrix)
  assert_true(bound.is_diagonally_dominant)
  assert_true(bound.lambda_max_upper == 5.0)
  assert_true(bound.lambda_min_lower == 2.0)
  match bound.kappa_upper {
    Some(kappa) => assert_true(kappa == 2.5)
    None => abort("expected a finite Gershgorin condition-number upper bound")
  }
}

///|
test "gershgorin bound withholds kappa when a disk reaches zero" {
  let matrix : Array[Array[Float]] = [[1.0, 2.0], [0.0, 1.0]]
  let bound = @verification.gershgorin_bound(matrix)
  assert_false(bound.is_diagonally_dominant)
  assert_true(bound.lambda_max_upper == 3.0)
  assert_true(bound.lambda_min_lower == -1.0)
  match bound.kappa_upper {
    Some(_) => abort("a non-dominant matrix must not expose a kappa bound")
    None => ()
  }
}

///|
test "gershgorin_upper_bound_valid" {
  let matrix : Array[Array[Float]] = [
    [10.0, 0.5, 0.0],
    [0.5, 5.0, 0.0],
    [0.0, 0.0, 2.0],
  ]
  let bound = @verification.gershgorin_bound(matrix)
  let true_lambda_max : Float = 7.5 + Float::sqrt(6.5)
  let true_kappa : Float = true_lambda_max / 2.0
  match bound.kappa_upper {
    Some(kappa) => assert_true(kappa >= true_kappa.to_double())
    None => abort("expected a Gershgorin condition-number upper bound")
  }
}

///|
test "gershgorin_diagonal_dominance_detection" {
  let matrix : Array[Array[Float]] = [[1.0, 2.0], [0.0, 1.0]]
  let bound = @verification.gershgorin_bound(matrix)
  assert_eq(bound.is_diagonally_dominant, false)
  match bound.kappa_upper {
    Some(_) => abort("a non-dominant matrix must not expose a kappa bound")
    None => ()
  }
}

///|
test "neumann bound certifies the exact diagonal inverse" {
  let matrix : Array[Array[Float]] = [[2.0, 0.0], [0.0, 4.0]]
  let inverse_approx : Array[Array[Float]] = [[0.5, 0.0], [0.0, 0.25]]
  match @verification.compute_kappa_upper(matrix, inverse_approx) {
    Some(kappa) => assert_true(kappa >= 2.0 && kappa < 2.01)
    None => abort("expected a finite Neumann condition-number bound")
  }
}

///|
test "neumann bound withholds kappa when the contraction is not strict" {
  let matrix : Array[Array[Float]] = [[1.0, 0.0], [0.0, 1.0]]
  let zero_inverse : Array[Array[Float]] = [[0.0, 0.0], [0.0, 0.0]]
  match @verification.compute_kappa_upper(matrix, zero_inverse) {
    Some(_) => abort("||I - A R|| >= 1 must not produce a bound")
    None => ()
  }
}

///|
test "neumann bound remains conservative away from the exact inverse" {
  let matrix : Array[Array[Float]] = [[1.0, 0.0], [0.0, 1.0]]
  let inverse_approx : Array[Array[Float]] = [[0.5, 0.0], [0.0, 0.5]]
  match @verification.compute_kappa_upper(matrix, inverse_approx) {
    Some(kappa) => assert_true(kappa >= 1.0 && kappa < 1.01)
    None => abort("||I - A R|| = 0.5 must produce a bound")
  }
}

///|
test "neumann residual bound is a safe rejection quantity" {
  let matrix : Array[Array[Float]] = [[2.0]]
  let b : Array[Float] = [4.0]
  let x_hat : Array[Float] = [2.1]
  let inverse_approx : Array[Array[Float]] = [[0.5]]
  let kappa_upper = match
    @verification.compute_kappa_upper(matrix, inverse_approx) {
    Some(value) => value
    None => abort("expected a finite Neumann condition-number bound")
  }
  let bound = @verification.strict_residual_bound(
    matrix, b, x_hat, inverse_approx, kappa_upper,
  )
  assert_true(bound > 0.049)
  assert_true(bound <= 0.05)
  let true_relative_error = Float::abs(2.1 - 2.0) / 2.0
  assert_true(bound <= true_relative_error)
}

///|
test "neumann error upper bound encloses the true relative error" {
  let matrix : Array[Array[Float]] = [[2.0]]
  let b : Array[Float] = [4.0]
  let x_hat : Array[Float] = [2.1]
  let inverse_approx : Array[Array[Float]] = [[0.5]]
  let kappa_upper = match
    @verification.compute_kappa_upper(matrix, inverse_approx) {
    Some(value) => value
    None => abort("expected a finite Neumann condition-number bound")
  }
  let bound = @verification.strict_error_upper_bound(
    matrix, b, x_hat, inverse_approx, kappa_upper,
  )
  let true_relative_error = Float::abs(2.1 - 2.0) / 2.0
  assert_true(bound >= true_relative_error)
  assert_true(bound < 0.051)
}

///|
test "neumann error upper bound is zero for an exact scalar solve" {
  let matrix : Array[Array[Float]] = [[2.0]]
  let b : Array[Float] = [4.0]
  let x_hat : Array[Float] = [2.0]
  let inverse_approx : Array[Array[Float]] = [[0.5]]
  let kappa_upper = match
    @verification.compute_kappa_upper(matrix, inverse_approx) {
    Some(value) => value
    None => abort("expected a finite Neumann condition-number bound")
  }
  let bound = @verification.strict_error_upper_bound(
    matrix, b, x_hat, inverse_approx, kappa_upper,
  )
  assert_true(bound >= 0.0)
  assert_true(bound < 1.0e-6)
}
