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
