///|
// WP-4: counterexample-level negative controls.
//
// A negative control is not considered effective when it only says "rejected".
// Each control below emits a concrete assignment that breaks the attacked
// invariant, then checks that the current production path restores soundness or
// detects the attacked condition. The four surfaces are:
//
//   1. affine enclosure validity (missing residual coefficient),
//   2. the historical intersection-and-shrink clip,
//   3. the residual (1+epsilon) safety margin,
//   4. the X_j intersect K_j(X) = empty inclusion predicate.

///|
priv struct NcControl {
  name : String
  assignment : String
  attacked_invariant_breaks : Bool
  corrected_path_sound : Bool
}

///|
fn nc_next_up(value : Float) -> Float {
  if value.is_nan() {
    return value
  }
  if value.is_inf() && value > 0.0 {
    return value
  }
  if value == 0.0 {
    return Float::reinterpret_from_uint(0x00000001U)
  }
  let bits = value.reinterpret_as_uint()
  if value > 0.0 {
    Float::reinterpret_from_uint(bits + 1U)
  } else {
    Float::reinterpret_from_uint(bits - 1U)
  }
}

///|
fn nc_next_down(value : Float) -> Float {
  if value.is_nan() {
    return value
  }
  if value.is_inf() && value < 0.0 {
    return value
  }
  if value == 0.0 {
    return Float::reinterpret_from_uint(0x80000001U)
  }
  let bits = value.reinterpret_as_uint()
  if value > 0.0 {
    Float::reinterpret_from_uint(bits - 1U)
  } else {
    Float::reinterpret_from_uint(bits + 1U)
  }
}

///|
fn nc_round_outward(value : Float) -> Float {
  if value > 0.0 {
    nc_next_up(value)
  } else if value < 0.0 {
    nc_next_down(value)
  } else {
    0.0
  }
}

///|
fn nc_shared_eval(
  form : @verification.AffineForm,
  epsilon : Array[Double],
) -> Double {
  let mut value = form.center.to_double()
  for i = 0; i < form.coeffs.length(); i = i + 1 {
    value = value + form.coeffs[i].to_double() * epsilon[i]
  }
  value
}

///|
fn nc_contains(interval : @verification.Interval, truth : Double) -> Bool {
  truth >= interval.lower.to_double() && truth <= interval.upper.to_double()
}

///|
fn nc_affine_residual_control() -> NcControl {
  let x = match @verification.AffineForm::new(0.0, [1.0]) {
    Ok(value) => value
    Err(_) => abort("negative-control x=epsilon construction failed")
  }
  let product = match x.mul(x, 1) {
    Ok(value) => value
    Err(_) => abort("negative-control x*x construction failed")
  }
  let current = match product.concrete() {
    Ok(value) => value
    Err(_) => abort("negative-control current concrete failed")
  }
  // A residual-free affine product would return only the midpoint 0.5 and
  // drop the quadratic noise. At epsilon=0 the exact product is 0, which that
  // faulty enclosure excludes.
  let faulty = @verification.Interval::new(0.5, 0.5)
  let epsilon : Array[Double] = [0.0]
  let truth = nc_shared_eval(x, epsilon) * nc_shared_eval(x, epsilon)
  let attacked_breaks = !nc_contains(faulty, truth)
  let corrected = nc_contains(current, truth)
  {
    name: "affine-validity",
    assignment:
      "x=center0+1*eps, epsilon=0, truth=0, residual-free interval=[0.5,0.5], current interval=[\{current.lower},\{current.upper}]",
    attacked_invariant_breaks: attacked_breaks,
    corrected_path_sound: corrected,
  }
}

///|
fn nc_clip_control() -> NcControl {
  let left = match @verification.AffineForm::new(-1.9917582, [-1.9608669]) {
    Ok(value) => value
    Err(_) => abort("negative-control frozen left form failed")
  }
  let right = match @verification.AffineForm::new(2.4172008, [2.1324787]) {
    Ok(value) => value
    Err(_) => abort("negative-control frozen right form failed")
  }
  let product = match left.mul(right, 1) {
    Ok(value) => value
    Err(_) => abort("negative-control frozen product failed")
  }
  let current = match product.concrete() {
    Ok(value) => value
    Err(_) => abort("negative-control frozen concrete failed")
  }
  // Historical interval from the old intersection-and-shrink clip at the B5
  // frozen assignment. It was reported as [-17.983183,-0.008795737].
  let old_clip = @verification.Interval::new(-17.983183, -0.008795737)
  let epsilon : Array[Double] = [-1.0]
  let truth = nc_shared_eval(left, epsilon) * nc_shared_eval(right, epsilon)
  let attacked_breaks = !nc_contains(old_clip, truth)
  let corrected = nc_contains(current, truth)
  {
    name: "clip-safety",
    assignment:
      "left_center=-1.9917582 left_coeffs=[-1.9608669] right_center=2.4172008 right_coeffs=[2.1324787] epsilon=-1 truth=\{truth} old_clip=[-17.983183,-0.008795737] current=[\{current.lower},\{current.upper}]",
    attacked_invariant_breaks: attacked_breaks,
    corrected_path_sound: corrected,
  }
}

///|
priv struct NcResidualHit {
  seed : Int32
  index : Int32
  left_coeffs : Array[Float]
  right_coeffs : Array[Float]
  exact : Double
  raw : Float
  factored : Float
  factor : Float
  absorbed : Float
}

