///|
// P3 corpus registry.
//
// The registry is the single audit-facing list of long-running corpus families.
// Each entry carries the fixed CI seed, the CI command, and the expanded
// nightly command. The runners below are deterministic for a given seed.

///|
priv struct CorpusCallerSummary {
  seed : Int32
  cases : Int32
  false_kills : Int32
  replayable_assignments : Int32
  first_assignment : String
}

///|
priv struct CorpusRelatedSummary {
  product_seed : Int32
  power_seed : Int32
  product : AaSearchSummary
  power : AaSearchSummary
  product_samples : Int32
  product_hits : Int32
  power_samples : Int32
  power_hits : Int32
  fallback_active : Int32
  fallback_witness : String
}

///|
priv struct CorpusRegistryEntry {
  name : String
  ci_seed : Int32
  ci_command : String
  nightly_command : String
}

///|
priv struct CorpusKappaSummary {
  seed : Int32
  samples : Int32
  invalid_cases : Int32
  invalid_bound_issued : Int32
  unsafe_accepts : Int32
  replayable_assignments : Int32
  first_assignment : String
}

///|
/// Deterministic kappa singular/non-convergent corpus. Cases 0 and 1 violate
/// the Neumann contract (`||I - A R|| >= 1`); the third mode is a finite
/// control that keeps the generator from reporting only negative cases.
fn corpus_kappa_singular(seed : Int32, count : Int32) -> CorpusKappaSummary {
  let mut samples : Int32 = 0
  let mut invalid_cases : Int32 = 0
  let mut invalid_bound_issued : Int32 = 0
  let mut unsafe_accepts : Int32 = 0
  let mut replayable_assignments : Int32 = 0
  let mut first_assignment = ""
  let mut inverse : Array[Array[Float]] = [[0.0, 0.0], [0.0, 0.0]]
  for index = 0; index < count; index = index + 1 {
    let mode = (index + seed) % 3
    let matrix : Array[Array[Float]] = if mode == 0 {
      [[1.0, 1.0], [1.0, 1.0]]
    } else if mode == 1 {
      [[1.0, 0.0], [0.0, 1.0]]
    } else {
      [[2.0, 0.0], [0.0, 4.0]]
    }
    inverse = if mode == 0 {
      [[1.0, 0.0], [0.0, 1.0]]
    } else if mode == 1 {
      [[0.0, 0.0], [0.0, 0.0]]
    } else {
      [[0.5, 0.0], [0.0, 0.25]]
    }
    let exact : Array[Float] = if mode == 0 {
      [0.5, 0.5]
    } else if mode == 1 {
      [1.0, 2.0]
    } else {
      [1.0, 2.0]
    }
    let rhs = jt_matvec(matrix, exact)
    let candidate : Array[Float] = [exact[0] + 1.0e-4, exact[1]]
    let tolerance : Float = 1.0e-2
    let invalid = mode == 0 || mode == 1
    if invalid {
      invalid_cases = invalid_cases + 1
      match
        @verification.KBoundEnclosureCertificate::issue(
          matrix, rhs, candidate, inverse, tolerance,
        ) {
        Option::Some(_) => invalid_bound_issued = invalid_bound_issued + 1
        Option::None => ()
      }
    }
    let report = @verification.verify_solution_with_credibility(
      matrix,
      rhs,
      candidate,
      inverse_approx=inverse,
      tolerance~,
    )
    if report.verdict.is_no_contradiction_found() {
      match report.certificate {
        Option::Some(_) => ()
        Option::None => unsafe_accepts = unsafe_accepts + 1
      }
    }
    let matrix_first = rr_float_array_text(matrix[0])
    let matrix_second = rr_float_array_text(matrix[1])
    let inverse_first = rr_float_array_text(inverse[0])
    let inverse_second = rr_float_array_text(inverse[1])
    let assignment = "seed=\{seed} index=\{index} mode=\{mode} A=[\{matrix_first};\{matrix_second}] b=\{rr_float_array_text(rhs)} x_hat=\{rr_float_array_text(candidate)} inverse=[\{inverse_first};\{inverse_second}] invalid=\{invalid}"
    if first_assignment == "" {
      first_assignment = assignment
    }
    replayable_assignments = replayable_assignments + 1
    samples = samples + 1
  }
  {
    seed,
    samples,
    invalid_cases,
    invalid_bound_issued,
    unsafe_accepts,
    replayable_assignments,
    first_assignment,
  }
}

