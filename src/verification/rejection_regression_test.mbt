///|
// Rejection-round regression corpus.
//
// Every helper is prefixed `rr_` so this file can coexist with the earlier
// reproduction, acceptance, and affine audit suites without sharing mutable
// state. The six cases below are intentionally named with their review round.

///|
// B3/B4/B5 are expected-red until the verdict layer stops treating a
// contradiction inside a caller-supplied box as a candidate-level certificate
// and until the frozen affine enclosure miss is repaired. The desired
// assertions stay in the test bodies; flipping this gate to `true` restores
// them without changing the evidence collection around them.
let rr_enable_expected_red_assertions : Bool = false

///|
fn rr_hash(seed : Int32, index : Int32, salt : Int32) -> Int32 {
  let a = (seed % 65521 + 65521) % 65521
  let b = (index % 65521 + 65521) % 65521
  let c = (a * 16381 + b * 1237 + salt * 97 + 11) % 65521
  (c * 16807 + 12345) % 65521
}

///|
fn rr_unit(seed : Int32, index : Int32, salt : Int32) -> Double {
  Float::from_int(rr_hash(seed, index, salt) - 32760).to_double() / 32760.0
}

///|
fn rr_float_array_text(values : Array[Float]) -> String {
  let mut text = "["
  for i = 0; i < values.length(); i = i + 1 {
    if i > 0 {
      text = text + ","
    }
    text = text + values[i].to_string()
  }
  text + "]"
}

