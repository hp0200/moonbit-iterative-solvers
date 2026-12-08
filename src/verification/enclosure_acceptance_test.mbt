///|
fn enclosure_matrix() -> Array[Array[Float]] {
  [[4.0, 1.0, 0.0], [1.0, 3.0, 1.0], [0.0, 1.0, 2.0]]
}

///|
fn enclosure_rhs() -> Array[Float] {
  [6.0, 10.0, 8.0]
}

///|
fn enclosure_exact() -> Array[Float] {
  [1.0, 2.0, 3.0]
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
) -> @verification.CredibilityReport {
  @verification.verify_solution_with_credibility(
    enclosure_matrix(),
    enclosure_rhs(),
    candidate,
    inverse_approx=enclosure_inverse(),
    initial_box=enclosure_initial_box(),
    interval_max_iter=20,
    tolerance=1.0e-5,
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
  let report = enclosure_verify(candidate)
  assert_eq(report.verdict.label(), "NotVerifiableFromResidual")
}

///|
// 接受成功时必须暴露候选到认证盒的距离、认证半径与合成误差上界，
// 并把方法标记为 CandidateEnclosure。
test "candidate-aware acceptance reports enclosure bounds" {
  let report = enclosure_verify(enclosure_exact())
  assert_true(report.verdict.is_no_contradiction_found())
  assert_eq(report.used_method.label(), "CandidateEnclosure")
  assert_true(report.reason.contains("distance_upper"))
  assert_true(report.reason.contains("radius"))
  assert_true(report.reason.contains("combined_error_upper"))
}

///|
// N0 的精确解哨兵不得因候选感知谓词而回归。
test "candidate-aware acceptance keeps the exact-solution sentinel" {
  let report = enclosure_verify(enclosure_exact())
  assert_true(report.verdict.is_no_contradiction_found())
  assert_false(report.verdict.is_rejected())
}
