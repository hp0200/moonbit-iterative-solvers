///|
fn kb_matvec(
  matrix : Array[Array[Float]],
  vector : Array[Float],
) -> Array[Float] {
  let result : Array[Float] = Array::make(matrix.length(), 0.0)
  for i = 0; i < matrix.length(); i = i + 1 {
    let mut value : Float = 0.0
    for j = 0; j < matrix.length(); j = j + 1 {
      value = value + matrix[i][j] * vector[j]
    }
    result[i] = value
  }
  result
}

///|
test "WP-G kappa upper acceptance is certificate-backed" {
  let matrix : Array[Array[Float]] = [[2.0, 0.0], [0.0, 1.0]]
  let inverse : Array[Array[Float]] = [[0.5, 0.0], [0.0, 1.0]]
  let exact : Array[Float] = [1.0, 1.0]
  let rhs = kb_matvec(matrix, exact)
  let candidate : Array[Float] = [1.003, 1.0]
  let tolerance : Float = 1.0e-2
  let report = @verification.verify_solution_with_credibility(
    matrix,
    rhs,
    candidate,
    inverse_approx=inverse,
    tolerance~,
  )
  println(
    "WP-G verdict=\{report.verdict.label()} method=\{report.used_method.label()} cert=\{report.certificate is Some(_)} reason=\{report.reason}",
  )
  assert_true(report.verdict.is_no_contradiction_found())
  assert_true(report.reason.contains("κ-bound"))
  match report.certificate {
    Option::Some(@verification.CredibilityCertificate::Acceptance(value)) => {
      assert_true(
        @verification.verify_certificate(
          @verification.CredibilityCertificate::Acceptance(value),
          matrix,
          rhs,
          candidate,
        ),
      )
      match value.kappa_bound {
        Option::Some(kappa) => {
          println(
            "WP-G kappa_upper=\{kappa.kappa_upper} residual=\{kappa.residual_upper} relative=\{kappa.relative_error_upper} absolute=\{kappa.absolute_error_upper} threshold=\{kappa.threshold}",
          )
          assert_true(kappa.absolute_error_upper <= kappa.threshold)
          assert_true(kappa.kappa_upper >= 1.0)
        }
        Option::None => abort("WP-G expected embedded kappa-bound evidence")
      }
    }
    _ => abort("WP-G expected a candidate acceptance certificate")
  }
  let judgment = @verification.judge(
    matrix,
    rhs,
    candidate,
    tolerance~,
    inverse_approx=inverse,
  )
  match judgment {
    Proven(Enclosure(value)) => {
      assert_eq(value.claim(), @verification.kappa_bound_claim)
      assert_true(value.verify(matrix, rhs, candidate))
    }
    _ => abort("WP-G expected a proof-backed kappa enclosure")
  }
  match report.certificate {
    Option::Some(@verification.CredibilityCertificate::Acceptance(value)) =>
      match value.kappa_bound {
        Option::Some(kappa) => {
          let forged_kappa = @verification.KBoundEnclosureCertificate::new(
            kappa.kappa_upper,
            kappa.residual_upper,
            kappa.rhs_norm_lower,
            kappa.relative_error_upper,
            kappa.candidate_norm,
            kappa.absolute_error_upper,
            kappa.threshold,
            kappa.summary + "|forged",
          )
          let forged = @verification.AcceptanceCertificate::new(
            value.matrix,
            value.rhs,
            value.candidate,
            value.inverse_approx,
            value.box,
            value.endpoint_error_upper,
            value.threshold,
            value.backend,
            value.summary,
            certified_box=value.certified_box,
            kappa_bound=forged_kappa,
          )
          assert_false(
            @verification.verify_certificate(
              @verification.CredibilityCertificate::Acceptance(forged),
              matrix,
              rhs,
              candidate,
            ),
          )
        }
        Option::None => abort("WP-G missing kappa evidence for forgery check")
      }
    _ => abort("WP-G missing acceptance certificate for forgery check")
  }
}