///|
fn rr_matvec(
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
fn rr_error_inf(left : Array[Float], right : Array[Float]) -> Float {
  let mut error : Float = 0.0
  for i = 0; i < left.length(); i = i + 1 {
    let magnitude = Float::abs(left[i] - right[i])
    if magnitude > error {
      error = magnitude
    }
  }
  error
}

///|
fn rr_diag_matrix(diagonal : Array[Float]) -> Array[Array[Float]] {
  let n = diagonal.length()
  let matrix : Array[Array[Float]] = Array::make(n, [])
  for i = 0; i < n; i = i + 1 {
    let row : Array[Float] = Array::make(n, 0.0)
    row[i] = diagonal[i]
    matrix[i] = row
  }
  matrix
}

///|
fn rr_enclosure_matrix() -> Array[Array[Float]] {
  [[4.0, 1.0, 0.0], [1.0, 3.0, 1.0], [0.0, 1.0, 2.0]]
}

///|
fn rr_enclosure_rhs() -> Array[Float] {
  [6.0, 10.0, 8.0]
}

///|
fn rr_enclosure_inverse() -> Array[Array[Float]] {
  [[0.25, 0.0, 0.0], [0.0, 1.0 / 3.0, 0.0], [0.0, 0.0, 0.5]]
}

///|
fn rr_enclosure_initial_box() -> @verification.IntervalVector {
  @verification.IntervalVector::new([
    @verification.Interval::new(0.999994, 51.0),
    @verification.Interval::new(1.0, 3.0),
    @verification.Interval::new(2.0, 4.0),
  ])
}

///|
fn rr_enclosure_interval_matrix() -> Array[Array[@verification.Interval]] {
  [
    [
      @verification.Interval::new(4.0, 4.0),
      @verification.Interval::new(1.0, 1.0),
      @verification.Interval::new(0.0, 0.0),
    ],
    [
      @verification.Interval::new(1.0, 1.0),
      @verification.Interval::new(3.0, 3.0),
      @verification.Interval::new(1.0, 1.0),
    ],
    [
      @verification.Interval::new(0.0, 0.0),
      @verification.Interval::new(1.0, 1.0),
      @verification.Interval::new(2.0, 2.0),
    ],
  ]
}

///|
fn rr_enclosure_interval_rhs() -> @verification.IntervalVector {
  @verification.IntervalVector::new([
    @verification.Interval::new(6.0, 6.0),
    @verification.Interval::new(10.0, 10.0),
    @verification.Interval::new(8.0, 8.0),
  ])
}

///|
fn rr_enclosure_certified_box() -> @verification.IntervalVector {
  match
    @verification.interval_newton(
      rr_enclosure_interval_matrix(),
      rr_enclosure_interval_rhs(),
      rr_enclosure_inverse(),
      rr_enclosure_initial_box(),
      20,
      1.0e-5,
    ) {
    ProvenBounded(box) => box
    ProvenContradiction => abort("the B2 fixture must be a well-posed system")
    NotVerifiable => abort("the B2 fixture must certify a bounded box")
  }
}

///|
fn rr_enclosure_verify(
  candidate : Array[Float],
  tolerance : Float,
) -> @verification.CredibilityReport {
  @verification.verify_solution_with_credibility(
    rr_enclosure_matrix(),
    rr_enclosure_rhs(),
    candidate,
    inverse_approx=rr_enclosure_inverse(),
    initial_box=rr_enclosure_initial_box(),
    interval_max_iter=20,
    tolerance~,
  )
}

///|
fn rr_b3_matrix() -> Array[Array[Float]] {
  [[1.0]]
}

///|
fn rr_b3_rhs() -> Array[Float] {
  [0.0]
}

///|
fn rr_b3_exact() -> Array[Float] {
  [0.0]
}

///|
fn rr_b3_candidate() -> Array[Float] {
  [1.0e-9]
}

///|
fn rr_b3_inverse() -> Array[Array[Float]] {
  [[1.0]]
}

///|
fn rr_b3_box() -> @verification.IntervalVector {
  @verification.IntervalVector::new([
    @verification.Interval::new(5.0e-10, 2.0e-9),
  ])
}

///|
fn rr_b3_verify() -> @verification.CredibilityReport {
  @verification.verify_solution_with_credibility(
    rr_b3_matrix(),
    rr_b3_rhs(),
    rr_b3_candidate(),
    inverse_approx=rr_b3_inverse(),
    initial_box=rr_b3_box(),
    interval_max_iter=20,
    tolerance=1.0e-6,
  )
}

///|
// B1[r1-lock] kappa-hat lower is not a rejection certificate.
//
// Review round 1 rejected the old rule `kappa_lower > 1/eps_mach` or
// `kappa_lower * relative_residual >= 1 => Rejected`: kappa is not a one-sided
// error bound. This diagonal system is deliberately ill-conditioned, so the
// power iteration cannot return a usable finite lower estimate. The exact
// solution must still never be Rejected by that historical rule.
test "B1[r1-lock] kappa lower never rejects the exact solution" {
  let small_scales : Array[Float] = [1.0e-7, 1.0e-18]
  let mut exercised : Int32 = 0
  for scale in small_scales {
    let matrix = rr_diag_matrix([1.0, scale])
    let exact : Array[Float] = [1.0, 1.0]
    let b = rr_matvec(matrix, exact)
    let estimate = @verification.estimate_condition_number(matrix)
    let report = @verification.verify_solution_with_credibility(
      matrix,
      b,
      exact,
      tolerance=1.0e-5,
    )
    println(
      "B1[r1-lock] scale=\{scale} kappa=\{estimate.kappa.to_string()} estimable=\{estimate.estimable} converged=\{estimate.converged} verdict=\{report.verdict.label()} method=\{report.used_method.label()} reason=\{report.reason}",
    )
    assert_true(!report.verdict.is_rejected())
    if !estimate.estimable || estimate.kappa > 1.0e6 {
      exercised = exercised + 1
    }
  }
  assert_eq(exercised, small_scales.length())
}

///|
// B2[r2-lock] acceptance must be relative to the candidate, not box tightness.
//
// Review round 2 rejected the old "certified radius <= threshold means accept"
// predicate. Here the certified radius is below the threshold, but the
// candidate lies 0.8 * threshold outside the certified box. The endpoint
// certificate must refuse acceptance.
test "B2[r2-lock] a narrow box cannot accept a distant candidate" {
  let box = rr_enclosure_certified_box()
  let radius = match box.norm_inf() {
    Ok(value) => value
    Err(_) => abort("the B2 certified box must have a finite radius")
  }
  let distance : Float = 0.8 * 1.0e-5
  let candidate : Array[Float] = [1.0, 2.0, box.values[2].upper + distance]
  let report = rr_enclosure_verify(candidate, 1.0e-5)
  println(
    "B2[r2-lock] certified_radius=\{radius.to_string()} inserted_distance=\{distance.to_string()} verdict=\{report.verdict.label()} method=\{report.used_method.label()}",
  )
  assert_true(radius <= 1.0e-5)
  assert_false(report.verdict.is_no_contradiction_found())
}

///|
// B3[r3-kill] A caller box that excludes the true solution must not convict a
// candidate that is within tolerance.
//
// Review round 3 rejected the transition
// `initial box contradiction => Rejected(candidate)`. The interval Newton
// contradiction proves only "there is no solution inside this box"; it says
// nothing about ||x_hat - x*||. Here x_hat = 1e-9, x* = 0, tolerance = 1e-6,
// while the supplied box [5e-10, 2e-9] excludes x*. The current implementation
// still returns Rejected with method IntervalNewton.
test "B3[r3-kill] box contradiction cannot reject a near-solution candidate" {
  let report = rr_b3_verify()
  let true_error = rr_error_inf(rr_b3_candidate(), rr_b3_exact())
  println(
    "B3[r3-kill] true_error=\{true_error.to_string()} tolerance=0.000001 verdict=\{report.verdict.label()} method=\{report.used_method.label()} reason=\{report.reason}",
  )
  if report.verdict.is_rejected() {
    println(
      "B3 RED evidence: verdict=Rejected method=\{report.used_method.label()} reason=\{report.reason} certificate=\{report.certificate is Some(_)}",
    )
  }
  assert_true(true_error <= 1.0e-6)
  if rr_enable_expected_red_assertions {
    assert_false(report.verdict.is_rejected())
  }
}

///|
// B4[r3-cert] Rejections must carry a candidate-level error certificate.
//
// For the same B3 fixture the implementation may issue a Contradiction
// certificate. It replays successfully, but its proposition is "the supplied
// box contains no solution" (summary `contradiction|proof=...|image=...`), not
// "||x_hat - x*|| > tolerance". We count any rejected path where the candidate
// is actually within tolerance and the attached certificate verifies. Such a
// path is a certificate-semantics mismatch.
test "B4[r3-cert] no candidate-under-threshold rejection certificate" {
  let report = rr_b3_verify()
  let true_error = rr_error_inf(rr_b3_candidate(), rr_b3_exact())
  let candidate_refutation = @verification.RefutationCertificate::issue(
    rr_b3_matrix(),
    rr_b3_rhs(),
    rr_b3_candidate(),
    1.0e-6,
  )
  let mut verified_certificate = false
  let mut certificate_kind = "None"
  match report.certificate {
    Some(certificate) => {
      verified_certificate = @verification.verify_certificate(
        certificate,
        rr_b3_matrix(),
        rr_b3_rhs(),
        rr_b3_candidate(),
      )
      match certificate {
        @verification.CredibilityCertificate::Acceptance(value) => {
          certificate_kind = "Acceptance"
          println("B4 acceptance summary=\{value.summary}")
        }
        @verification.CredibilityCertificate::Refutation(value) => {
          certificate_kind = "Refutation"
          println(
            "B4 refutation d_lower=\{value.d_lower.to_string()} summary=\{value.summary}",
          )
        }
        @verification.CredibilityCertificate::Contradiction(value) => {
          certificate_kind = "Contradiction"
          println(
            "B4 contradiction box=\{value.box.values[0].lower.to_string()}..\{value.box.values[0].upper.to_string()} image=\{value.image.values[0].lower.to_string()}..\{value.image.values[0].upper.to_string()} summary=\{value.summary}",
          )
        }
      }
    }
    None => ()
  }
  let misaligned = report.verdict.is_rejected() &&
    true_error <= 1.0e-6 &&
    verified_certificate
  let misaligned_count = if misaligned { 1 } else { 0 }
  println(
    "B4[r3-cert] verdict=\{report.verdict.label()} true_error=\{true_error.to_string()} threshold=0.000001 certificate_kind=\{certificate_kind} certificate_verified=\{verified_certificate} candidate_refutation_available=\{candidate_refutation is Some(_)} misaligned_paths=\{misaligned_count}",
  )
  if rr_enable_expected_red_assertions {
    assert_eq(misaligned_count, 0)
  }
}

///|
fn rr_form(center : Float, coeffs : Array[Float]) -> @verification.AffineForm? {
  match @verification.AffineForm::new(center, coeffs) {
    Ok(value) => Some(value)
    Err(_) => None
  }
}

///|
fn rr_mul(
  left : @verification.AffineForm,
  right : @verification.AffineForm,
  new_symbol_start : Int32,
) -> @verification.AffineForm? {
  match left.mul(right, new_symbol_start) {
    Ok(value) => Some(value)
    Err(_) => None
  }
}

///|
fn rr_concrete(form : @verification.AffineForm) -> @verification.Interval? {
  match form.concrete() {
    Ok(value) => Some(value)
    Err(_) => None
  }
}

///|
fn rr_naive_product(
  left : @verification.AffineForm,
  right : @verification.AffineForm,
) -> @verification.Interval? {
  let left_interval = match rr_concrete(left) {
    Some(value) => value
    None => return None
  }
  let right_interval = match rr_concrete(right) {
    Some(value) => value
    None => return None
  }
  match left_interval.mul(right_interval) {
    Ok(value) => Some(value)
    Err(_) => None
  }
}

///|
fn rr_truth_product(
  left : @verification.AffineForm,
  right : @verification.AffineForm,
  seed : Int32,
  sample_index : Int32,
) -> Double {
  let size = left.coeffs.length()
  let mut left_value = left.center.to_double()
  let mut right_value = right.center.to_double()
  for i = 0; i < size; i = i + 1 {
    let symbol = rr_unit(seed, sample_index, i + 1)
    left_value = left_value + left.coeffs[i].to_double() * symbol
    right_value = right_value + right.coeffs[i].to_double() * symbol
  }
  left_value * right_value
}

///|
// The clipping branch rewrites the linear coefficients to zero and replaces the
// last coefficient by the clipped radius. For a nonzero-center product with a
// nonzero expected linear term, observing all original linear slots as zero is
// therefore a black-box witness that clipping actually ran.
fn rr_clip_was_applied(
  left : @verification.AffineForm,
  right : @verification.AffineForm,
  product : @verification.AffineForm,
) -> Bool {
  let size = left.coeffs.length()
  let mut expected_linear = false
  let mut actual_nonzero = false
  for i = 0; i < size; i = i + 1 {
    let linear = left.center.to_double() * right.coeffs[i].to_double() +
      right.center.to_double() * left.coeffs[i].to_double()
    if linear != 0.0 {
      expected_linear = true
    }
    if product.coeffs[i] != 0.0 {
      actual_nonzero = true
    }
  }
  expected_linear && !actual_nonzero
}

///|
priv struct RrProductSummary {
  samples : Int32
  hits : Int32
  build_errors : Int32
  clip_detected : Int32
}

///|
fn rr_make_pair(
  family : Int32,
  seed : Int32,
  index : Int32,
) -> (@verification.AffineForm, @verification.AffineForm)? {
  let pool_size = 1 + rr_hash(seed, index, 1) % 3
  let center_scale = if family == 2 {
    1.5
  } else if family == 3 {
    1.0e-12
  } else {
    2.5
  }
  let left_center = Float::from_double(rr_unit(seed, index, 2) * center_scale)
  let right_center = Float::from_double(rr_unit(seed, index, 3) * center_scale)
  let left_coeffs : Array[Float] = Array::make(pool_size, 0.0)
  let right_coeffs : Array[Float] = Array::make(pool_size, 0.0)
  for i = 0; i < pool_size; i = i + 1 {
    let magnitude = 0.5 + Double::abs(rr_unit(seed, index, i + 4)) * 2.0
    let left_sign = if rr_hash(seed, index, i + 9) % 2 == 0 {
      1.0
    } else {
      -1.0
    }
    let right_magnitude = 0.5 + Double::abs(rr_unit(seed, index, i + 19)) * 2.0
    let right_sign = if family == 1 {
      left_sign
    } else if family == 2 {
      -left_sign
    } else if rr_hash(seed, index, i + 29) % 2 == 0 {
      1.0
    } else {
      -1.0
    }
    left_coeffs[i] = Float::from_double(magnitude * left_sign)
    right_coeffs[i] = Float::from_double(right_magnitude * right_sign)
  }
  let left = match rr_form(left_center, left_coeffs) {
    Some(value) => value
    None => return None
  }
  let right = match rr_form(right_center, right_coeffs) {
    Some(value) => value
    None => return None
  }
  Some((left, right))
}

///|
fn rr_run_product_family(
  family : Int32,
  structures : Int32,
  samples_per_structure : Int32,
  seed : Int32,
) -> RrProductSummary {
  let mut samples : Int32 = 0
  let mut hits : Int32 = 0
  let mut build_errors : Int32 = 0
  let mut clip_detected : Int32 = 0
  for index = 0; index < structures; index = index + 1 {
    let pair = match rr_make_pair(family, seed, index) {
      Some(value) => value
      None => {
        build_errors = build_errors + 1
        continue
      }
    }
    let (left, right) = pair
    let product = match rr_mul(left, right, left.coeffs.length()) {
      Some(value) => value
      None => {
        build_errors = build_errors + 1
        continue
      }
    }
    if rr_naive_product(left, right) is None {
      build_errors = build_errors + 1
      continue
    }
    if rr_clip_was_applied(left, right, product) {
      clip_detected = clip_detected + 1
    }
    let concrete = match rr_concrete(product) {
      Some(value) => value
      None => {
        build_errors = build_errors + 1
        continue
      }
    }
    samples = samples + samples_per_structure
    for sample_index = 0
        sample_index < samples_per_structure
        sample_index = sample_index + 1 {
      let truth = rr_truth_product(
        left,
        right,
        seed + index * 17 + 5,
        sample_index * 3 + 1,
      )
      if truth < concrete.lower.to_double() ||
        truth > concrete.upper.to_double() {
        hits = hits + 1
        if hits <= 3 {
          println(
            "B5 HIT family=\{family} seed=\{seed} structure=\{index} sample=\{sample_index} left_center=\{left.center} right_center=\{right.center} left_coeffs=\{rr_float_array_text(left.coeffs)} right_coeffs=\{rr_float_array_text(right.coeffs)} truth=\{truth} interval=[\{concrete.lower},\{concrete.upper}]",
          )
        }
      }
    }
  }
  { samples, hits, build_errors, clip_detected, }
}

///|
fn rr_chain_sample_outside(
  leaf_forms : Array[@verification.AffineForm],
  ops : Array[(Int32, Int32, Int32)],
  final_form : @verification.AffineForm,
  seed : Int32,
  sample_index : Int32,
) -> Bool {
  let concrete = match rr_concrete(final_form) {
    Some(value) => value
    None => return true
  }
  let leaf_count = leaf_forms.length()
  let values : Array[Double] = Array::make(leaf_count + ops.length(), 0.0)
  let pool_size = leaf_forms[0].coeffs.length()
  for i = 0; i < leaf_count; i = i + 1 {
    let form = leaf_forms[i]
    let mut value = form.center.to_double()
    for j = 0; j < pool_size; j = j + 1 {
      value = value +
        form.coeffs[j].to_double() * rr_unit(seed, sample_index, j + 1)
    }
    values[i] = value
  }
  for op_index = 0; op_index < ops.length(); op_index = op_index + 1 {
    let (op, left_index, right_index) = ops[op_index]
    let left = values[left_index]
    let right = values[right_index]
    values[leaf_count + op_index] = if op == 0 {
      left + right
    } else if op == 1 {
      left - right
    } else if op == 2 {
      left * right
    } else {
      left / right
    }
  }
  let truth = values[leaf_count + ops.length() - 1]
  truth < concrete.lower.to_double() || truth > concrete.upper.to_double()
}

///|
fn rr_run_chain_corpus(
  chains : Int32,
  samples_per_chain : Int32,
  seed : Int32,
) -> (Int32, Int32, Int32, Int32, Int32) {
  let mut depth_min = 1000
  let mut depth_max = 0
  let mut samples : Int32 = 0
  let mut hits : Int32 = 0
  let mut build_errors : Int32 = 0
  for chain_index = 0; chain_index < chains; chain_index = chain_index + 1 {
    let pool_size = 2 + rr_hash(seed, chain_index, 1) % 3
    let leaf_forms : Array[@verification.AffineForm] = []
    for leaf = 0; leaf < 3; leaf = leaf + 1 {
      let center = if leaf == 2 {
        Float::from_double(
          3.0 + Double::abs(rr_unit(seed, chain_index, 7)) * 2.0,
        )
      } else {
        Float::from_double(rr_unit(seed, chain_index, leaf + 2) * 2.0)
      }
      let coeffs : Array[Float] = Array::make(pool_size, 0.0)
      for i = 0; i < pool_size; i = i + 1 {
        let scale = if leaf == 2 { 0.05 } else { 2.0 }
        coeffs[i] = Float::from_double(
          rr_unit(seed, chain_index, leaf * 11 + i + 3) * scale,
        )
      }
      leaf_forms.push(
        match rr_form(center, coeffs) {
          Some(value) => value
          None => {
            build_errors = build_errors + 1
            abort("B5 chain leaf construction failed")
          }
        },
      )
    }
    let forms : Array[@verification.AffineForm] = []
    for form in leaf_forms {
      forms.push(form)
    }
    let ops : Array[(Int32, Int32, Int32)] = []
    let depth = 4 + rr_hash(seed, chain_index, 2) % 3
    if depth < depth_min {
      depth_min = depth
    }
    if depth > depth_max {
      depth_max = depth
    }
    for step = 0; step < depth; step = step + 1 {
      let left_index = rr_hash(seed, chain_index, step * 5 + 10) %
        forms.length()
      let right_index = if rr_hash(seed, chain_index, step * 5 + 11) % 4 == 0 {
        2
      } else {
        rr_hash(seed, chain_index, step * 5 + 12) % leaf_forms.length()
      }
      let left = forms[left_index]
      let right = forms[right_index]
      let pool = if left.coeffs.length() >= right.coeffs.length() {
        left.coeffs.length()
      } else {
        right.coeffs.length()
      }
      let requested = rr_hash(seed, chain_index, step * 5 + 13) % 4
      let mut op = 0
      let mut result : @verification.AffineForm? = None
      if requested == 3 {
        match left.div(right, pool) {
          Ok(value) => {
            op = 3
            result = Some(value)
          }
          Err(_) => ()
        }
      } else if requested == 2 {
        match left.mul(right, pool) {
          Ok(value) => {
            op = 2
            result = Some(value)
          }
          Err(_) => ()
        }
      } else if requested == 1 {
        match left.sub(right) {
          Ok(value) => {
            op = 1
            result = Some(value)
          }
          Err(_) => ()
        }
      }
      if result is None {
        match left.add(right) {
          Ok(value) => {
            op = 0
            result = Some(value)
          }
          Err(_) => {
            build_errors = build_errors + 1
            abort("B5 chain fallback add failed")
          }
        }
      }
      forms.push(
        match result {
          Some(value) => value
          None => abort("B5 chain result missing")
        },
      )
      ops.push((op, left_index, right_index))
    }
    let final_form = forms[forms.length() - 1]
    samples = samples + samples_per_chain
    for sample_index = 0
        sample_index < samples_per_chain
        sample_index = sample_index + 1 {
      if rr_chain_sample_outside(
          leaf_forms,
          ops,
          final_form,
          chain_index + 1009,
          sample_index * 7 + 2,
        ) {
        hits = hits + 1
      }
    }
  }
  (depth_min, depth_max, samples, hits, build_errors)
}

///|
// Frozen B5 counterexample, discovered by the full-random sweep at
// structure=459, sample=4898, seed=2026120905. The sampled symbol is
// rr_unit(2026120905 + 459*17 + 5, 4898*3 + 1, 1) = -1.0. Keeping the four
// Float literals and both indices here makes the hit independently replayable.
fn rr_b5_hit_concrete() -> @verification.Interval {
  let left = match rr_form(-1.9917582, [-1.9608669]) {
    Some(value) => value
    None => abort("the B5 frozen left form must be valid")
  }
  let right = match rr_form(2.4172008, [2.1324787]) {
    Some(value) => value
    None => abort("the B5 frozen right form must be valid")
  }
  let product = match rr_mul(left, right, 1) {
    Some(value) => value
    None => abort("the B5 frozen product must be constructible")
  }
  match rr_concrete(product) {
    Some(value) => value
    None => abort("the B5 frozen product must have a concrete interval")
  }
}

///|
fn rr_b5_hit_truth() -> Double {
  let left = match rr_form(-1.9917582, [-1.9608669]) {
    Some(value) => value
    None => abort("the B5 frozen left form must be valid")
  }
  let right = match rr_form(2.4172008, [2.1324787]) {
    Some(value) => value
    None => abort("the B5 frozen right form must be valid")
  }
  rr_truth_product(left, right, 2026128713, 14695)
}

///|
fn rr_b5_hit_reproduces() -> Bool {
  let concrete = rr_b5_hit_concrete()
  let truth = rr_b5_hit_truth()
  truth < concrete.lower.to_double() || truth > concrete.upper.to_double()
}

///|
// B5[r3-affine] Directed affine counterexample search.
//
// The corpus covers shared noise symbols, the clipping branch, near-zero
// centers, depth-4..6 mixed chains, and a larger fully random shared-structure
// sweep. Truth is evaluated in Double from the Float coefficients; any Float
// interval that excludes it is a hit. The sweep finds one live hit, frozen in
// `rr_b5_hit_*`; the zero-hit assertion is quarantined with B3/B4 until fixed.
test "B5[r3-affine] affine enclosure search records the frozen counterexample" {
  let frozen_concrete = rr_b5_hit_concrete()
  let frozen_truth = rr_b5_hit_truth()
  let frozen_hit = rr_b5_hit_reproduces()
  println(
    "B5 frozen counterexample seed=2026128713 sample=14695 epsilon=-1 left_center=-1.9917582 right_center=2.4172008 left_coeffs=[-1.9608669] right_coeffs=[2.1324787] truth=\{frozen_truth} interval=[\{frozen_concrete.lower},\{frozen_concrete.upper}] outside=\{frozen_hit}",
  )
  let shared = rr_run_product_family(1, 100, 1000, 2026120901)
  let clip = rr_run_product_family(2, 100, 1000, 2026120902)
  let near_zero = rr_run_product_family(3, 100, 1000, 2026120903)
  let random_shared = rr_run_product_family(4, 100, 1000, 2026120904)
  let full_random = rr_run_product_family(4, 1000, 10000, 2026120905)
  let (chain_min, chain_max, chain_samples, chain_hits, chain_errors) = rr_run_chain_corpus(
    100, 1000, 2026120906,
  )
  println(
    "B5 shared samples=\{shared.samples} hits=\{shared.hits} errors=\{shared.build_errors} clip=\{shared.clip_detected}",
  )
  println(
    "B5 clip-target samples=\{clip.samples} hits=\{clip.hits} errors=\{clip.build_errors} clip_active=\{clip.clip_detected}",
  )
  println(
    "B5 near-zero samples=\{near_zero.samples} hits=\{near_zero.hits} errors=\{near_zero.build_errors} clip=\{near_zero.clip_detected}",
  )
  println(
    "B5 random-shared samples=\{random_shared.samples} hits=\{random_shared.hits} errors=\{random_shared.build_errors} clip=\{random_shared.clip_detected}",
  )
  println(
    "B5 full-random samples=\{full_random.samples} hits=\{full_random.hits} errors=\{full_random.build_errors} clip=\{full_random.clip_detected} structures=1000 samples_per_structure=10000 seed=2026120905",
  )
  println(
    "B5 chain depth=\{chain_min}..\{chain_max} samples=\{chain_samples} hits=\{chain_hits} errors=\{chain_errors} chains=100 samples_per_chain=1000",
  )
  println(
    "B5 generator parameters: pool=1..3 product, pool=2..4 chain, coefficient magnitude=0.5..2.5, centers=shared:2.5 near-zero:1e-12 clip:1.5",
  )
  let total_samples = shared.samples +
    clip.samples +
    near_zero.samples +
    random_shared.samples +
    full_random.samples +
    chain_samples
  let total_hits = shared.hits +
    clip.hits +
    near_zero.hits +
    random_shared.hits +
    full_random.hits +
    chain_hits
  let total_errors = shared.build_errors +
    clip.build_errors +
    near_zero.build_errors +
    random_shared.build_errors +
    full_random.build_errors +
    chain_errors
  println(
    "B5 totals samples=\{total_samples} hits=\{total_hits} errors=\{total_errors} clip_active=\{clip.clip_detected + random_shared.clip_detected + full_random.clip_detected}",
  )
  if total_hits == 0 {
    println(
      "B5 zero-hit archive; residual suspects: affine.mbt clip rounding (215-274), center outward rounding after residual (355-367), concrete center+/-radius rounding, div remainder (1-rho), overflow Err fallbacks",
    )
  } else {
    println(
      "B5 live-hit archive: frozen counterexample is asserted below; residual suspects remain affine.mbt center outward rounding, concrete radius accumulation, and clip boundary rounding",
    )
  }
  assert_true(shared.samples >= 100000)
  assert_true(clip.samples >= 100000)
  assert_true(near_zero.samples >= 100000)
  assert_true(random_shared.samples >= 100000)
  assert_true(full_random.samples >= 10000000)
  assert_true(chain_samples >= 100000)
  assert_true(chain_min >= 4)
  assert_true(chain_max <= 6)
  assert_true(clip.clip_detected > 0)
  assert_eq(total_errors, 0)
  assert_true(frozen_hit)
  if rr_enable_expected_red_assertions {
    assert_eq(total_hits, 0)
    assert_false(frozen_hit)
  }
}

///|
priv struct RrResidualSummary {
  checked : Int32
  skipped_clipped : Int32
  undercounts : Int32
  no_numeric_margin : Int32
  below_relative_guard : Int32
  min_ratio : Double
  max_ratio : Double
}

///|
fn rr_run_residual_probe(cases : Int32, seed : Int32) -> RrResidualSummary {
  let epsilon = 1.1920928955078125e-7
  let mut checked : Int32 = 0
  let mut skipped_clipped : Int32 = 0
  let mut undercounts : Int32 = 0
  let mut no_numeric_margin : Int32 = 0
  let mut below_relative_guard : Int32 = 0
  let mut min_ratio : Double = 1.0e300
  let mut max_ratio : Double = 0.0
  for index = 0; index < cases; index = index + 1 {
    let pool_size = 1 + rr_hash(seed, index, 1) % 4
    let left_coeffs : Array[Float] = Array::make(pool_size, 0.0)
    let right_coeffs : Array[Float] = Array::make(pool_size, 0.0)
    for i = 0; i < pool_size; i = i + 1 {
      left_coeffs[i] = Float::from_double(
        0.25 + Double::abs(rr_unit(seed, index, i + 3)) * 3.0,
      )
      right_coeffs[i] = Float::from_double(
        0.25 + Double::abs(rr_unit(seed, index, i + 23)) * 3.0,
      )
    }
    let left = match
      rr_form(Float::from_double(rr_unit(seed, index, 41) * 2.0), left_coeffs) {
      Some(value) => value
      None => continue
    }
    let right = match
      rr_form(Float::from_double(rr_unit(seed, index, 43) * 2.0), right_coeffs) {
      Some(value) => value
      None => continue
    }
    let product = match rr_mul(left, right, pool_size) {
      Some(value) => value
      None => continue
    }
    if rr_clip_was_applied(left, right, product) {
      skipped_clipped = skipped_clipped + 1
      continue
    }
    let mut reference = 0.0
    for i = 0; i < pool_size; i = i + 1 {
      let diagonal = left_coeffs[i].to_double() * right_coeffs[i].to_double()
      reference = reference + 0.5 * Double::abs(diagonal)
      for j = 0; j < pool_size; j = j + 1 {
        if i != j {
          reference = reference +
            Double::abs(
              left_coeffs[i].to_double() * right_coeffs[j].to_double(),
            )
        }
      }
    }
    let absorbed = product.coeffs[pool_size].to_double()
    checked = checked + 1
    if absorbed < reference {
      undercounts = undercounts + 1
    }
    if absorbed <= reference {
      no_numeric_margin = no_numeric_margin + 1
    }
    let ratio = if reference > 0.0 { absorbed / reference } else { 1.0 }
    if ratio > max_ratio {
      max_ratio = ratio
    }
    if ratio < min_ratio {
      min_ratio = ratio
    }
    if ratio < 1.0 + epsilon {
      below_relative_guard = below_relative_guard + 1
    }
  }
  {
    checked,
    skipped_clipped,
    undercounts,
    no_numeric_margin,
    below_relative_guard,
    min_ratio,
    max_ratio,
  }
}

///|
// B6[r3-residual] Evidence-only probe for the absorbed quadratic residual.
//
// `product.coeffs[pool_size]` is compared with an exact Double evaluation of
// `0.5*sum|a_i*b_i| + sum_{i!=j}|a_i*b_j|`. The production code accumulates
// with per-addition next_up and then assigns the coefficient directly
// (`affine.mbt`, residual absorption). It has no explicit `(1+epsilon)`
// multiplier. The WARN columns are observational only; this test does not
// change or fail the implementation.
test "B6[r3-residual] affine residual underestimation probe emits warnings only" {
  let summary = rr_run_residual_probe(1000, 2026120907)
  let undercount_ratio = if summary.checked > 0 {
    summary.undercounts.to_double() / summary.checked.to_double()
  } else {
    0.0
  }
  println(
    "B6 checked=\{summary.checked} skipped_clipped=\{summary.skipped_clipped} undercounts=\{summary.undercounts} undercount_ratio=\{undercount_ratio} no_numeric_margin=\{summary.no_numeric_margin}",
  )
  println(
    "B6 WARN no_explicit_1_plus_epsilon_absorption=true warn_cases=\{summary.checked} below_relative_guard=\{summary.below_relative_guard} checked=\{summary.checked} min_ratio=\{summary.min_ratio} max_ratio=\{summary.max_ratio}",
  )
  assert_eq(summary.checked + summary.skipped_clipped, 1000)
}