///|
fn corpus_caller_adversarial(
  seed : Int32,
  count : Int32,
) -> CorpusCallerSummary {
  let diagonals : Array[Float] = [1.0, 1.5, 2.0, 3.0]
  let exact_values : Array[Float] = [-1.0, 0.5, 2.0]
  let shifts : Array[Float] = [5.0e-4, 1.0e-3, 2.0e-3]
  let holes : Array[Float] = [0.25, 0.5, 0.75]
  let widths : Array[Float] = [1.5, 2.0, 2.5]
  let mut cases : Int32 = 0
  let mut false_kills : Int32 = 0
  let mut replayable_assignments : Int32 = 0
  let mut first_assignment = ""
  for index = 0; index < count; index = index + 1 {
    let mix = index + seed % 997
    let first = diagonals[mix % diagonals.length()]
    let second = diagonals[(mix + 3) % diagonals.length()]
    let matrix = jt_diag_matrix([first, second])
    let inverse = jt_diag_inverse([first, second])
    let exact : Array[Float] = [
      exact_values[mix % exact_values.length()],
      exact_values[(mix + 1) % exact_values.length()],
    ]
    let rhs = jt_matvec(matrix, exact)
    let shift = shifts[mix % shifts.length()]
    let candidate : Array[Float] = [exact[0] + shift, exact[1] + shift]
    let hole = mix % 2
    let gap = holes[mix / 2 % holes.length()]
    let width = widths[mix / 3 % widths.length()]
    let box_values : Array[@verification.Interval] = Array::make(
      2,
      @verification.Interval::new(0.0, 0.0),
    )
    for i = 0; i < 2; i = i + 1 {
      if i == hole {
        box_values[i] = @verification.Interval::new(
          exact[i] + gap * shift,
          exact[i] + (gap + 1.5) * shift,
        )
      } else {
        box_values[i] = @verification.Interval::new(
          exact[i] - width * shift,
          exact[i] + width * shift,
        )
      }
    }
    let box = @verification.IntervalVector::new(box_values)
    let true_error = jt_error_inf(candidate, exact)
    let tolerance : Float = 1.0e-2
    let judgment = @verification.judge(
      matrix,
      rhs,
      candidate,
      tolerance~,
      inverse_approx=inverse,
      initial_box=box,
    )
    let observed = jt_observe_judgment(
      judgment, matrix, rhs, candidate, true_error, tolerance, false,
    )
    false_kills = false_kills + observed.5
    let assignment = "seed=\{seed} index=\{index} shift=\{shift} hole=\{hole} gap=\{gap} width=\{width} A=[\{rr_float_array_text([first, 0.0])},\{rr_float_array_text([0.0, second])}] b=\{rr_float_array_text(rhs)} x_hat=\{rr_float_array_text(candidate)} box=[[\{box_values[0].lower},\{box_values[0].upper}],[\{box_values[1].lower},\{box_values[1].upper}]]"
    if first_assignment == "" {
      first_assignment = assignment
    }
    replayable_assignments = replayable_assignments + 1
    cases = cases + 1
  }
  { seed, cases, false_kills, replayable_assignments, first_assignment, }
}

