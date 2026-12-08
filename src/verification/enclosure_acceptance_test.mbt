///|
fn enclosure_matrix() -> Array[Array[Float]] {
  [[4.0, 1.0, 0.0], [1.0, 3.0, 1.0], [0.0, 1.0, 2.0]]
}

///|
fn enclosure_rhs() -> Array[Float] {
  [6.0, 10.0, 8.0]
}

///|
fn enclosure_inverse() -> Array[Array[Float]] {
  [[0.25, 0.0, 0.0], [0.0, 1.0 / 3.0, 0.0], [0.0, 0.0, 0.5]]
}

///|
fn enclosure_initial_box() -> @verification.IntervalVector {
  @verification.IntervalVector::new([
    @verification.Interval::new(0.999994, 51.0),
    @verification.Interval::new(1.0, 3.0),
    @verification.Interval::new(2.0, 4.0),
  ])
}

///|
fn enclosure_interval_matrix() -> Array[Array[@verification.Interval]] {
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
fn enclosure_interval_rhs() -> @verification.IntervalVector {
  @verification.IntervalVector::new([
    @verification.Interval::new(6.0, 6.0),
    @verification.Interval::new(10.0, 10.0),
    @verification.Interval::new(8.0, 8.0),
  ])
}

///|
fn enclosure_certified_box() -> @verification.IntervalVector {
  match
    @verification.interval_newton(
      enclosure_interval_matrix(),
      enclosure_interval_rhs(),
      enclosure_inverse(),
      enclosure_initial_box(),
      20,
      1.0e-5,
    ) {
    ProvenBounded(box) => box
    ProvenContradiction => abort("the well-posed system is not contradictory")
    NotVerifiable => abort("the fixture must certify a bounded box")
  }
}

///|
fn enclosure_verify(
  candidate : Array[Float],
  tolerance : Float,
) -> @verification.CredibilityReport {
  @verification.verify_solution_with_credibility(
    enclosure_matrix(),
    enclosure_rhs(),
    candidate,
    inverse_approx=enclosure_inverse(),
    initial_box=enclosure_initial_box(),
    interval_max_iter=20,
    tolerance~,
  )
}

///|
fn enclosure_accept_matrix() -> Array[Array[Float]] {
  [[2.0, 0.0], [0.0, 4.0]]
}

///|
fn enclosure_accept_rhs() -> Array[Float] {
  [4.0, 8.0]
}

///|
fn enclosure_accept_exact() -> Array[Float] {
  [2.0, 2.0]
}

///|
fn enclosure_accept_inverse() -> Array[Array[Float]] {
  [[0.5, 0.0], [0.0, 0.25]]
}

///|
fn enclosure_accept_initial_box() -> @verification.IntervalVector {
  @verification.IntervalVector::new([
    @verification.Interval::new(-10.0, 10.0),
    @verification.Interval::new(-10.0, 10.0),
  ])
}

///|
fn enclosure_accept_verify(
  candidate : Array[Float],
) -> @verification.CredibilityReport {
  @verification.verify_solution_with_credibility(
    enclosure_accept_matrix(),
    enclosure_accept_rhs(),
    candidate,
    inverse_approx=enclosure_accept_inverse(),
    initial_box=enclosure_accept_initial_box(),
    interval_max_iter=50,
    tolerance=1.0e-4,
  )
}

///|
// 认证半径本身不超过阈值，但候选位于认证盒外 0.8 * threshold 处。
// 旧实现只看半径，因此错误接受；候选感知谓词必须让合成上界超过阈值，
// 随后到第二道严格路径，按构造得到不可验证。
test "candidate-aware acceptance rejects a candidate outside the certified box" {
  let box = enclosure_certified_box()
  let radius = match box.norm_inf() {
    Ok(value) => value
    Err(_) => abort("the certified box must have a finite radius")
  }
  assert_true(radius <= 1.0e-5)
  let distance : Float = 0.8 * 1.0e-5
  let candidate : Array[Float] = [1.0, 2.0, box.values[2].upper + distance]
  let report = enclosure_verify(candidate, 1.0e-5)
  assert_eq(report.verdict.label(), "NotVerifiableFromResidual")
}

///|
// 接受成功时必须暴露候选到认证盒的距离、认证半径与合成误差上界，
// 并把方法标记为 CandidateEnclosure。
test "candidate-aware acceptance reports enclosure bounds" {
  let report = enclosure_accept_verify(enclosure_accept_exact())
  assert_true(report.verdict.is_no_contradiction_found())
  assert_eq(report.used_method.label(), "CandidateEnclosure")
  assert_true(report.reason.contains("distance_upper"))
  assert_true(report.reason.contains("radius"))
  assert_true(report.reason.contains("combined_error_upper"))
  match report.candidate_distance_upper {
    Some(distance) => assert_true(distance >= 0.0 && distance <= 1.0e-4)
    None => abort("candidate-aware acceptance must report the box distance")
  }
  match report.candidate_error_upper {
    Some(bound) =>
      match report.candidate_distance_upper {
        Some(distance) => assert_true(bound >= distance && bound <= 1.0e-4)
        None => abort("the distance field must be present with the bound")
      }
    None => abort("candidate-aware acceptance must report the combined bound")
  }
}

///|
// N0 的精确解哨兵不得因候选感知谓词而回归。
test "candidate-aware acceptance keeps the exact-solution sentinel" {
  let report = enclosure_accept_verify(enclosure_accept_exact())
  assert_true(report.verdict.is_no_contradiction_found())
  assert_false(report.verdict.is_rejected())
}

///|
fn enclosure_corpus_value(
  seed : Int32,
  index : Int32,
  modulus : Int32,
) -> Int32 {
  let mixed = (seed * 53 + index * 97 + index * index * 7) % modulus
  if mixed < 0 {
    mixed + modulus
  } else {
    mixed
  }
}

///|
fn enclosure_matvec(
  matrix : Array[Array[Float]],
  x : Array[Float],
) -> Array[Float] {
  let n = matrix.length()
  let result : Array[Float] = Array::make(n, 0.0)
  for i = 0; i < n; i = i + 1 {
    let row = matrix[i]
    let mut value : Float = 0.0
    for j = 0; j < n; j = j + 1 {
      value = value + row[j] * x[j]
    }
    result[i] = value
  }
  result
}

///|
fn enclosure_error_inf(left : Array[Float], right : Array[Float]) -> Float {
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
// 固定种子证书语料：对角适定系统使用精确对角逆，Krawczyk 认证框为真实解附近的点。
// 候选偏离真实解 1e-6..8e-6；凡报告 CandidateEnclosure 接受，都必须满足
// reported combined_error_upper >= 真实 ||x_hat - x*||_inf。
test "candidate enclosure corpus never understates true error" {
  let seed : Int32 = 20261208
  let corpus_size : Int32 = 240
  let threshold : Float = 2.0e-5
  let diagonal_values : Array[Float] = [1.0, 1.5, 2.0, 3.0, 4.0]
  let solution_values : Array[Float] = [-2.0, -1.0, 0.5, 1.0, 2.0]
  let offsets : Array[Float] = [
    1.0e-6, 2.0e-6, 3.0e-6, 4.0e-6, 5.0e-6, 6.0e-6, 7.0e-6, 8.0e-6,
  ]
  let mut checked : Int32 = 0
  let mut accepted : Int32 = 0
  let mut certificate_violations : Int32 = 0
  let mut non_enclosure_accepts : Int32 = 0
  for case_index = 0; case_index < corpus_size; case_index = case_index + 1 {
    let n = 2 + enclosure_corpus_value(seed, case_index * 5 + 1, 3)
    let matrix : Array[Array[Float]] = Array::make(n, [])
    let inverse : Array[Array[Float]] = Array::make(n, [])
    let exact : Array[Float] = Array::make(n, 0.0)
    for i = 0; i < n; i = i + 1 {
      let diagonal = diagonal_values[enclosure_corpus_value(
          seed,
          case_index * 19 + i,
          diagonal_values.length(),
        )]
      let row : Array[Float] = Array::make(n, 0.0)
      let inverse_row : Array[Float] = Array::make(n, 0.0)
      row[i] = diagonal
      inverse_row[i] = 1.0 / diagonal
      matrix[i] = row
      inverse[i] = inverse_row
      exact[i] = solution_values[enclosure_corpus_value(
          seed,
          case_index * 29 + i,
          solution_values.length(),
        )]
    }
    let b = enclosure_matvec(matrix, exact)
    let initial_box : Array[@verification.Interval] = Array::make(
      n,
      @verification.Interval::new(0.0, 0.0),
    )
    for i = 0; i < n; i = i + 1 {
      initial_box[i] = @verification.Interval::new(
        exact[i] - 10.0,
        exact[i] + 10.0,
      )
    }
    let candidate : Array[Float] = Array::make(n, 0.0)
    for i = 0; i < n; i = i + 1 {
      candidate[i] = exact[i]
    }
    let offset_index = enclosure_corpus_value(
      seed,
      case_index * 37 + 3,
      offsets.length(),
    )
    let target_index = enclosure_corpus_value(seed, case_index * 41 + 7, n)
    candidate[target_index] = candidate[target_index] + offsets[offset_index]
    let true_error = enclosure_error_inf(candidate, exact)
    let report = @verification.verify_solution_with_credibility(
      matrix,
      b,
      candidate,
      inverse_approx=inverse,
      initial_box=@verification.IntervalVector::new(initial_box),
      tolerance=threshold,
    )
    if report.verdict.is_no_contradiction_found() {
      accepted = accepted + 1
      if report.used_method.label() != "CandidateEnclosure" {
        non_enclosure_accepts = non_enclosure_accepts + 1
      }
      match report.candidate_error_upper {
        Some(bound) =>
          if bound < true_error {
            certificate_violations = certificate_violations + 1
          }
        None => certificate_violations = certificate_violations + 1
      }
    }
    checked = checked + 1
  }
  println(
    "candidate-enclosure corpus: checked=\{checked.to_string()} accepted=\{accepted.to_string()} certificate_violations=\{certificate_violations.to_string()} non_enclosure_accepts=\{non_enclosure_accepts.to_string()}",
  )
  assert_true(corpus_size >= 200)
  assert_eq(checked, corpus_size)
  assert_eq(accepted, corpus_size)
  assert_eq(certificate_violations, 0)
  assert_eq(non_enclosure_accepts, 0)
}