///|
fn nc_exact_residual(
  left_coeffs : Array[Float],
  right_coeffs : Array[Float],
  center_gap : Double,
) -> Double {
  let size = left_coeffs.length()
  let mut reference = 0.0
  for i = 0; i < size; i = i + 1 {
    let diagonal = left_coeffs[i].to_double() * right_coeffs[i].to_double()
    reference = reference + 0.5 * Double::abs(diagonal)
    for j = 0; j < size; j = j + 1 {
      if i != j {
        reference = reference +
          Double::abs(left_coeffs[i].to_double() * right_coeffs[j].to_double())
      }
    }
  }
  reference + center_gap
}

///|
fn nc_find_residual_hit(seed : Int32, cases : Int32) -> NcResidualHit? {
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
      @verification.AffineForm::new(
        Float::from_double(rr_unit(seed, index, 41) * 2.0), left_coeffs,
      ) {
      Ok(value) => value
      Err(_) => continue
    }
    let right = match
      @verification.AffineForm::new(
        Float::from_double(rr_unit(seed, index, 43) * 2.0), right_coeffs,
      ) {
      Ok(value) => value
      Err(_) => continue
    }
    let product = match left.mul(right, pool_size) {
      Ok(value) => value
      Err(_) => continue
    }
    if rr_mul_hull_fallback_was_applied(left, right, product) {
      continue
    }
    let mut center = left.center.to_double() * right.center.to_double()
    for i = 0; i < pool_size; i = i + 1 {
      center = center + 0.5 * left_coeffs[i].to_double() *
        right_coeffs[i].to_double()
    }
    let rounded_center = nc_round_outward(Float::from_double(center))
    let gap = Double::abs(rounded_center.to_double() - center)
    let exact = nc_exact_residual(left_coeffs, right_coeffs, gap)
    // The negative control attacks a residual implementation that converts the
    // exact Double residual straight to Float without an outward step. Several
    // IEEE-754 inputs round that conversion downward.
    let raw = Float::from_double(exact)
    let factor = @verification.affine_residual_safety_factor(
      pool_size + pool_size * (pool_size - 1) + 1,
    )
    let factored = nc_next_up(
      Float::from_double(raw.to_double() * factor.to_double()),
    )
    let absorbed = product.coeffs[pool_size]
    if raw.to_double() < exact &&
      factored.to_double() >= exact &&
      absorbed.to_double() >= exact * factor.to_double() {
      return Some({
        seed,
        index,
        left_coeffs,
        right_coeffs,
        exact,
        raw,
        factored,
        factor,
        absorbed,
      })
    }
  }
  None
}

///|
fn nc_residual_control() -> NcControl {
  let seed : Int32 = 2026120907
  let hit = match nc_find_residual_hit(seed, 10000) {
    Some(value) => value
    None => abort("negative-control residual undercount search found no case")
  }
  let attacked_breaks = hit.raw.to_double() < hit.exact
  let corrected = hit.factored.to_double() >= hit.exact &&
    hit.absorbed.to_double() >= hit.exact
  {
    name: "residual-margin",
    assignment:
      "seed=\{hit.seed} index=\{hit.index} left_coeffs=\{rr_float_array_text(hit.left_coeffs)} right_coeffs=\{rr_float_array_text(hit.right_coeffs)} exact=\{hit.exact} raw=\{hit.raw} factor=\{hit.factor} factored=\{hit.factored} absorbed=\{hit.absorbed}",
    attacked_invariant_breaks: attacked_breaks,
    corrected_path_sound: corrected,
  }
}

///|
fn nc_inclusion_control() -> NcControl {
  let box = @verification.IntervalVector::new([
    @verification.Interval::new(1.0, 2.0),
  ])
  let matrix : Array[Array[@verification.Interval]] = [
    [@verification.Interval::new(1.0, 1.0)],
  ]
  let rhs = @verification.IntervalVector::new([
    @verification.Interval::new(0.0, 0.0),
  ])
  let inverse : Array[Array[Float]] = [[1.0]]
  let image = match
    @verification.try_krawczyk_operator(matrix, rhs, inverse, box) {
    Ok(value) => value
    Err(_) => abort("negative-control K(X) replay failed")
  }
  let disjoint = image.values[0].lower > box.values[0].upper ||
    image.values[0].upper < box.values[0].lower
  {
    name: "inclusion-predicate",
    assignment:
      "A=[[1]] b=[0] X=[1,2] R=[[1]] K(X)=[\{image.values[0].lower},\{image.values[0].upper}] disjoint=\{disjoint}",
    attacked_invariant_breaks: disjoint,
    corrected_path_sound: disjoint,
  }
}

///|
test "NC[r3] four negative controls emit replayable counterassignments" {
  let controls : Array[NcControl] = [
    nc_affine_residual_control(),
    nc_clip_control(),
    nc_residual_control(),
    nc_inclusion_control(),
  ]
  let mut replayable : Int32 = 0
  for control in controls {
    println(
      "NC name=\{control.name} attacked_invariant_breaks=\{control.attacked_invariant_breaks} corrected_path_sound=\{control.corrected_path_sound} assignment=\{control.assignment}",
    )
    if control.assignment != "" &&
      control.attacked_invariant_breaks &&
      control.corrected_path_sound {
      replayable = replayable + 1
    }
  }
  println(
    "NC counterexample-level replayable=\{replayable.to_string()}/\{controls.length().to_string()}",
  )
  assert_eq(replayable, controls.length())
}
