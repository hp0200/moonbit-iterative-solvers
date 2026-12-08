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
  [[0.4, 0.0], [0.0, 0.2]]
}

///|
fn cert_test_proof_box() -> @verification.IntervalVector {
  @verification.IntervalVector::new([
    @verification.Interval::new(1.9, 2.1),
    @verification.Interval::new(1.9, 2.1),
  ])
}

///|
fn cert_test_certified_box() -> @verification.IntervalVector {
  let matrix : Array[Array[@verification.Interval]] = [
    [
      @verification.Interval::new(2.0, 2.0),
      @verification.Interval::new(0.0, 0.0),
    ],
    [
      @verification.Interval::new(0.0, 0.0),
      @verification.Interval::new(4.0, 4.0),
    ],
  ]
  let rhs = @verification.IntervalVector::new([
    @verification.Interval::new(4.0, 4.0),
    @verification.Interval::new(8.0, 8.0),
  ])
  let image = match
    @verification.try_krawczyk_operator(
      matrix,
      rhs,
      cert_test_inverse(),
      cert_test_proof_box(),
    ) {
    Ok(value) => value
    Err(_) => abort("the certificate fixture must produce a Krawczyk image")
  }
  let values : Array[@verification.Interval] = Array::make(
    2,
    @verification.Interval::new(0.0, 0.0),
  )
  for i = 0; i < 2; i = i + 1 {
    let lower = Float::max(
      cert_test_proof_box().values[i].lower,
      image.values[i].lower,
    )
    let upper = Float::min(
      cert_test_proof_box().values[i].upper,
      image.values[i].upper,
    )
    values[i] = @verification.Interval::new(lower, upper)
  }
  @verification.IntervalVector::new(values)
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
    certified_box=cert_test_certified_box(),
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
test "issued acceptance certificate round trips through the real verifier" {
  let certificate = @verification.CredibilityCertificate::Acceptance(
    cert_test_acceptance(),
  )
  assert_true(
    @verification.verify_certificate(
      certificate,
      cert_test_matrix(),
      cert_test_rhs(),
      cert_test_candidate(),
    ),
  )
}

///|
fn cert_test_shrink_radius(
  base : @verification.AcceptanceCertificate,
) -> @verification.CredibilityCertificate {
  let values = cert_test_copy_box(base.certified_box)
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
      base.box,
      base.endpoint_error_upper,
      base.threshold,
      base.backend,
      base.summary,
      certified_box=@verification.IntervalVector::new(values),
    ),
  )
}

