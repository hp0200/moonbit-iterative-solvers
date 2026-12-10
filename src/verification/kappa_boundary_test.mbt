///|
priv struct KappaBoundarySummary {
  checked : Int32
  violations : Int32
}

///|
fn kappa_boundary_probe() -> KappaBoundarySummary {
  let matrix : Array[Array[Float]] = [[2.0, 0.0], [0.0, 4.0]]
  let inverse : Array[Array[Float]] = [[0.5, 0.0], [0.0, 0.25]]
  let rhs : Array[Float] = [4.0, 8.0]
  let candidate : Array[Float] = [2.0, 2.0]
  let maximum = Float::reinterpret_from_int(0x7F7FFFFF)
  let positive_infinity = Float::reinterpret_from_int(0x7F800000)
  let negative_infinity = Float::reinterpret_from_int(0xFF800000)
  let nan = Float::reinterpret_from_int(0x7FC00000)
  let kappas : Array[(Float, Bool, String)] = [
    (0.0, false, "kappa=0"),
    (1.0, true, "kappa=1 finite"),
    (positive_infinity, false, "kappa=+inf"),
    (negative_infinity, false, "kappa=-inf"),
    (nan, false, "kappa=nan"),
  ]
  let mut checked : Int32 = 0
  let mut violations : Int32 = 0
  for item in kappas {
    let (kappa, should_hold, label) = item
    let details = @verification.strict_error_upper_bound_details(
      matrix, rhs, candidate, inverse, kappa,
    )
    let held = match details {
      Option::Some(_) => should_hold
      Option::None => !should_hold
    }
    if !held {
      violations = violations + 1
    }
    println("WP-I boundary \{label} expectation_holds=\{held}")
    checked = checked + 1
  }
  let zero_inverse : Array[Array[Float]] = [[0.0, 0.0], [0.0, 0.0]]
  let nonconvergent = match
    @verification.compute_kappa_upper(matrix, zero_inverse) {
    Option::Some(_) => false
    Option::None => true
  }
  if !nonconvergent {
    violations = violations + 1
  }
  checked = checked + 1
  let singular_matrix : Array[Array[Float]] = [[1.0, 1.0], [1.0, 1.0]]
  let identity : Array[Array[Float]] = [[1.0, 0.0], [0.0, 1.0]]
  let singular = match
    @verification.compute_kappa_upper(singular_matrix, identity) {
    Option::Some(_) => false
    Option::None => true
  }
  if !singular {
    violations = violations + 1
  }
  checked = checked + 1
  let huge_matrix : Array[Array[Float]] = [[maximum, 0.0], [0.0, 1.0]]
  let huge = match @verification.compute_kappa_upper(huge_matrix, identity) {
    Option::Some(_) => false
    Option::None => true
  }
  if !huge {
    violations = violations + 1
  }
  checked = checked + 1
  println(
    "WP-I boundary checked=\{checked} violations=\{violations} nonconvergent=\{nonconvergent} singular=\{singular} overflow_rejected=\{huge}",
  )
  { checked, violations, }
}

///|
test "WP-I kappa boundary exhaustive probe has zero violations" {
  let summary = kappa_boundary_probe()
  assert_eq(summary.violations, 0)
  assert_true(summary.checked >= 8)
}

///|
priv struct KappaNegativeControl {
  name : String
  assignment : String
  attacked_invariant_breaks : Bool
  corrected_path_sound : Bool
}

///|
fn kappa_negative_controls() -> Array[KappaNegativeControl] {
  let maximum = Float::reinterpret_from_int(0x7F7FFFFF)
  let overflow_bound = @verification.kappa_absolute_error_upper(0.99, maximum)
  let overflow_control : KappaNegativeControl = {
    name: "kappa-product-overflow",
    assignment: "relative=0.99 candidate_norm=\{maximum} absolute=\{overflow_bound} threshold=0.01",
    attacked_invariant_breaks: overflow_bound > 0.01,
    corrected_path_sound: overflow_bound.is_inf() && overflow_bound > 0.01,
  }
  let identity : Array[Array[Float]] = [[1.0, 0.0], [0.0, 1.0]]
  let zero_inverse : Array[Array[Float]] = [[0.0, 0.0], [0.0, 0.0]]
  let nonconvergent = match
    @verification.compute_kappa_upper(identity, zero_inverse) {
    Option::Some(_) => false
    Option::None => true
  }
  let neumann_control : KappaNegativeControl = {
    name: "kappa-neumann-nonconvergence",
    assignment: "A=I R=0 ||I-A R||=1 faulty_finite=1.0 kappa_upper=none",
    attacked_invariant_breaks: nonconvergent,
    corrected_path_sound: nonconvergent,
  }
  let singular_matrix : Array[Array[Float]] = [[1.0, 1.0], [1.0, 1.0]]
  let singular = match
    @verification.compute_kappa_upper(singular_matrix, identity) {
    Option::Some(_) => false
    Option::None => true
  }
  let singular_control : KappaNegativeControl = {
    name: "kappa-inverse-singular",
    assignment: "A=[[1,1],[1,1]] R=I faulty_finite=2.0 kappa_upper=none",
    attacked_invariant_breaks: singular,
    corrected_path_sound: singular,
  }
  let matrix : Array[Array[Float]] = [[1.0, 0.0], [0.0, 1.0e-4]]
  let inverse : Array[Array[Float]] = [[1.0, 0.0], [0.0, 1.0e4]]
  let exact : Array[Float] = [1.0e-6, 1.0e-6]
  let rhs = kb_matvec(matrix, exact)
  let candidate : Array[Float] = [0.03, 1.0e-4]
  let box = @verification.IntervalVector::new([
    @verification.Interval::new(2.0, 4.0),
    @verification.Interval::new(2.0, 4.0),
  ])
  let tolerance : Float = 0.2
  let report = @verification.verify_solution_with_credibility(
    matrix,
    rhs,
    candidate,
    inverse_approx=inverse,
    initial_box=box,
    tolerance~,
  )
  let lower_advice = match report.advice {
    Option::Some(value) => value.message.contains("κ 严格相对误差下界")
    Option::None => false
  }
  let lower_control : KappaNegativeControl = {
    name: "kappa-lower-misuse",
    assignment: "A=[[1,0],[0,1e-4]] b=\{rr_float_array_text(rhs)} x_hat=\{rr_float_array_text(candidate)} true_error=0.029999 tolerance=0.2 lower>threshold; advisory-only",
    attacked_invariant_breaks: lower_advice,
    corrected_path_sound: lower_advice && !report.verdict.is_rejected(),
  }
  [overflow_control, neumann_control, singular_control, lower_control]
}

///|
test "WP-I kappa negative controls are assignment-level" {
  let controls = kappa_negative_controls()
  let mut replayable : Int32 = 0
  for control in controls {
    println(
      "NC-KAPPA name=\{control.name} attacked_invariant_breaks=\{control.attacked_invariant_breaks} corrected_path_sound=\{control.corrected_path_sound} assignment=\{control.assignment}",
    )
    if control.assignment != "" &&
      control.attacked_invariant_breaks &&
      control.corrected_path_sound {
      replayable = replayable + 1
    }
  }
  println(
    "NC-KAPPA counterexample-level replayable=\{replayable}/\{controls.length()}",
  )
  assert_eq(controls.length(), 4)
  assert_eq(replayable, controls.length())
}
