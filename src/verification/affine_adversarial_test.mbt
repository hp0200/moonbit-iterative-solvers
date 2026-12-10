///|
// WP-1: affine validity oracle.
//
// Float32 coefficients are lifted to Double for truth evaluation. A product of
// two Float32 values is exact in Double (24+24 <= 53 significand bits), and the
// sampled form values are accumulated in Double, so this oracle is stricter
// than the production Float envelope without requiring a big-integer package.
//
// Every structure binds one epsilon vector and reuses it for every occurrence
// of the same AffineForm. Re-sampling per occurrence would create independent
// noise and could hide correlation bugs.

///|
priv struct AaSearchSummary {
  structures : Int32
  samples : Int32
  hits : Int32
  fallback_detected : Int32
}

///|
fn aa_eval(form : @verification.AffineForm, epsilon : Array[Double]) -> Double {
  let mut value = form.center.to_double()
  for i = 0; i < form.coeffs.length(); i = i + 1 {
    value = value + form.coeffs[i].to_double() * epsilon[i]
  }
  value
}

///|
fn aa_shared_epsilon(
  seed : Int32,
  sample_index : Int32,
  size : Int32,
) -> Array[Double] {
  let epsilon : Array[Double] = Array::make(size, 0.0)
  for i = 0; i < size; i = i + 1 {
    epsilon[i] = rr_unit(seed, sample_index, i + 1)
  }
  epsilon
}

///|
fn aa_epsilon_text(epsilon : Array[Double]) -> String {
  let mut text = "["
  for i = 0; i < epsilon.length(); i = i + 1 {
    if i > 0 {
      text = text + ","
    }
    text = text + epsilon[i].to_string()
  }
  text + "]"
}

///|
fn aa_print_product_hit(
  family : Int32,
  seed : Int32,
  structure : Int32,
  sample : Int32,
  epsilon : Array[Double],
  left : @verification.AffineForm,
  right : @verification.AffineForm,
  concrete : @verification.Interval,
  truth : Double,
) -> Unit {
  let mut replay = ""
  for i = 0; i < epsilon.length(); i = i + 1 {
    if i > 0 {
      replay = replay + ","
    }
    replay = replay + epsilon[i].to_string()
  }
  println(
    "AA HIT family=\{family} seed=\{seed} structure=\{structure} sample=\{sample} epsilon=[\{replay}] left_center=\{left.center} right_center=\{right.center} left_coeffs=\{rr_float_array_text(left.coeffs)} right_coeffs=\{rr_float_array_text(right.coeffs)} truth=\{truth} interval=[\{concrete.lower},\{concrete.upper}]",
  )
}

///|
fn aa_product_search(
  family : Int32,
  structures : Int32,
  samples_per_structure : Int32,
  seed : Int32,
) -> AaSearchSummary {
  let mut samples : Int32 = 0
  let mut hits : Int32 = 0
  let mut fallback_detected : Int32 = 0
  for structure = 0; structure < structures; structure = structure + 1 {
    let pair = match rr_make_pair(family, seed, structure) {
      Some(value) => value
      None => continue
    }
    let (left, right) = pair
    let product = match rr_mul(left, right, left.coeffs.length()) {
      Some(value) => value
      None => continue
    }
    let concrete = match rr_concrete(product) {
      Some(value) => value
      None => continue
    }
    if rr_mul_hull_fallback_was_applied(left, right, product) {
      fallback_detected = fallback_detected + 1
    }
    for sample = 0; sample < samples_per_structure; sample = sample + 1 {
      let epsilon = aa_shared_epsilon(
        seed + structure * 17 + 5,
        sample * 3 + 1,
        left.coeffs.length(),
      )
      let truth = aa_eval(left, epsilon) * aa_eval(right, epsilon)
      samples = samples + 1
      if truth < concrete.lower.to_double() ||
        truth > concrete.upper.to_double() {
        hits = hits + 1
        if hits <= 3 {
          aa_print_product_hit(
            family, seed, structure, sample, epsilon, left, right, concrete, truth,
          )
        }
      }
    }
  }
  { structures, samples, hits, fallback_detected, }
}