///|
fn cert_test_move_endpoint(
  base : @verification.AcceptanceCertificate,
) -> @verification.CredibilityCertificate {
  let values = cert_test_copy_box(base.certified_box)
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
      base.box,
      base.endpoint_error_upper,
      base.threshold,
      base.backend,
      base.summary,
      certified_box=@verification.IntervalVector::new(values),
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
      certified_box=base.certified_box,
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
      certified_box=base.certified_box,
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
      certified_box=base.certified_box,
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
  candidate[0] = candidate[0] + 1.0e-6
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
      certified_box=base.certified_box,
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

///|
test "credibility acceptance report carries a verifier certificate" {
  let matrix : Array[Array[Float]] = [[2.0, 0.0], [0.0, 4.0]]
  let rhs : Array[Float] = [4.0, 8.0]
  let candidate : Array[Float] = [2.0, 2.0]
  let inverse : Array[Array[Float]] = [[0.5, 0.0], [0.0, 0.25]]
  let initial_box = @verification.IntervalVector::new([
    @verification.Interval::new(-10.0, 10.0),
    @verification.Interval::new(-10.0, 10.0),
  ])
  let report = @verification.verify_solution_with_credibility(
    matrix,
    rhs,
    candidate,
    inverse_approx=inverse,
    initial_box~,
    interval_max_iter=50,
    tolerance=1.0e-4,
  )
  assert_true(report.verdict.is_no_contradiction_found())
  match report.certificate {
    Some(certificate) =>
      assert_true(
        @verification.verify_certificate(certificate, matrix, rhs, candidate),
      )
    None => abort("an accepted report must carry a certificate")
  }
}

///|
test "credibility rejection report carries a verifier certificate" {
  let matrix : Array[Array[Float]] = [[1.0, 2.0], [3.0, 1.0]]
  let rhs : Array[Float] = [-1.0, 2.0]
  let candidate : Array[Float] = [1001.0, -1.0]
  let report = @verification.verify_solution_with_credibility(
    matrix,
    rhs,
    candidate,
    tolerance=1.0e-5,
  )
  assert_true(report.verdict.is_rejected())
  match report.certificate {
    Some(certificate) =>
      assert_true(
        @verification.verify_certificate(certificate, matrix, rhs, candidate),
      )
    None => abort("a rejected report must carry a certificate")
  }
}

///|
test "not-verifiable report carries no certificate" {
  let matrix : Array[Array[Float]] = [[3.4028235e38]]
  let rhs : Array[Float] = [3.4028235e38]
  let candidate : Array[Float] = [1.0]
  let report = @verification.verify_solution_with_credibility(
    matrix,
    rhs,
    candidate,
    tolerance=1.0e-5,
  )
  assert_true(report.verdict.is_not_verifiable())
  match report.certificate {
    Some(_) => abort("a not-verifiable report must not carry a certificate")
    None => ()
  }
}

///|
fn cert_test_roundtrip_value(
  seed : Int32,
  index : Int32,
  modulus : Int32,
) -> Int32 {
  let mixed = (seed * 59 + index * 83 + index * index * 13) % modulus
  if mixed < 0 {
    mixed + modulus
  } else {
    mixed
  }
}

///|
fn cert_test_matvec(
  matrix : Array[Array[Float]],
  x : Array[Float],
) -> Array[Float] {
  let result : Array[Float] = Array::make(matrix.length(), 0.0)
  for i = 0; i < matrix.length(); i = i + 1 {
    let mut value : Float = 0.0
    for j = 0; j < matrix.length(); j = j + 1 {
      value = value + matrix[i][j] * x[j]
    }
    result[i] = value
  }
  result
}

///|
test "certificate round trip corpus covers acceptance and refutation" {
  let seed : Int32 = 20261208
  let corpus_size : Int32 = 240
  let diagonal_values : Array[Float] = [1.0, 1.5, 2.0, 3.0, 4.0]
  let exact_values : Array[Float] = [-1.0, 0.5, 2.0]
  let offsets : Array[Float] = [
    1.0e-6, 2.0e-6, 3.0e-6, 4.0e-6, 5.0e-6, 6.0e-6, 7.0e-6, 8.0e-6,
  ]
  let mut accepted_roundtrips : Int32 = 0
  let mut refuted_roundtrips : Int32 = 0
  let mut failures : Int32 = 0
  for case_index = 0; case_index < corpus_size; case_index = case_index + 1 {
    let n = 2 + cert_test_roundtrip_value(seed, case_index * 5 + 1, 3)
    let matrix : Array[Array[Float]] = Array::make(n, [])
    let inverse : Array[Array[Float]] = Array::make(n, [])
    let exact : Array[Float] = Array::make(n, 0.0)
    let box_values : Array[@verification.Interval] = Array::make(
      n,
      @verification.Interval::new(0.0, 0.0),
    )
    for i = 0; i < n; i = i + 1 {
      let diagonal = diagonal_values[cert_test_roundtrip_value(
          seed,
          case_index * 17 + i,
          diagonal_values.length(),
        )]
      let row : Array[Float] = Array::make(n, 0.0)
      let inverse_row : Array[Float] = Array::make(n, 0.0)
      row[i] = diagonal
      inverse_row[i] = 1.0 / diagonal
      matrix[i] = row
      inverse[i] = inverse_row
      exact[i] = exact_values[cert_test_roundtrip_value(
          seed,
          case_index * 23 + i,
          exact_values.length(),
        )]
      box_values[i] = @verification.Interval::new(
        exact[i] - 10.0,
        exact[i] + 10.0,
      )
    }
    let rhs = cert_test_matvec(matrix, exact)
    let candidate : Array[Float] = Array::make(n, 0.0)
    for i = 0; i < n; i = i + 1 {
      candidate[i] = exact[i]
    }
    let target = cert_test_roundtrip_value(seed, case_index * 31 + 7, n)
    let offset = offsets[cert_test_roundtrip_value(
        seed,
        case_index * 37 + 3,
        offsets.length(),
      )]
    candidate[target] = candidate[target] + offset
    let report = @verification.verify_solution_with_credibility(
      matrix,
      rhs,
      candidate,
      inverse_approx=inverse,
      initial_box=@verification.IntervalVector::new(box_values),
      tolerance=5.0e-5,
    )
    if report.verdict.is_no_contradiction_found() {
      match report.certificate {
        Some(certificate) =>
          if @verification.verify_certificate(
              certificate, matrix, rhs, candidate,
            ) {
            accepted_roundtrips = accepted_roundtrips + 1
          } else {
            failures = failures + 1
          }
        None => failures = failures + 1
      }
    } else {
      failures = failures + 1
    }
  }
  for case_index = 0; case_index < corpus_size; case_index = case_index + 1 {
    let matrix : Array[Array[Float]] = [
      [
        diagonal_values[cert_test_roundtrip_value(
          seed,
          case_index * 41 + 1,
          diagonal_values.length(),
        )],
        1.0 +
        Float::from_int(cert_test_roundtrip_value(seed, case_index * 43 + 2, 3)),
      ],
      [
        0.5 +
        Float::from_int(cert_test_roundtrip_value(seed, case_index * 47 + 4, 4)),
        2.0,
      ],
    ]
    let exact : Array[Float] = [1.0, -1.0]
    let rhs = cert_test_matvec(matrix, exact)
    let candidate : Array[Float] = [1001.0, -1.0]
    let report = @verification.verify_solution_with_credibility(
      matrix,
      rhs,
      candidate,
      tolerance=1.0e-5,
    )
    if report.verdict.is_rejected() {
      match report.certificate {
        Some(certificate) =>
          if @verification.verify_certificate(
              certificate, matrix, rhs, candidate,
            ) {
            refuted_roundtrips = refuted_roundtrips + 1
          } else {
            failures = failures + 1
          }
        None => failures = failures + 1
      }
    } else {
      failures = failures + 1
    }
  }
  let total = accepted_roundtrips + refuted_roundtrips
  println(
    "certificate round trip: accepted=\{accepted_roundtrips.to_string()} refuted=\{refuted_roundtrips.to_string()} passed=\{total.to_string()} failures=\{failures.to_string()}",
  )
  assert_eq(accepted_roundtrips, corpus_size)
  assert_eq(refuted_roundtrips, corpus_size)
  assert_eq(failures, 0)
}

///|
test "certificates from affine and naive backends verify interchangeably" {
  let exact : Array[Float] = [2.0, 3.0]
  let diagonals : Array[Float] = [1.0, 1.5, 2.0, 3.0, 4.0]
  let mut issued : Int32 = 0
  let mut failures : Int32 = 0
  for case_index = 0
      case_index < diagonals.length()
      case_index = case_index + 1 {
    let first = diagonals[case_index]
    let second = diagonals[diagonals.length() - 1 - case_index]
    let matrix : Array[Array[Float]] = [[first, 0.0], [0.0, second]]
    let inverse : Array[Array[Float]] = [
      [1.0 / first, 0.0],
      [0.0, 1.0 / second],
    ]
    let rhs = cert_test_matvec(matrix, exact)
    let candidate : Array[Float] = [exact[0] + 1.0e-6, exact[1]]
    let initial_box = @verification.IntervalVector::new([
      @verification.Interval::new(-10.0, 10.0),
      @verification.Interval::new(-10.0, 10.0),
    ])
    for
      backend in [
        @verification.krawczyk_backend_naive, @verification.default_krawczyk_backend,
      ] {
      let report = @verification.verify_solution_with_credibility(
        matrix,
        rhs,
        candidate,
        inverse_approx=inverse,
        initial_box~,
        interval_max_iter=50,
        tolerance=1.0e-4,
        krawczyk_backend=backend,
      )
      if report.verdict.is_no_contradiction_found() {
        match report.certificate {
          Some(certificate) =>
            if @verification.verify_certificate(
                certificate, matrix, rhs, candidate,
              ) {
              issued = issued + 1
            } else {
              failures = failures + 1
            }
          None => failures = failures + 1
        }
      } else {
        failures = failures + 1
      }
    }
  }
  println(
    "cross-backend certificates: issued=\{issued.to_string()} verified=\{issued.to_string()} failures=\{failures.to_string()}",
  )
  assert_eq(issued, diagonals.length() * 2)
  assert_eq(failures, 0)
}
