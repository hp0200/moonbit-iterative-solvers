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
test "newton contradiction rejections carry replayable certificates" {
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
  let mut certified : Int32 = 0
  let mut verified : Int32 = 0
  for case_index = 0; case_index < diagonals.length(); case_index = case_index + 1 {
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
    if report.verdict.is_rejected() &&
      report.used_method.label() == "IntervalNewton" {
      contradictions = contradictions + 1
      match report.certificate {
        Some(certificate) => {
          certified = certified + 1
          if @verification.verify_certificate(
              certificate, matrix, rhs, candidate,
            ) {
            verified = verified + 1
          }
        }
        None => ()
      }
    }
  }
  println(
    "contradiction certificate audit: contradictions=\{contradictions.to_string()} certified=\{certified.to_string()} verified=\{verified.to_string()}",
  )
  assert_eq(contradictions, diagonals.length())
  assert_eq(certified, contradictions)
  assert_eq(verified, contradictions)
}
