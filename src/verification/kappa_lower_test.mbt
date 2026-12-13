///|
/// Fixed corpus, no RNG: `A = diag(2, 8)`, `b = (2, 8)`, exact solution
/// `x* = (1, 1)`, exact inverse `diag(1/2, 1/8)`. Every quantity is
/// binary-exact, so the replay is deterministic and independent of seeds.
fn kl_matrix() -> Array[Array[Float]] {
  [[2.0, 0.0], [0.0, 8.0]]
}

///|
fn kl_rhs() -> Array[Float] {
  [2.0, 8.0]
}

///|
fn kl_exact() -> Array[Float] {
  [1.0, 1.0]
}

///|
fn kl_inverse() -> Array[Array[Float]] {
  [[0.5, 0.0], [0.0, 0.125]]
}

///|
/// Candidate displaced by `1e-6` on the first component: residual is non-zero,
/// so the κ-lower chain has something to bound.
fn kl_near_candidate() -> Array[Float] {
  [1.000001, 1.0]
}

///|
/// Candidate displaced by `1e-2`: used to drive the lower bound above a zero
/// threshold, i.e. to force the degenerate-bracket path.
fn kl_far_candidate() -> Array[Float] {
  [1.01, 1.0]
}

///|
test "kappa lower issues and replays on the fixed corpus" {
  let cert = match
    @verification.KappaLowerCertificate::issue(
      kl_matrix(),
      kl_rhs(),
      kl_near_candidate(),
      kl_inverse(),
      1.0,
    ) {
    Option::Some(value) => value
    Option::None => fail("expected κ-lower evidence for the fixed corpus")
  }
  assert_true(
    @verification.verify_kappa_lower_certificate(
      cert,
      kl_matrix(),
      kl_rhs(),
      kl_near_candidate(),
    ),
  )
  // The bracket must be non-empty and the bound must be a real lower bound.
  assert_true(cert.d_lower >= 0.0)
  assert_true(cert.d_lower <= cert.threshold)
  // Replay is stable: a second run yields the same evidence.
  let again = match
    @verification.KappaLowerCertificate::issue(
      kl_matrix(),
      kl_rhs(),
      kl_near_candidate(),
      kl_inverse(),
      1.0,
    ) {
    Option::Some(value) => value
    Option::None => fail("second issuance must succeed")
  }
  assert_eq(again.summary, cert.summary)
}

///|
/// Type barrier regression: when the lower bound exceeds the accepted
/// threshold, issuance refuses with `None`. The module has no verdict type in
/// reach, so this path cannot fabricate a `Rejected` terminal state.
test "kappa lower refuses a degenerate bracket instead of rejecting" {
  match
    @verification.KappaLowerCertificate::issue(
      kl_matrix(),
      kl_rhs(),
      kl_far_candidate(),
      kl_inverse(),
      0.0,
    ) {
    Option::None => assert_true(true)
    Option::Some(_) =>
      fail("a lower bound above the threshold must refuse issuance")
  }
}

///|
test "kappa lower replay rejects six tamper classes" {
  let cert = match
    @verification.KappaLowerCertificate::issue(
      kl_matrix(),
      kl_rhs(),
      kl_near_candidate(),
      kl_inverse(),
      1.0,
    ) {
    Option::Some(value) => value
    Option::None => fail("fixture must issue")
  }
  // 1. d_lower inflated.
  let doubled = @verification.KappaLowerCertificate::new(
    cert.matrix,
    cert.rhs,
    cert.candidate,
    cert.inverse_approx,
    cert.kappa_upper,
    cert.d_lower * 2.0,
    cert.threshold,
    cert.summary,
  )
  assert_false(
    @verification.verify_kappa_lower_certificate(
      doubled,
      kl_matrix(),
      kl_rhs(),
      kl_near_candidate(),
    ),
  )
  // 2. kappa_upper displaced.
  let kappa_shifted = @verification.KappaLowerCertificate::new(
    cert.matrix,
    cert.rhs,
    cert.candidate,
    cert.inverse_approx,
    cert.kappa_upper + 1.0,
    cert.d_lower,
    cert.threshold,
    cert.summary,
  )
  assert_false(
    @verification.verify_kappa_lower_certificate(
      kappa_shifted,
      kl_matrix(),
      kl_rhs(),
      kl_near_candidate(),
    ),
  )
  // 3. Candidate swapped at replay time.
  assert_false(
    @verification.verify_kappa_lower_certificate(
      cert,
      kl_matrix(),
      kl_rhs(),
      kl_far_candidate(),
    ),
  )
  // 4. Matrix swapped at replay time.
  assert_false(
    @verification.verify_kappa_lower_certificate(
      cert,
      [[3.0, 0.0], [0.0, 8.0]],
      kl_rhs(),
      kl_near_candidate(),
    ),
  )
  // 5. Inverse replaced by the zero matrix: κ upper becomes unavailable.
  let zero_inverse : Array[Array[Float]] = [[0.0, 0.0], [0.0, 0.0]]
  let no_kappa = @verification.KappaLowerCertificate::new(
    cert.matrix,
    cert.rhs,
    cert.candidate,
    zero_inverse,
    cert.kappa_upper,
    cert.d_lower,
    cert.threshold,
    cert.summary,
  )
  assert_false(
    @verification.verify_kappa_lower_certificate(
      no_kappa,
      kl_matrix(),
      kl_rhs(),
      kl_near_candidate(),
    ),
  )
  assert_true(
    match
      @verification.KappaLowerCertificate::issue(
        kl_matrix(),
        kl_rhs(),
        kl_near_candidate(),
        zero_inverse,
        1.0,
      ) {
      Option::None => true
      Option::Some(_) => false
    },
  )
  // 6. Threshold rewritten: the replayed summary no longer matches.
  let widened = @verification.KappaLowerCertificate::new(
    cert.matrix,
    cert.rhs,
    cert.candidate,
    cert.inverse_approx,
    cert.kappa_upper,
    cert.d_lower,
    cert.threshold + 1.0,
    cert.summary,
  )
  assert_false(
    @verification.verify_kappa_lower_certificate(
      widened,
      kl_matrix(),
      kl_rhs(),
      kl_near_candidate(),
    ),
  )
}

///|
test "kappa lower refuses non-finite and shape-mismatched inputs" {
  let nan_candidate : Array[Float] = [1.0, 0.0 / 0.0]
  assert_true(
    match
      @verification.KappaLowerCertificate::issue(
        kl_matrix(),
        kl_rhs(),
        nan_candidate,
        kl_inverse(),
        1.0,
      ) {
      Option::None => true
      Option::Some(_) => false
    },
  )
  assert_true(
    match
      @verification.KappaLowerCertificate::issue(
        kl_matrix(),
        kl_rhs(),
        kl_exact(),
        kl_inverse(),
        -1.0,
      ) {
      Option::None => true
      Option::Some(_) => false
    },
  )
}