///|
fn corpus_related_fallback_witness() -> String {
  let left = match @verification.AffineForm::new(-1.9917582, [-1.9608669]) {
    Ok(value) => value
    Err(_) => abort("corpus fallback left form construction failed")
  }
  let right = match @verification.AffineForm::new(2.4172008, [2.1324787]) {
    Ok(value) => value
    Err(_) => abort("corpus fallback right form construction failed")
  }
  let product = match left.mul(right, 1) {
    Ok(value) => value
    Err(_) => abort("corpus fallback product failed")
  }
  let current = match product.concrete() {
    Ok(value) => value
    Err(_) => abort("corpus fallback concrete failed")
  }
  let epsilon : Array[Double] = [-1.0]
  let truth = nc_shared_eval(left, epsilon) * nc_shared_eval(right, epsilon)
  let deviation = if truth < current.lower.to_double() {
    current.lower.to_double() - truth
  } else if truth > current.upper.to_double() {
    truth - current.upper.to_double()
  } else {
    0.0
  }
  let fallback = rr_mul_hull_fallback_was_applied(left, right, product)
  "fallback_applied=\{fallback} left_center=-1.9917582 left_coeffs=[-1.9608669] right_center=2.4172008 right_coeffs=[2.1324787] epsilon=-1 truth=\{truth} interval=[\{current.lower},\{current.upper}] envelope_deviation=\{deviation}"
}

///|
fn corpus_related_symbols(
  product_seed : Int32,
  power_seed : Int32,
  product_structures : Int32,
  product_samples_per_structure : Int32,
  power_structures : Int32,
  power_samples_per_structure : Int32,
  max_power : Int32,
) -> CorpusRelatedSummary {
  let product = aa_product_search(
    4, product_structures, product_samples_per_structure, product_seed,
  )
  let power = aa_power_search(
    power_structures, power_samples_per_structure, max_power, power_seed,
  )
  {
    product_seed,
    power_seed,
    product,
    power,
    product_samples: product.samples,
    product_hits: product.hits,
    power_samples: power.samples,
    power_hits: power.hits,
    fallback_active: product.fallback_detected + power.fallback_detected,
    fallback_witness: corpus_related_fallback_witness(),
  }
}

///|
fn corpus_registry() -> Array[CorpusRegistryEntry] {
  [
    {
      name: "caller-adversarial",
      ci_seed: 2026121001,
      ci_command: "moon test src/verification/corpus_registry_test.mbt --no-parallelize --filter \"RA corpus registry*\"",
      nightly_command: "moon test src/verification/corpus_registry_test.mbt --include-skipped --no-parallelize --filter \"Nightly caller*\"",
    },
    {
      name: "related-symbols",
      ci_seed: 2026120905,
      ci_command: "moon test src/verification/corpus_registry_test.mbt --no-parallelize --filter \"RA corpus registry*\"",
      nightly_command: "moon test src/verification/corpus_registry_test.mbt --include-skipped --no-parallelize --filter \"Nightly related*\"",
    },
    {
      name: "kappa-singular",
      ci_seed: 2026121002,
      ci_command: "moon test src/verification/corpus_registry_test.mbt --no-parallelize --filter \"RA corpus registry*\"",
      nightly_command: "moon test src/verification/corpus_registry_test.mbt --include-skipped --no-parallelize --filter \"Nightly kappa*\"",
    },
  ]
}

