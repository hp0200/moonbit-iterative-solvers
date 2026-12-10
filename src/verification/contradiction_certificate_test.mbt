///|
fn contradiction_diag_matrix(diagonal : Array[Float]) -> Array[Array[Float]] {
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
fn contradiction_diag_inverse(diagonal : Array[Float]) -> Array[Array[Float]] {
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
fn contradiction_matvec(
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
fn contradiction_box(
  exact : Array[Float],
  hole : Int32,
  gap : Float,
  half_width : Float,
) -> @verification.IntervalVector {
  let values : Array[@verification.Interval] = Array::make(
    exact.length(),
    @verification.Interval::new(0.0, 0.0),
  )
  for i = 0; i < exact.length(); i = i + 1 {
    if i == hole {
      values[i] = @verification.Interval::new(
        exact[i] + gap - half_width,
        exact[i] + gap + half_width,
      )
    } else {
      values[i] = @verification.Interval::new(
        exact[i] - half_width,
        exact[i] + half_width,
      )
    }
  }
  @verification.IntervalVector::new(values)
}

///|
fn contradiction_box_midpoint(
  box : @verification.IntervalVector,
) -> Array[Float] {
  let result : Array[Float] = Array::make(box.length(), 0.0)
  for i = 0; i < box.length(); i = i + 1 {
    result[i] = (box.values[i].lower + box.values[i].upper) / 2.0
  }
  result
}

///|
test "newton box contradictions are advice-only box witnesses" {
  let diagonals : Array[Array[Float]] = [
    [1.0, 2.0],
    [1.0, 2.0],
    [4.0, 0.5],
    [0.25, 3.0],
    [1.0, 2.0, 4.0],
    [1.0, 2.0, 4.0],
    [1.0, 2.0, 4.0],
    [1.0e-3, 2.0, 5.0],
    [1.0e-3, 2.0, 5.0],
    [0.5, 1.5, 8.0],
    [2.0, 2.0, 2.0],
    [3.0, 0.75, 1.25, 6.0],
  ]
  let holes : Array[Int32] = [0, 1, 0, 1, 0, 1, 2, 0, 2, 1, 0, 3]
  let exact_values : Array[Float] = [-1.0, 0.5, 2.0, -0.25]
  let mut contradictions : Int32 = 0
  let mut advised : Int32 = 0
  let mut verified : Int32 = 0
  for case_index = 0
      case_index < diagonals.length()
      case_index = case_index + 1 {
    let diagonal = diagonals[case_index]
    let n = diagonal.length()
    let matrix = contradiction_diag_matrix(diagonal)
    let exact : Array[Float] = Array::make(n, 0.0)
    for i = 0; i < n; i = i + 1 {
      exact[i] = exact_values[i % exact_values.length()]
    }
    let rhs = contradiction_matvec(matrix, exact)
    let inverse = contradiction_diag_inverse(diagonal)
    let box = contradiction_box(exact, holes[case_index], 1.0, 0.25)
    let candidate = contradiction_box_midpoint(box)
    let report = @verification.verify_solution_with_credibility(
      matrix,
      rhs,
      candidate,
      inverse_approx=inverse,
      initial_box=box,
      interval_max_iter=20,
      tolerance=2.0,
    )
    if report.verdict.is_rejected() {
      contradictions = contradictions + 1
    }
    if report.verdict.is_not_verifiable() &&
      report.used_method.label() == "IntervalNewton" {
      match report.advice {
        Some(value) =>
          match value.box_exclusion {
            Some(witness) => {
              advised = advised + 1
              if witness.verify(matrix, rhs, candidate) {
                verified = verified + 1
              }
            }
            None => ()
          }
        None => ()
      }
    }
  }
  println(
    "contradiction advice audit: terminal_rejections=\{contradictions.to_string()} advised=\{advised.to_string()} verified=\{verified.to_string()}",
  )
  assert_eq(contradictions, 0)
  assert_eq(advised, diagonals.length())
  assert_eq(verified, advised)
}

///|
fn contradiction_copy_box_values(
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
fn contradiction_copy_matrix(
  matrix : Array[Array[Float]],
) -> Array[Array[Float]] {
  let result : Array[Array[Float]] = Array::make(matrix.length(), [])
  for i = 0; i < matrix.length(); i = i + 1 {
    let row : Array[Float] = Array::make(matrix[i].length(), 0.0)
    for j = 0; j < matrix[i].length(); j = j + 1 {
      row[j] = matrix[i][j]
    }
    result[i] = row
  }
  result
}

///|
fn contradiction_forged_certificate(
  index : Int32,
  base : @verification.ContradictionCertificate,
) -> @verification.CredibilityCertificate {
  let delta : Float = 1.0e-6 * Float::from_int(index + 1)
  let matrix = contradiction_copy_matrix(base.matrix)
  let rhs : Array[Float] = Array::make(base.rhs.length(), 0.0)
  for i = 0; i < base.rhs.length(); i = i + 1 {
    rhs[i] = base.rhs[i]
  }
  let box_values = contradiction_copy_box_values(base.box)
  let image_values = contradiction_copy_box_values(base.image)
  let inverse = contradiction_copy_matrix(base.inverse_approx)
  let kind = index % 6
  if kind == 0 {
    box_values[0] = @verification.Interval::new(
      image_values[0].lower,
      box_values[0].upper,
    )
  } else if kind == 1 {
    box_values[0] = @verification.Interval::new(
      box_values[0].lower,
      box_values[0].upper - delta,
    )
  } else if kind == 2 {
    image_values[0] = @verification.Interval::new(
      image_values[0].lower + delta,
      image_values[0].upper,
    )
  } else if kind == 3 {
    inverse[0][0] = inverse[0][0] + delta
  } else if kind == 4 {
    image_values[0] = @verification.Interval::new(
      image_values[0].lower - 2.0,
      image_values[0].upper + 2.0,
    )
  } else {
    inverse[0][0] = 0.0
    inverse[1][1] = 0.0
  }
  let summary = if kind == 5 {
    base.summary
  } else {
    base.summary + "|forged=\{index.to_string()}"
  }
  @verification.CredibilityCertificate::Contradiction(
    @verification.ContradictionCertificate::new(
      matrix,
      rhs,
      inverse,
      @verification.IntervalVector::new(box_values),
      @verification.IntervalVector::new(image_values),
      summary,
    ),
  )
}

///|
test "contradiction certificates round trip and reject forgeries" {
  let matrix : Array[Array[Float]] = [[2.0, 0.0], [0.0, 4.0]]
  let rhs : Array[Float] = [4.0, 8.0]
  let candidate : Array[Float] = [3.5, 2.0]
  let inverse : Array[Array[Float]] = [[0.5, 0.0], [0.0, 0.25]]
  let box = @verification.IntervalVector::new([
    @verification.Interval::new(3.0, 4.0),
    @verification.Interval::new(1.9, 2.1),
  ])
  let base = match
    @verification.ContradictionCertificate::issue(matrix, rhs, inverse, box) {
    Some(value) => value
    None => abort("the contradiction fixture must issue a certificate")
  }
  let valid = @verification.CredibilityCertificate::Contradiction(base)
  assert_true(@verification.verify_certificate(valid, matrix, rhs, candidate))
  let corpus_size : Int32 = 120
  let mut accepted : Int32 = 0
  for i = 0; i < corpus_size; i = i + 1 {
    let forged = contradiction_forged_certificate(i, base)
    if @verification.verify_certificate(forged, matrix, rhs, candidate) {
      accepted = accepted + 1
    }
  }
  println(
    "contradiction forgery audit: checked=\{corpus_size.to_string()} forged_accepted=\{accepted.to_string()}",
  )
  assert_eq(corpus_size, 120)
  assert_eq(accepted, 0)
}
