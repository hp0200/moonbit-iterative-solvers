///|
fn close_enough(left : Float, right : Float, tolerance : Float) -> Bool {
  Float::abs(left - right) <= tolerance
}

///|
test "credible verdict for a well-conditioned SPD system" {
  let matrix : Array[Array[Float]] = [[4.0, 1.0], [1.0, 3.0]]
  let b : Array[Float] = [6.0, 7.0]
  let x : Array[Float] = [1.000001, 2.000001]
  let report = @verification.verify_solution_with_credibility(matrix, b, x)
  assert_true(@verification.CredibilityVerdict::is_credible(report.verdict))
  assert_true(report.relative_residual <= @verification.verification_tolerance)
  assert_true(report.condition_estimate.estimable)
  assert_true(report.condition_estimate.is_well_conditioned)
  match report.error_upper_bound {
    Some(bound) => assert_true(bound > 0.0 && bound < 1.0e-3)
    None => abort("expected a numeric error upper bound for a credible verdict")
  }
  assert_true(report.reason.contains("well-conditioned"))
  assert_true(report.reason.contains("乐观估计"))
}

///|
test "ill-conditioned exact solve is credible only as an optimistic estimate" {
  let matrix : Array[Array[Float]] = [[1.0, 0.0], [0.0, 1.0e-7]]
  let b : Array[Float] = [1.0, 1.0e-7]
  let x : Array[Float] = [1.0, 1.0]
  let report = @verification.verify_solution_with_credibility(matrix, b, x)
  assert_true(@verification.CredibilityVerdict::is_credible(report.verdict))
  assert_true(report.condition_estimate.estimable)
  assert_true(report.condition_estimate.kappa > 1.0e6)
  assert_false(report.condition_estimate.is_well_conditioned)
  assert_true(report.reason.contains("乐观估计"))
  match report.error_upper_bound {
    Some(bound) => assert_true(bound < 1.0)
    None => abort("a credible verdict must expose the optimistic bound")
  }
}

///|
test "trivial optimistic bound is rejected" {
  let matrix : Array[Array[Float]] = [[1.0, 0.0], [0.0, 1.0e-6]]
  let b : Array[Float] = [1.0, 1.0e-6]
  let x : Array[Float] = [1.0, 6.0]
  let report = @verification.verify_solution_with_credibility(matrix, b, x)
  assert_true(@verification.CredibilityVerdict::is_rejected(report.verdict))
  assert_true(report.relative_residual <= @verification.verification_tolerance)
  match report.error_upper_bound {
    Some(_) => abort("a rejected verdict must not expose an error bound")
    None => ()
  }
  assert_true(report.reason.contains("误差上界"))
}

///|
test "bound above threshold but below one is not verifiable" {
  let matrix : Array[Array[Float]] = [[4.0, 1.0], [1.0, 3.0]]
  let b : Array[Float] = [6.0, 7.0]
  let x : Array[Float] = [1.000001, 2.000001]
  let report = @verification.verify_solution_with_credibility(
    matrix,
    b,
    x,
    condition_threshold=1.0e-9,
  )
  assert_true(
    @verification.CredibilityVerdict::is_not_verifiable(report.verdict),
  )
  assert_true(report.reason.contains("介于阈值和 1 之间"))
  match report.error_upper_bound {
    Some(_) => abort("an unverifiable verdict must not expose an error bound")
    None => ()
  }
}

///|
test "non-converged condition estimate is not verifiable from residual" {
  let matrix : Array[Array[Float]] = [
    [2.0, 0.0, 0.0],
    [0.0, 1.0, 0.0],
    [0.0, 0.0, 1.011],
  ]
  let b : Array[Float] = [2.0, 1.0, 1.011]
  let x : Array[Float] = [1.0, 1.0, 1.0]
  let report = @verification.verify_solution_with_credibility(matrix, b, x)
  assert_true(
    @verification.CredibilityVerdict::is_not_verifiable(report.verdict),
  )
  assert_false(report.condition_estimate.converged)
  assert_true(report.reason.contains("未收敛"))
}

///|
test "non-symmetric matrix is not verifiable from residual" {
  let matrix : Array[Array[Float]] = [[1.0, 2.0], [0.0, 1.0]]
  let b : Array[Float] = [3.0, 1.0]
  let x : Array[Float] = [1.0, 1.0]
  let report = @verification.verify_solution_with_credibility(matrix, b, x)
  assert_false(report.condition_estimate.estimable)
  assert_true(
    @verification.CredibilityVerdict::is_not_verifiable(report.verdict),
  )
  assert_true(report.reason.contains("non-symmetric"))
  assert_true(report.condition_estimate.kappa.is_inf())
}

///|
test "residual above tolerance is rejected" {
  let matrix : Array[Array[Float]] = [[2.0, 0.0], [0.0, 3.0]]
  let b : Array[Float] = [2.0, 3.0]
  let x : Array[Float] = [0.0, 0.0]
  let report = @verification.verify_solution_with_credibility(matrix, b, x)
  assert_true(@verification.CredibilityVerdict::is_rejected(report.verdict))
  assert_true(report.relative_residual > @verification.verification_tolerance)
  assert_false(report.condition_estimate.estimable)
  match report.error_upper_bound {
    Some(_) => abort("a rejected solution must not expose a credibility bound")
    None => ()
  }
}

