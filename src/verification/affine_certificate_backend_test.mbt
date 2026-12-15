// Affine hull-safe certificate evidence (Issue #14, form B).
// Fixed corpus, no RNG: A = diag(d1, d2), exact solution [1, 1], exact inverse,
// start box [0.5, 1.5]^2, tolerance 1.0e-4.

///|
fn acb_matvec(matrix : Array[Array[Float]], x : Array[Float]) -> Array[Float] {
  let n = matrix.length()
  let result : Array[Float] = Array::make(n, 0.0)
  for i = 0; i < n; i = i + 1 {
    let mut value : Float = 0.0
    for j = 0; j < n; j = j + 1 {
      value = value + matrix[i][j] * x[j]
    }
    result[i] = value
  }
  result
}

///|
fn acb_interval_matrix(
  matrix : Array[Array[Float]],
) -> Array[Array[@verification.Interval]] {
  let n = matrix.length()
  let rows : Array[Array[@verification.Interval]] = Array::make(n, [])
  for i = 0; i < n; i = i + 1 {
    let row : Array[@verification.Interval] = Array::make(
      n,
      @verification.Interval::new(0.0, 0.0),
    )
    for j = 0; j < n; j = j + 1 {
      row[j] = @verification.Interval::new(matrix[i][j], matrix[i][j])
    }
    rows[i] = row
  }
  rows
}

///|
fn acb_point_vector(v : Array[Float]) -> @verification.IntervalVector {
  let values : Array[@verification.Interval] = Array::make(
    v.length(),
    @verification.Interval::new(0.0, 0.0),
  )
  for i = 0; i < v.length(); i = i + 1 {
    values[i] = @verification.Interval::new(v[i], v[i])
  }
  @verification.IntervalVector::new(values)
}

///|
fn acb_naive_image(
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  inverse : Array[Array[Float]],
  box : @verification.IntervalVector,
) -> @verification.IntervalVector? {
  match
    @verification.try_krawczyk_operator(
      acb_interval_matrix(matrix),
      acb_point_vector(rhs),
      inverse,
      box,
    ) {
    Ok(value) => Some(value)
    Err(_) => None
  }
}

///|
fn acb_width(box : @verification.IntervalVector) -> Float {
  let mut total : Float = 0.0
  for i = 0; i < box.length(); i = i + 1 {
    total = total + (box.values[i].upper - box.values[i].lower)
  }
  total
}

///|
fn acb_start_box() -> @verification.IntervalVector {
  @verification.IntervalVector::new([
    @verification.Interval::new(0.5, 1.5),
    @verification.Interval::new(0.5, 1.5),
  ])
}

///|
fn acb_report(
  d1 : Float,
  d2 : Float,
  offset : Float,
) -> @verification.CredibilityReport {
  let matrix : Array[Array[Float]] = [[d1, 0.0], [0.0, d2]]
  let inverse : Array[Array[Float]] = [[1.0 / d1, 0.0], [0.0, 1.0 / d2]]
  let exact : Array[Float] = [1.0, 1.0]
  let rhs = acb_matvec(matrix, exact)
  let candidate : Array[Float] = [1.0 + offset, 1.0]
  @verification.verify_solution_with_credibility(
    matrix,
    rhs,
    candidate,
    inverse_approx=inverse,
    initial_box=acb_start_box(),
    interval_max_iter=50,
    tolerance=1.0e-4,
  )
}

///|
fn acb_issue_with_evidence(
  base : @verification.AcceptanceCertificate,
  affine : @verification.IntervalVector,
) -> @verification.CredibilityCertificate {
  @verification.CredibilityCertificate::Acceptance(
    @verification.AcceptanceCertificate::issue(
      base.matrix,
      base.rhs,
      base.candidate,
      base.inverse_approx,
      base.box,
      base.threshold,
      base.backend,
      certified_box=base.certified_box,
      affine_image=affine,
    ),
  )
}

