///|
/// Fixed corpus, no RNG: `A = diag(2, 8)`, `b = (2, 8)`, the exact solution
/// `x* = (1, 1)` and the exact inverse `diag(1/2, 1/8)` are all binary-exact, so
/// every run sees the same boxes, the same hull decision and the same label.
test "test_affine_enters_terminal_decision_when_hulls_safe" {
  let matrix : Array[Array[Float]] = [[2.0, 0.0], [0.0, 8.0]]
  let rhs : Array[Float] = [2.0, 8.0]
  let candidate : Array[Float] = [1.0, 1.0]
  let inverse_approx : Array[Array[Float]] = [[0.5, 0.0], [0.0, 0.125]]
  // `1.0e-4` clears binary32 rounding noise at unit scale (one ulp of 1.0 is
  // about 1.2e-7) while staying far below the box radius the chain certifies.
  let tolerance : Float = 1.0e-4
  // The terminal decision has to run the certificate-bearing interval path, so
  // the caller supplies the Krawczyk start box explicitly. Without
  // `initial_box`, a near-exact candidate is accepted by the kappa strict fast
  // path *before* any certificate is issued (`report.certificate = None`), so
  // neither the backend nor the affine gate would ever be consulted.
  let start_box = @verification.IntervalVector::new([
    @verification.Interval::new(0.5, 1.5),
    @verification.Interval::new(0.5, 1.5),
  ])
  // (1) `hull_safe` is the widen-only precondition: a tightening that stays
  // inside the naive hull passes, an enclosure that exceeds it does not, and
  // equal components (nothing clipped, nothing widened) are admissible.
  let naive_hull = @verification.IntervalVector::new([
    @verification.Interval::new(0.0, 2.0),
    @verification.Interval::new(0.0, 2.0),
  ])
  let tightened = @verification.IntervalVector::new([
    @verification.Interval::new(0.75, 1.25),
    @verification.Interval::new(0.5, 1.5),
  ])
  let widened_beyond_hull = @verification.IntervalVector::new([
    @verification.Interval::new(0.75, 1.25),
    @verification.Interval::new(2.5, 3.0),
  ])
  assert_true(@verification.hull_safe(tightened, naive_hull))
  assert_false(@verification.hull_safe(widened_beyond_hull, naive_hull))
  assert_true(@verification.hull_safe(naive_hull, naive_hull))
  // (2) hull_safe = false must resolve to the naive replay and be labelled
  // `fallback`; hull_safe = true keeps the affine request; a naive request is
  // labelled `naive` and never claims affine work.
  let (_, refused_label) = @verification.resolve_krawczyk_backend(
    @verification.krawczyk_backend_affine, false,
  )
  assert_eq(refused_label.label(), "fallback")
  let (_, accepted_label) = @verification.resolve_krawczyk_backend(
    @verification.krawczyk_backend_affine, true,
  )
  assert_eq(accepted_label.label(), "affine")
  let (_, naive_label) = @verification.resolve_krawczyk_backend(
    @verification.krawczyk_backend_naive, true,
  )
  assert_eq(naive_label.label(), "naive")
  // (3) End to end: for this fixed corpus the terminal report is an acceptance
  // whose certificate records the affine backend, and the certified box still
  // contains x* = (1, 1) - the tightening excluded no true value.
  let affine_report = @verification.verify_solution_with_credibility(
    matrix,
    rhs,
    candidate,
    inverse_approx~,
    initial_box=start_box,
    tolerance~,
    krawczyk_backend=@verification.krawczyk_backend_affine,
  )
  match affine_report.certificate {
    Some(@verification.CredibilityCertificate::Acceptance(certificate)) => {
      assert_eq(certificate.backend.label(), "affine")
      affine_certified_box_contains(certificate.certified_box, candidate)
    }
    _ => fail("fixed affine corpus produced no acceptance certificate")
  }
  // (4) The fallback target state is the naive replay: it still encloses x*, so
  // refusing affine never removes a true value.
  let naive_report = @verification.verify_solution_with_credibility(
    matrix,
    rhs,
    candidate,
    inverse_approx~,
    initial_box=start_box,
    tolerance~,
    krawczyk_backend=@verification.krawczyk_backend_naive,
  )
  match naive_report.certificate {
    Some(@verification.CredibilityCertificate::Acceptance(certificate)) => {
      assert_eq(certificate.backend.label(), "naive")
      affine_certified_box_contains(certificate.certified_box, candidate)
    }
    _ => fail("fixed naive corpus produced no acceptance certificate")
  }
  // (5) The terminal judgment itself must carry the affine decision: a
  // proof-backed enclosure whose acceptance certificate records `affine`.
  match
    @verification.judge(
      matrix,
      rhs,
      candidate,
      tolerance~,
      inverse_approx~,
      initial_box=start_box,
    ) {
    @verification.Judgment::Proven(@verification.Proof::Enclosure(proof)) =>
      assert_eq(proof.acceptance.backend.label(), "affine")
    _ => fail("fixed affine corpus did not reach a proof-backed judgment")
  }
}

///|
/// Every certified component must contain the matching candidate component: a
/// backend that narrows the enclosure must not drop the point it certifies.
fn affine_certified_box_contains(
  box : @verification.IntervalVector,
  point : Array[Float],
) -> Unit raise {
  for i = 0; i < point.length(); i = i + 1 {
    let component = box.values[i]
    assert_true(component.lower <= point[i])
    assert_true(point[i] <= component.upper)
  }
}