///|
test "power iteration estimates known diagonal eigenvalues" {
  let matrix : Array[Array[Float]] = [[2.0, 0.0], [0.0, 5.0]]
  let estimate = @verification.estimate_condition_number(matrix)
  assert_true(estimate.estimable)
  assert_true(estimate.converged)
  assert_true(close_enough(estimate.lambda_max, 5.0, 1.0e-2))
  assert_true(close_enough(estimate.lambda_min, 2.0, 1.0e-2))
  assert_true(close_enough(estimate.kappa, 2.5, 1.0e-2))
  assert_true(estimate.iterations > 0)
  assert_true(estimate.is_well_conditioned)
  assert_true(estimate.sigma_used > 0.0)
  assert_true(estimate.sigma_used < estimate.lambda_max.to_double())
  assert_true(estimate.residual >= 0.0 && estimate.residual < 1.0e-3)
  assert_true(estimate.spread >= 1.0 && estimate.spread < 2.0)
}

///|
test "non-converged smallest-eigenvalue estimate exposes diagnostics" {
  let matrix : Array[Array[Float]] = [
    [2.0, 0.0, 0.0],
    [0.0, 1.0, 0.0],
    [0.0, 0.0, 1.011],
  ]
  let estimate = @verification.estimate_condition_number(matrix)
  assert_false(estimate.converged)
  assert_false(estimate.estimable)
  assert_true(estimate.sigma_used == 0.0)
  assert_true(estimate.residual > 0.0)
  assert_true(estimate.spread >= 1.0)
}

///|
test "adaptive shift uses a non-zero shift for a tiny smallest eigenvalue" {
  let matrix : Array[Array[Float]] = [
    [1.0e-15, 0.0, 0.0],
    [0.0, 1.0, 0.0],
    [0.0, 0.0, 2.0],
  ]
  let estimate = @verification.estimate_condition_number(matrix)
  assert_true(estimate.sigma_used > 0.0)
  assert_true(estimate.sigma_used < 1.0e-12)
}

///|
test "pathological adaptive shift is reported as non-converged" {
  let matrix : Array[Array[Float]] = [
    [1.0e-8, 0.0, 0.0],
    [0.0, 1.0, 0.0],
    [0.0, 0.0, 2.0],
  ]
  let estimate = @verification.estimate_condition_number(matrix)
  assert_true(estimate.sigma_used > 0.0)
  assert_false(estimate.converged)
  assert_false(estimate.estimable)
}

///|
test "two-stage inverse iteration converges inside the full budget" {
  let matrix : Array[Array[Float]] = [
    [1.0e-3, 0.0, 0.0],
    [0.0, 1.25e-3, 0.0],
    [0.0, 0.0, 2.0],
  ]
  let estimate = @verification.estimate_condition_number(matrix)
  assert_true(estimate.converged)
  assert_true(estimate.estimable)
  assert_true(close_enough(estimate.lambda_min, 1.0e-3, 1.0e-5))
  assert_true(estimate.iterations < @verification.condition_max_iterations)
}

///|
test "degenerate boundary inputs return a state without panicking" {
  let zero : Array[Array[Float]] = [[0.0, 0.0], [0.0, 0.0]]
  let zero_estimate = @verification.estimate_condition_number(zero)
  assert_false(zero_estimate.estimable)
  assert_false(zero_estimate.converged)
  assert_true(zero_estimate.kappa.is_inf())
  let zero_report = @verification.verify_solution_with_credibility(
    zero,
    [0.0, 0.0],
    [0.0, 0.0],
  )
  assert_true(
    @verification.CredibilityVerdict::is_not_verifiable(zero_report.verdict),
  )

  let scalar : Array[Array[Float]] = [[4.0]]
  let scalar_estimate = @verification.estimate_condition_number(scalar)
  assert_true(scalar_estimate.estimable)
  assert_true(scalar_estimate.converged)
  assert_true(close_enough(scalar_estimate.kappa, 1.0, 1.0e-3))
  assert_true(scalar_estimate.residual < 1.0e-3)
  let scalar_report = @verification.verify_solution_with_credibility(
    scalar,
    [8.0],
    [2.0],
  )
  assert_true(
    @verification.CredibilityVerdict::is_credible(scalar_report.verdict),
  )

  let nan_matrix : Array[Array[Float]] = [
    [Float::reinterpret_from_int(0x7FC00000), 0.0],
    [0.0, 1.0],
  ]
  let nan_estimate = @verification.estimate_condition_number(nan_matrix)
  assert_false(nan_estimate.estimable)
  assert_false(nan_estimate.converged)
  let nan_report = @verification.verify_solution_with_credibility(
    nan_matrix,
    [1.0, 1.0],
    [1.0, 1.0],
  )
  assert_true(
    @verification.CredibilityVerdict::is_not_verifiable(nan_report.verdict),
  )
}