///|
fn aa_power_search(
  structures : Int32,
  samples_per_structure : Int32,
  max_power : Int32,
  seed : Int32,
) -> AaSearchSummary {
  let mut samples : Int32 = 0
  let mut hits : Int32 = 0
  let mut fallback_detected : Int32 = 0
  for structure = 0; structure < structures; structure = structure + 1 {
    let pair = match rr_make_pair(4, seed, structure) {
      Some(value) => value
      None => continue
    }
    let (base, _unused) = pair
    let mut form = base
    for power = 1; power <= max_power; power = power + 1 {
      let multiplied = match form.mul(base, form.coeffs.length()) {
        Ok(value) => value
        Err(_) => break
      }
      if rr_mul_hull_fallback_was_applied(base, form, multiplied) {
        fallback_detected = fallback_detected + 1
      }
      form = multiplied
      let concrete = match rr_concrete(form) {
        Some(value) => value
        None => continue
      }
      for sample = 0; sample < samples_per_structure; sample = sample + 1 {
        let epsilon = aa_shared_epsilon(
          seed + structure * 19 + 7,
          sample * 5 + power,
          base.coeffs.length(),
        )
        let mut truth = 1.0
        for factor_index = 0
            factor_index <= power
            factor_index = factor_index + 1 {
          truth = truth * aa_eval(base, epsilon)
        }
        samples = samples + 1
        if truth < concrete.lower.to_double() ||
          truth > concrete.upper.to_double() {
          hits = hits + 1
          if hits <= 3 {
            println(
              "AA POWER HIT seed=\{seed} structure=\{structure} power=\{power + 1} sample=\{sample} epsilon=\{aa_epsilon_text(epsilon)} base_center=\{base.center} base_coeffs=\{rr_float_array_text(base.coeffs)} form_center=\{form.center} form_coeffs=\{rr_float_array_text(form.coeffs)} truth=\{truth} interval=[\{concrete.lower},\{concrete.upper}]",
            )
          }
        }
      }
    }
  }
  { structures, samples, hits, fallback_detected, }
}

///|
test "AA shared-symbol product 1e7 has zero enclosure misses" {
  let summary = aa_product_search(4, 1000, 10000, 2026120905)
  println(
    "AA product samples=\{summary.samples} hits=\{summary.hits} structures=\{summary.structures} fallback_detected=\{summary.fallback_detected}",
  )
  assert_true(summary.samples >= 10000000)
  assert_eq(summary.hits, 0)
}

///|
test "AA repeated self-multiplication keeps the shared-symbol enclosure" {
  let summary = aa_power_search(200, 100, 5, 2026121001)
  println(
    "AA power samples=\{summary.samples} hits=\{summary.hits} structures=\{summary.structures} fallback_detected=\{summary.fallback_detected}",
  )
  assert_true(summary.samples >= 100000)
  assert_eq(summary.hits, 0)
}

///|
test "AA same instance reuse does not add independent noise" {
  let epsilon = @verification.AffineForm::new(0.0, [1.0])
  let x = match epsilon {
    Ok(value) => value
    Err(_) => abort("shared-symbol form construction failed")
  }
  let square = match x.mul(x, 1) {
    Ok(value) => value
    Err(_) => abort("shared-symbol square failed")
  }
  let square_interval = match square.concrete() {
    Ok(value) => value
    Err(_) => abort("shared-symbol square concrete failed")
  }
  let x_interval = match x.concrete() {
    Ok(value) => value
    Err(_) => abort("shared-symbol concrete failed")
  }
  let naive = match x_interval.mul(x_interval) {
    Ok(value) => value
    Err(_) => abort("naive shared-symbol square failed")
  }
  let affine_width = square_interval.upper.to_double() -
    square_interval.lower.to_double()
  let naive_width = naive.upper.to_double() - naive.lower.to_double()
  let difference = match x.sub(x) {
    Ok(value) => value
    Err(_) => abort("shared-symbol subtraction failed")
  }
  let difference_interval = match difference.concrete() {
    Ok(value) => value
    Err(_) => abort("shared-symbol difference concrete failed")
  }
  println(
    "AA shared-reuse square_width=\{affine_width} naive_width=\{naive_width} difference=[\{difference_interval.lower},\{difference_interval.upper}]",
  )
  assert_true(square_interval.lower <= 0.0)
  assert_true(square_interval.upper >= 1.0)
  assert_true(affine_width < naive_width)
  assert_true(difference_interval.lower <= 0.0)
  assert_true(difference_interval.upper >= 0.0)
  assert_true(
    difference_interval.upper.to_double() -
    difference_interval.lower.to_double() <
    1.0e-6,
  )
}