///|
test "RA corpus registry exposes three replayable families" {
  let registry = corpus_registry()
  println("CORPUS registry families=\{registry.length()}")
  assert_eq(registry.length(), 3)
  assert_true(registry[0].name == "caller-adversarial")
  assert_true(registry[1].name == "related-symbols")
  assert_true(registry[2].name == "kappa-singular")
  for entry in registry {
    println(
      "CORPUS family=\{entry.name} seed=\{entry.ci_seed} ci=\{entry.ci_command} nightly=\{entry.nightly_command}",
    )
    assert_true(entry.ci_command.contains("moon test"))
    assert_true(entry.nightly_command.contains("--include-skipped"))
  }
  let caller = corpus_caller_adversarial(2026121001, 240)
  println(
    "CORPUS caller seed=\{caller.seed} cases=\{caller.cases} false_kills=\{caller.false_kills} assignments=\{caller.replayable_assignments}",
  )
  println("CORPUS caller assignment=\{caller.first_assignment}")
  assert_eq(caller.cases, 240)
  assert_eq(caller.false_kills, 0)
  assert_eq(caller.replayable_assignments, 240)
  assert_true(caller.first_assignment != "")
  let related = corpus_related_symbols(
    2026120905, 2026121001, 1000, 10000, 200, 100, 5,
  )
  println(
    "CORPUS related product=\{related.product_samples}/\{related.product_hits} power=\{related.power_samples}/\{related.power_hits} fallback=\{related.fallback_active}",
  )
  println(
    "CORPUS related seeds product=\{related.product_seed} power=\{related.power_seed} witness=\{related.fallback_witness}",
  )
  assert_eq(related.product_samples, 10000000)
  assert_eq(related.product_hits, 0)
  assert_eq(related.power_samples, 100000)
  assert_eq(related.power_hits, 0)
  assert_eq(related.fallback_active, 1779)
  assert_true(related.fallback_witness != "")
  let kappa = corpus_kappa_singular(2026121002, 240)
  println(
    "CORPUS kappa seed=\{kappa.seed} samples=\{kappa.samples} invalid=\{kappa.invalid_cases} invalid_certificates=\{kappa.invalid_bound_issued} unsafe_accepts=\{kappa.unsafe_accepts} assignments=\{kappa.replayable_assignments}",
  )
  println("CORPUS kappa assignment=\{kappa.first_assignment}")
  assert_eq(kappa.samples, 240)
  assert_true(kappa.invalid_cases > 0)
  assert_eq(kappa.invalid_bound_issued, 0)
  assert_eq(kappa.unsafe_accepts, 0)
  assert_eq(kappa.replayable_assignments, kappa.samples)
  assert_true(kappa.first_assignment != "")
}

///|
#skip("nightly full corpus; run with --include-skipped and the Nightly filter")
test "Nightly caller adversarial expanded corpus" {
  let summary = corpus_caller_adversarial(2026121001, 2400)
  println(
    "CORPUS NIGHTLY caller cases=\{summary.cases} false_kills=\{summary.false_kills}",
  )
  assert_eq(summary.cases, 2400)
  assert_eq(summary.false_kills, 0)
  assert_eq(summary.replayable_assignments, summary.cases)
}

///|
#skip("nightly full corpus; run with --include-skipped and the Nightly filter")
test "Nightly related-symbol expanded corpus" {
  let summary = corpus_related_symbols(
    2026120905, 2026121001, 5000, 10000, 2000, 100, 5,
  )
  println(
    "CORPUS NIGHTLY related product=\{summary.product_samples}/\{summary.product_hits} power=\{summary.power_samples}/\{summary.power_hits} fallback=\{summary.fallback_active}",
  )
  assert_eq(summary.product_samples, 50000000)
  assert_eq(summary.product_hits, 0)
  assert_eq(summary.power_samples, 1000000)
  assert_eq(summary.power_hits, 0)
}

///|
#skip("nightly full corpus; run with --include-skipped and the Nightly filter")
test "Nightly kappa singular expanded corpus" {
  let summary = corpus_kappa_singular(2026121002, 2400)
  println(
    "CORPUS NIGHTLY kappa samples=\{summary.samples} invalid=\{summary.invalid_cases} invalid_certificates=\{summary.invalid_bound_issued} unsafe_accepts=\{summary.unsafe_accepts}",
  )
  assert_eq(summary.samples, 2400)
  assert_eq(summary.invalid_bound_issued, 0)
  assert_eq(summary.unsafe_accepts, 0)
  assert_eq(summary.replayable_assignments, summary.samples)
}