///|
test "affine hull-safe evidence round trips on the fixed corpus" {
  let diagonals : Array[Float] = [2.0, 4.0, 8.0]
  let offsets : Array[Float] = [0.0, 1.0e-6, 5.0e-6]
  let mut issued : Int32 = 0
  let mut with_evidence : Int32 = 0
  let mut evidence_missing : Int32 = 0
  let mut verified : Int32 = 0
  let mut consistent : Int32 = 0
  let mut tighter : Int32 = 0
  let mut rejected : Int32 = 0
  for i = 0; i < diagonals.length(); i = i + 1 {
    for j = 0; j < diagonals.length(); j = j + 1 {
      for k = 0; k < offsets.length(); k = k + 1 {
        let d1 = diagonals[i]
        let d2 = diagonals[j]
        let offset = offsets[k]
        let matrix : Array[Array[Float]] = [[d1, 0.0], [0.0, d2]]
        let inverse : Array[Array[Float]] = [[1.0 / d1, 0.0], [0.0, 1.0 / d2]]
        let exact : Array[Float] = [1.0, 1.0]
        let rhs = acb_matvec(matrix, exact)
        let candidate : Array[Float] = [1.0 + offset, 1.0]
        let report = acb_report(d1, d2, offset)
        if report.verdict.is_rejected() {
          rejected = rejected + 1
        }
        assert_true(report.verdict.is_no_contradiction_found())
        issued = issued + 1
        match report.certificate {
          Some(cert) => {
            if @verification.verify_certificate(cert, matrix, rhs, candidate) {
              verified = verified + 1
            }
            match cert {
              @verification.CredibilityCertificate::Acceptance(c) => {
                assert_eq(c.backend.label(), "affine")
                match c.affine_image {
                  Some(affine) => {
                    with_evidence = with_evidence + 1
                    match acb_naive_image(matrix, rhs, inverse, c.box) {
                      Some(naive) => {
                        if @verification.hull_safe(affine, naive) {
                          consistent = consistent + 1
                        }
                        if acb_width(affine) < acb_width(naive) {
                          tighter = tighter + 1
                        }
                      }
                      None => abort("the naive image must be recomputable")
                    }
                  }
                  None => evidence_missing = evidence_missing + 1
                }
              }
              _ => abort("expected an acceptance certificate")
            }
          }
          None => abort("an accepted report must carry a certificate")
        }
      }
    }
  }
  println(
    "acb|affine-evidence|issued=\{issued}|with_affine_evidence=\{with_evidence}|evidence_missing=\{evidence_missing}|verified=\{verified}",
  )
  println(
    "acb|consistency|affine_naive_consistent=\{consistent}|affine_naive_mismatch=\{with_evidence - consistent}",
  )
  println(
    "acb|tightening|affine_strictly_narrower=\{tighter}|with_affine_evidence=\{with_evidence}",
  )
  println("acb|reject|rejected=\{rejected}")
  assert_eq(issued, 27)
  assert_eq(with_evidence, 27)
  assert_eq(evidence_missing, 0)
  assert_eq(verified, 27)
  assert_eq(consistent, 27)
  assert_eq(tighter, 27)
  assert_eq(rejected, 0)
}

