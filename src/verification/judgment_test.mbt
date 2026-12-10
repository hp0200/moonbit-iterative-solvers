///|
priv struct JtInvariantSummary {
  cases : Int32
  refutations : Int32
  enclosures : Int32
  advices : Int32
  unproven_terminal : Int32
  misaligned_paths : Int32
  malicious_box_cases : Int32
  malicious_box_false_kills : Int32
}

///|
fn jt_diag_matrix(diagonal : Array[Float]) -> Array[Array[Float]] {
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
fn jt_diag_inverse(diagonal : Array[Float]) -> Array[Array[Float]] {
  let n = diagonal.length()
  let inverse : Array[Array[Float]] = Array::make(n, [])
  for i = 0; i < n; i = i + 1 {
    let row : Array[Float] = Array::make(n, 0.0)
    row[i] = 1.0 / diagonal[i]
    inverse[i] = row
  }
  inverse
}

///|
fn jt_matvec(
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
fn jt_error_inf(left : Array[Float], right : Array[Float]) -> Float {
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
fn jt_observe_judgment(
  judgment : @verification.Judgment,
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  candidate : Array[Float],
  true_error : Float,
  tolerance : Float,
  permit_refutation : Bool,
) -> (Int32, Int32, Int32, Int32, Int32, Int32) {
  let mut refutations : Int32 = 0
  let mut enclosures : Int32 = 0
  let mut advices : Int32 = 0
  let mut unproven : Int32 = 0
  let mut misaligned : Int32 = 0
  let mut false_kills : Int32 = 0
  match judgment {
    Proven(proof) => {
      if !proof.verify(matrix, rhs, candidate) {
        unproven = 1
      }
      match proof {
        Refutation(_) => {
          refutations = 1
          if !permit_refutation {
            false_kills = 1
          }
          if proof.claim() != @verification.refutation_claim ||
            !(true_error > tolerance) {
            misaligned = 1
          }
        }
        Enclosure(value) => {
          enclosures = 1
          let claim_aligned = match value.acceptance.kappa_bound {
            Option::Some(kappa) =>
              proof.claim() == @verification.kappa_bound_claim &&
              kappa.absolute_error_upper <= kappa.threshold
            Option::None => proof.claim() == @verification.enclosure_claim
          }
          if !claim_aligned || true_error > tolerance {
            misaligned = 1
          }
        }
      }
    }
    NotVerifiable(_) => advices = 1
  }
  (refutations, enclosures, advices, unproven, misaligned, false_kills)
}

///|
fn jt_run_invariant_corpus() -> JtInvariantSummary {
  let diagonals : Array[Float] = [1.0, 1.5, 2.0, 3.0]
  let exact_values : Array[Float] = [-1.0, 0.5, 2.0]
  let mut cases : Int32 = 0
  let mut refutations : Int32 = 0
  let mut enclosures : Int32 = 0
  let mut advices : Int32 = 0
  let mut unproven_terminal : Int32 = 0
  let mut misaligned_paths : Int32 = 0
  let mut malicious_box_cases : Int32 = 0
  let mut malicious_box_false_kills : Int32 = 0

  // Near-true candidates: the only terminal proof should be an enclosure.
  for index = 0; index < 120; index = index + 1 {
    let first = diagonals[index % diagonals.length()]
    let second = diagonals[(index + 1) % diagonals.length()]
    let matrix = jt_diag_matrix([first, second])
    let exact : Array[Float] = [
      exact_values[index % exact_values.length()],
      exact_values[(index + 1) % exact_values.length()],
    ]
    let rhs = jt_matvec(matrix, exact)
    let candidate : Array[Float] = [exact[0] + 1.0e-7, exact[1] - 5.0e-8]
    let true_error = jt_error_inf(candidate, exact)
    let tolerance : Float = 1.0e-5
    let judgment = @verification.judge(matrix, rhs, candidate, tolerance~)
    let observed = jt_observe_judgment(
      judgment, matrix, rhs, candidate, true_error, tolerance, true,
    )
    cases = cases + 1
    refutations = refutations + observed.0
    enclosures = enclosures + observed.1
    advices = advices + observed.2
    unproven_terminal = unproven_terminal + observed.3
    misaligned_paths = misaligned_paths + observed.4
  }

  // Far candidates: the only terminal proof should be a refutation.
  for index = 0; index < 120; index = index + 1 {
    let first = diagonals[index % diagonals.length()]
    let second = diagonals[(index + 2) % diagonals.length()]
    let matrix = jt_diag_matrix([first, second])
    let exact : Array[Float] = [
      exact_values[(index + 2) % exact_values.length()],
      exact_values[index % exact_values.length()],
    ]
    let rhs = jt_matvec(matrix, exact)
    let candidate : Array[Float] = [exact[0] + 1.0, exact[1] - 1.0]
    let true_error = jt_error_inf(candidate, exact)
    let tolerance : Float = 1.0e-5
    let judgment = @verification.judge(matrix, rhs, candidate, tolerance~)
    let observed = jt_observe_judgment(
      judgment, matrix, rhs, candidate, true_error, tolerance, true,
    )
    cases = cases + 1
    refutations = refutations + observed.0
    enclosures = enclosures + observed.1
    advices = advices + observed.2
    unproven_terminal = unproven_terminal + observed.3
    misaligned_paths = misaligned_paths + observed.4
  }

  // Adversarial caller boxes: they contain the near-true candidate but exclude
  // the true solution. A box contradiction is advice, never a candidate kill.
  for index = 0; index < 240; index = index + 1 {
    let first = diagonals[index % diagonals.length()]
    let second = diagonals[(index + 3) % diagonals.length()]
    let diagonal : Array[Float] = [first, second]
    let matrix = jt_diag_matrix(diagonal)
    let inverse = jt_diag_inverse(diagonal)
    let exact : Array[Float] = [
      exact_values[index % exact_values.length()],
      exact_values[(index + 1) % exact_values.length()],
    ]
    let rhs = jt_matvec(matrix, exact)
    let shift : Float = 1.0e-3
    let candidate : Array[Float] = [exact[0] + shift, exact[1] + shift]
    let hole = index % 2
    let box_values : Array[@verification.Interval] = Array::make(
      2,
      @verification.Interval::new(0.0, 0.0),
    )
    for i = 0; i < 2; i = i + 1 {
      if i == hole {
        box_values[i] = @verification.Interval::new(
          exact[i] + 0.5 * shift,
          exact[i] + 1.5 * shift,
        )
      } else {
        box_values[i] = @verification.Interval::new(
          exact[i] - 1.0e-6,
          exact[i] + 1.0e-6,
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
    cases = cases + 1
    refutations = refutations + observed.0
    enclosures = enclosures + observed.1
    advices = advices + observed.2
    unproven_terminal = unproven_terminal + observed.3
    misaligned_paths = misaligned_paths + observed.4
    malicious_box_cases = malicious_box_cases + 1
    malicious_box_false_kills = malicious_box_false_kills + observed.5
  }

  {
    cases,
    refutations,
    enclosures,
    advices,
    unproven_terminal,
    misaligned_paths,
    malicious_box_cases,
    malicious_box_false_kills,
  }
}

///|
test "judge terminal paths are proof-backed and semantically aligned" {
  let summary = jt_run_invariant_corpus()
  println(
    "judgment-invariants|cases=\{summary.cases.to_string()}|refutations=\{summary.refutations.to_string()}|enclosures=\{summary.enclosures.to_string()}|advices=\{summary.advices.to_string()}|unproven_terminal=\{summary.unproven_terminal.to_string()}|misaligned_paths=\{summary.misaligned_paths.to_string()}|malicious_box_cases=\{summary.malicious_box_cases.to_string()}|malicious_box_false_kills=\{summary.malicious_box_false_kills.to_string()}",
  )
  assert_true(summary.cases >= 480)
  assert_true(summary.refutations > 0)
  assert_true(summary.enclosures > 0)
  assert_eq(summary.unproven_terminal, 0)
  assert_eq(summary.misaligned_paths, 0)
  assert_true(summary.malicious_box_cases >= 240)
  assert_eq(summary.malicious_box_false_kills, 0)
}
