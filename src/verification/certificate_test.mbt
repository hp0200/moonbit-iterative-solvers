///|
fn cert_test_matrix() -> Array[Array[Float]] {
  [[2.0, 0.0], [0.0, 4.0]]
}

///|
fn cert_test_rhs() -> Array[Float] {
  [4.0, 8.0]
}

///|
fn cert_test_candidate() -> Array[Float] {
  [2.05, 2.0]
}

///|
fn cert_test_inverse() -> Array[Array[Float]] {
  [[0.5, 0.0], [0.0, 0.25]]
}

///|
fn cert_test_proof_box() -> @verification.IntervalVector {
  @verification.IntervalVector::new([
    @verification.Interval::new(1.9, 2.1),
    @verification.Interval::new(1.9, 2.1),
  ])
}

///|
fn cert_test_acceptance() -> @verification.AcceptanceCertificate {
  @verification.AcceptanceCertificate::issue(
    cert_test_matrix(),
    cert_test_rhs(),
    cert_test_candidate(),
    cert_test_inverse(),
    cert_test_proof_box(),
    0.2,
    @verification.CertificateBackend::Affine,
  )
}

///|
fn cert_test_fake_verify(
  certificate : @verification.CredibilityCertificate,
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  candidate : Array[Float],
) -> Bool {
  let _ = certificate
  let _ = matrix
  let _ = rhs
  let _ = candidate
  true
}

///|
fn cert_test_copy_box(
  box : @verification.IntervalVector,
) -> Array[@verification.Interval] {
  let result : Array[@verification.Interval] = Array::make(
    box.length(),
    @verification.Interval::new(0.0, 0.0),
  )
  for i = 0; i < box.length(); i = i + 1 {
    result[i] = @verification.Interval::new(
      box.values[i].lower,
      box.values[i].upper,
    )
  }
  result
}

///|
fn cert_test_shrink_radius(
  base : @verification.AcceptanceCertificate,
) -> @verification.CredibilityCertificate {
  let values = cert_test_copy_box(base.box)
  for i = 0; i < values.length(); i = i + 1 {
    let midpoint = (values[i].lower + values[i].upper) * 0.5
    let radius = (values[i].upper - values[i].lower) * 0.5 * 0.99
    values[i] = @verification.Interval::new(
      midpoint - radius,
      midpoint + radius,
    )
  }
  @verification.CredibilityCertificate::Acceptance(
    @verification.AcceptanceCertificate::new(
      base.matrix,
      base.rhs,
      base.candidate,
      base.inverse_approx,
      @verification.IntervalVector::new(values),
      base.endpoint_error_upper,
      base.threshold,
      base.backend,
      base.summary,
    ),
  )
}

///|
fn cert_test_move_endpoint(
  base : @verification.AcceptanceCertificate,
) -> @verification.CredibilityCertificate {
  let values = cert_test_copy_box(base.box)
  values[0] = @verification.Interval::new(
    values[0].lower + 0.01,
    values[0].upper,
  )
  @verification.CredibilityCertificate::Acceptance(
    @verification.AcceptanceCertificate::new(
      base.matrix,
      base.rhs,
      base.candidate,
      base.inverse_approx,
      @verification.IntervalVector::new(values),
      base.endpoint_error_upper,
      base.threshold,
      base.backend,
      base.summary,
    ),
  )
}

///|
fn cert_test_rewrite_upper(
  base : @verification.AcceptanceCertificate,
) -> @verification.CredibilityCertificate {
  @verification.CredibilityCertificate::Acceptance(
    @verification.AcceptanceCertificate::new(
      base.matrix,
      base.rhs,
      base.candidate,
      base.inverse_approx,
      base.box,
      base.endpoint_error_upper * 0.5,
      base.threshold,
      base.backend,
      base.summary,
    ),
  )
}

///|
fn cert_test_replace_backend(
  base : @verification.AcceptanceCertificate,
) -> @verification.CredibilityCertificate {
  let replacement = match base.backend {
    Affine => @verification.CertificateBackend::Naive
    Naive => @verification.CertificateBackend::Affine
    Fallback => @verification.CertificateBackend::Affine
  }
  @verification.CredibilityCertificate::Acceptance(
    @verification.AcceptanceCertificate::new(
      base.matrix,
      base.rhs,
      base.candidate,
      base.inverse_approx,
      base.box,
      base.endpoint_error_upper,
      base.threshold,
      replacement,
      base.summary,
    ),
  )
}

///|
fn cert_test_tamper_threshold(
  base : @verification.AcceptanceCertificate,
) -> @verification.CredibilityCertificate {
  @verification.CredibilityCertificate::Acceptance(
    @verification.AcceptanceCertificate::new(
      base.matrix,
      base.rhs,
      base.candidate,
      base.inverse_approx,
      base.box,
      base.endpoint_error_upper,
      base.endpoint_error_upper * 0.5,
      base.backend,
      base.summary,
    ),
  )
}

///|
fn cert_test_shift_candidate(
  base : @verification.AcceptanceCertificate,
) -> @verification.CredibilityCertificate {
  let candidate : Array[Float] = Array::make(base.candidate.length(), 0.0)
  for i = 0; i < base.candidate.length(); i = i + 1 {
    candidate[i] = base.candidate[i]
  }
  candidate[0] = candidate[0] + 1.0e-9
  @verification.CredibilityCertificate::Acceptance(
    @verification.AcceptanceCertificate::new(
      base.matrix,
      base.rhs,
      candidate,
      base.inverse_approx,
      base.box,
      base.endpoint_error_upper,
      base.threshold,
      base.backend,
      base.summary,
    ),
  )
}

///|
fn cert_test_forgery(index : Int32) -> @verification.CredibilityCertificate {
  let base = cert_test_acceptance()
  match index % 6 {
    0 => cert_test_shrink_radius(base)
    1 => cert_test_move_endpoint(base)
    2 => cert_test_rewrite_upper(base)
    3 => cert_test_replace_backend(base)
    4 => cert_test_tamper_threshold(base)
    _ => cert_test_shift_candidate(base)
  }
}

///|
test "field-only fake verifier accepts forged certificates" {
  let corpus_size : Int32 = 500
  let mut accepted : Int32 = 0
  for i = 0; i < corpus_size; i = i + 1 {
    let forged = cert_test_forgery(i)
    if cert_test_fake_verify(
        forged,
        cert_test_matrix(),
        cert_test_rhs(),
        cert_test_candidate(),
      ) {
      accepted = accepted + 1
    }
  }
  println(
    "field-only fake verifier: checked=\{corpus_size.to_string()} accepted=\{accepted.to_string()}",
  )
  assert_eq(corpus_size, 500)
  assert_eq(accepted, corpus_size)
}

///|
test "real verifier rejects all forged certificates" {
  let corpus_size : Int32 = 500
  let mut accepted : Int32 = 0
  for i = 0; i < corpus_size; i = i + 1 {
    let forged = cert_test_forgery(i)
    if @verification.verify_certificate(
        forged,
        cert_test_matrix(),
        cert_test_rhs(),
        cert_test_candidate(),
      ) {
      accepted = accepted + 1
    }
  }
  println(
    "real certificate verifier: checked=\{corpus_size.to_string()} forged_accepted=\{accepted.to_string()}",
  )
  assert_eq(corpus_size, 500)
  assert_eq(accepted, 0)
}