///|
test "affine hull evidence tampering is refused" {
  let matrix : Array[Array[Float]] = [[2.0, 0.0], [0.0, 8.0]]
  let inverse : Array[Array[Float]] = [[0.5, 0.0], [0.0, 0.125]]
  let exact : Array[Float] = [1.0, 1.0]
  let rhs = acb_matvec(matrix, exact)
  let candidate : Array[Float] = [1.0, 1.0]
  let report = acb_report(2.0, 8.0, 0.0)
  let base = match report.certificate {
    Some(@verification.CredibilityCertificate::Acceptance(c)) => c
    _ => abort("fixed affine corpus must carry an acceptance certificate")
  }
  let evidence = match base.affine_image {
    Some(value) => value
    None => abort("fixed affine corpus must carry affine evidence")
  }
  let mut checked : Int32 = 0
  let mut accepted : Int32 = 0
  // 1) affine image exceeds the naive hull in one component
  let widened_values : Array[@verification.Interval] = Array::make(
    evidence.length(),
    @verification.Interval::new(0.0, 0.0),
  )
  for i = 0; i < evidence.length(); i = i + 1 {
    widened_values[i] = @verification.Interval::new(
      evidence.values[i].lower,
      evidence.values[i].upper,
    )
  }
  widened_values[0] = @verification.Interval::new(
    evidence.values[0].lower,
    evidence.values[0].upper + 1.0,
  )
  let forged_widened = acb_issue_with_evidence(
    base,
    @verification.IntervalVector::new(widened_values),
  )
  checked = checked + 1
  if @verification.verify_certificate(forged_widened, matrix, rhs, candidate) {
    accepted = accepted + 1
  }
  // 2) non-finite affine endpoints (NaN and +infinity)
  let zero : Float = 0.0
  let nan : Float = zero / zero
  let inf : Float = 1.0 / zero
  let forged_nan = acb_issue_with_evidence(
    base,
    @verification.IntervalVector::new([
      @verification.Interval::new(nan, 1.0),
      @verification.Interval::new(0.5, 1.5),
    ]),
  )
  checked = checked + 1
  if @verification.verify_certificate(forged_nan, matrix, rhs, candidate) {
    accepted = accepted + 1
  }
  let forged_inf = acb_issue_with_evidence(
    base,
    @verification.IntervalVector::new([
      @verification.Interval::new(0.5, inf),
      @verification.Interval::new(0.5, 1.5),
    ]),
  )
  checked = checked + 1
  if @verification.verify_certificate(forged_inf, matrix, rhs, candidate) {
    accepted = accepted + 1
  }
  // 3) shape mismatch: one component instead of two
  let forged_shape = acb_issue_with_evidence(
    base,
    @verification.IntervalVector::new([@verification.Interval::new(0.5, 1.5)]),
  )
  checked = checked + 1
  if @verification.verify_certificate(forged_shape, matrix, rhs, candidate) {
    accepted = accepted + 1
  }
  // 4) invalid ordering inside one component
  let forged_order = acb_issue_with_evidence(
    base,
    @verification.IntervalVector::new([
      @verification.Interval::new(1.5, 0.5),
      @verification.Interval::new(0.5, 1.5),
    ]),
  )
  checked = checked + 1
  if @verification.verify_certificate(forged_order, matrix, rhs, candidate) {
    accepted = accepted + 1
  }
  // 5) threshold tamper, evidence kept, summary stale
  let forged_threshold = @verification.CredibilityCertificate::Acceptance(
    @verification.AcceptanceCertificate::new(
      base.matrix,
      base.rhs,
      base.candidate,
      base.inverse_approx,
      base.box,
      base.endpoint_error_upper,
      base.threshold * 0.5,
      base.backend,
      base.summary,
      certified_box=base.certified_box,
      affine_image=evidence,
    ),
  )
  checked = checked + 1
  if @verification.verify_certificate(forged_threshold, matrix, rhs, candidate) {
    accepted = accepted + 1
  }
  // 6) candidate tamper, evidence kept, summary stale
  let shifted : Array[Float] = [base.candidate[0] + 1.0e-6, base.candidate[1]]
  let forged_candidate = @verification.CredibilityCertificate::Acceptance(
    @verification.AcceptanceCertificate::new(
      base.matrix,
      base.rhs,
      shifted,
      base.inverse_approx,
      base.box,
      base.endpoint_error_upper,
      base.threshold,
      base.backend,
      base.summary,
      certified_box=base.certified_box,
      affine_image=evidence,
    ),
  )
  checked = checked + 1
  if @verification.verify_certificate(forged_candidate, matrix, rhs, candidate) {
    accepted = accepted + 1
  }
  // 7) Some -> None: evidence dropped but summary still names it
  let forged_dropped = @verification.CredibilityCertificate::Acceptance(
    @verification.AcceptanceCertificate::new(
      base.matrix,
      base.rhs,
      base.candidate,
      base.inverse_approx,
      base.box,
      base.endpoint_error_upper,
      base.threshold,
      base.backend,
      base.summary,
      certified_box=base.certified_box,
    ),
  )
  checked = checked + 1
  if @verification.verify_certificate(forged_dropped, matrix, rhs, candidate) {
    accepted = accepted + 1
  }
  // 8) None -> Some: evidence attached to a certificate issued without it
  let naive_report = @verification.verify_solution_with_credibility(
    matrix,
    rhs,
    candidate,
    inverse_approx=inverse,
    initial_box=acb_start_box(),
    interval_max_iter=50,
    tolerance=1.0e-4,
    krawczyk_backend=@verification.krawczyk_backend_naive,
  )
  let naive_base = match naive_report.certificate {
    Some(@verification.CredibilityCertificate::Acceptance(c)) => c
    _ => abort("naive corpus must carry an acceptance certificate")
  }
  assert_eq(naive_base.backend.label(), "naive")
  assert_true(naive_base.affine_image is None)
  let forged_attached = @verification.CredibilityCertificate::Acceptance(
    @verification.AcceptanceCertificate::new(
      naive_base.matrix,
      naive_base.rhs,
      naive_base.candidate,
      naive_base.inverse_approx,
      naive_base.box,
      naive_base.endpoint_error_upper,
      naive_base.threshold,
      naive_base.backend,
      naive_base.summary,
      certified_box=naive_base.certified_box,
      affine_image=evidence,
    ),
  )
  checked = checked + 1
  if @verification.verify_certificate(forged_attached, matrix, rhs, candidate) {
    accepted = accepted + 1
  }
  println("acb|negative|checked=\{checked}|accepted=\{accepted}")
  assert_eq(checked, 9)
  assert_eq(accepted, 0)
}

///|
test "affine evidence leaves the judgment invariants unchanged" {
  let summary = jt_run_invariant_corpus()
  println(
    "acb|regression|judgment_cases=\{summary.cases.to_string()}|unproven_terminal=\{summary.unproven_terminal.to_string()}|misaligned_paths=\{summary.misaligned_paths.to_string()}|malicious_box_false_kills=\{summary.malicious_box_false_kills.to_string()}",
  )
  assert_eq(summary.cases, 480)
  assert_eq(summary.unproven_terminal, 0)
  assert_eq(summary.misaligned_paths, 0)
  assert_eq(summary.malicious_box_false_kills, 0)
}
