///|
fn interval_vector_contains_point(
  box : @verification.IntervalVector,
  point : Array[Float],
) -> Bool {
  if box.length() != point.length() {
    return false
  }
  for i = 0; i < point.length(); i = i + 1 {
    if point[i] < box.values[i].lower || point[i] > box.values[i].upper {
      return false
    }
  }
  true
}

///|
// 数学依据：A = diag(2, 4) 是良态 SPD 矩阵，R 取其精确逆 diag(1/2, 1/4)。
// 因而 I - A R = 0，Krawczyk 像在一步内退化为精确解 x* = (2, 2)。
// 从宽框 [-10, 10]^2 出发，K(X) 严格位于 X 内部，满足 Krawczyk 唯一性前提。
// 期望路径：Interval Newton -> ProvenBounded；候选感知接受 -> CandidateEnclosure。
test "interval newton converges from a wide box" {
  let matrix : Array[Array[@verification.Interval]] = [
    [
      @verification.Interval::new(2.0, 2.0),
      @verification.Interval::new(0.0, 0.0),
    ],
    [
      @verification.Interval::new(0.0, 0.0),
      @verification.Interval::new(4.0, 4.0),
    ],
  ]
  let b = @verification.IntervalVector::new([
    @verification.Interval::new(4.0, 4.0),
    @verification.Interval::new(8.0, 8.0),
  ])
  let inverse_approx : Array[Array[Float]] = [[0.5, 0.0], [0.0, 0.25]]
  let initial_box = @verification.IntervalVector::new([
    @verification.Interval::new(-10.0, 10.0),
    @verification.Interval::new(-10.0, 10.0),
  ])
  let exact : Array[Float] = [2.0, 2.0]
  match
    @verification.interval_newton(
      matrix, b, inverse_approx, initial_box, 50, 1.0e-6,
    ) {
    ProvenBounded(final_box) => {
      assert_true(interval_vector_contains_point(final_box, exact))
      match final_box.norm_inf() {
        Ok(radius) => assert_true(radius <= 1.0e-4)
        Err(_) => abort("the proven box must have a finite radius")
      }
    }
    ProvenContradiction =>
      abort("a well-conditioned exact system is not contradictory")
    NotVerifiable =>
      abort("Krawczyk contraction should prove the exact solution")
  }

  let real_matrix : Array[Array[Float]] = [[2.0, 0.0], [0.0, 4.0]]
  let real_b : Array[Float] = [4.0, 8.0]
  let report = @verification.verify_solution_with_credibility(
    real_matrix,
    real_b,
    exact,
    inverse_approx~,
    initial_box~,
    tolerance=1.0e-4,
  )
  assert_true(
    @verification.CredibilityVerdict::is_no_contradiction_found(report.verdict),
  )
  assert_eq(report.used_method.label(), "CandidateEnclosure")
  match report.interval_radius {
    Some(radius) => assert_true(radius <= 1.0e-4)
    None => abort("the interval path must record the certified radius")
  }
  match report.candidate_distance_upper {
    Some(distance) => assert_true(distance <= 1.0e-4)
    None => abort("candidate-aware acceptance must record the distance")
  }
  match report.candidate_error_upper {
    Some(bound) => assert_true(bound <= 1.0e-4)
    None => abort("candidate-aware acceptance must record the combined bound")
  }
}

///|
// 数学依据：A = diag(1e-6, 1)，b = (1e-12, 1)，精确解为 x* = (1e-6, 1)。
// 候选 x_hat = (0, 1) 位于框 [-1, 0] x [0.5, 1.5] 内，但精确解第一维在框外。
// 前置残差下界约为 1e-12，不会抢在区间路径之前拒绝；Krawczyk 像的第一维约为 1，
// 与候选框交集为空，因此仍由区间矛盾否定候选框。
// 期望路径：Interval Newton -> ProvenContradiction / Rejected。
test "interval newton contradiction rejects a large-residual candidate" {
  let matrix : Array[Array[@verification.Interval]] = [
    [
      @verification.Interval::new(1.0e-6, 1.0e-6),
      @verification.Interval::new(0.0, 0.0),
    ],
    [
      @verification.Interval::new(0.0, 0.0),
      @verification.Interval::new(1.0, 1.0),
    ],
  ]
  let b = @verification.IntervalVector::new([
    @verification.Interval::new(1.0e-12, 1.0e-12),
    @verification.Interval::new(1.0, 1.0),
  ])
  let inverse_approx : Array[Array[Float]] = [[1.0e6, 0.0], [0.0, 1.0]]
  let initial_box = @verification.IntervalVector::new([
    @verification.Interval::new(-1.0, 0.0),
    @verification.Interval::new(0.5, 1.5),
  ])
  match
    @verification.interval_newton(
      matrix, b, inverse_approx, initial_box, 20, 1.0e-6,
    ) {
    ProvenContradiction => ()
    ProvenBounded(_) =>
      abort("a box excluding the exact solution cannot be proven bounded")
    NotVerifiable =>
      abort("the disjoint intersection must prove a contradiction")
  }

  let real_matrix : Array[Array[Float]] = [[1.0e-6, 0.0], [0.0, 1.0]]
  let real_b : Array[Float] = [1.0e-12, 1.0]
  let candidate : Array[Float] = [0.0, 1.0]
  let report = @verification.verify_solution_with_credibility(
    real_matrix,
    real_b,
    candidate,
    inverse_approx~,
    initial_box~,
    tolerance=1.0e-6,
  )
  assert_true(@verification.CredibilityVerdict::is_rejected(report.verdict))
  assert_eq(report.used_method.label(), "IntervalNewton")
}

///|
// 数学依据：A = diag(1, 1e-4)、R = diag(1, 1e4)，所以 A R = I、||I - A R|| = 0 < 1。
// Neumann 上界给出 kappa_upper = ||A||_inf ||R||_inf = 1e4，矩阵病态但收缩条件成立。
// 候选 x_hat = (0.1, 1e-4) 的残差约为 0.1；免 kappa 前置门得到 d_lower ≈ 0.1，
// 不超过阈值 0.2，因此继续进入第二道 kappa 下界。严格相对误差下界约为
// ||r|| / (kappa_upper ||b||) ≈ 10，高于阈值 0.2，因此由第二道拒绝。
// 期望路径：StrictKappaUpper -> Rejected。
test "strict kappa upper path rejects when the lower bound exceeds threshold" {
  let matrix : Array[Array[Float]] = [[1.0, 0.0], [0.0, 1.0e-4]]
  let b : Array[Float] = [1.0e-6, 1.0e-10]
  let candidate : Array[Float] = [0.1, 1.0e-4]
  let inverse_approx : Array[Array[Float]] = [[1.0, 0.0], [0.0, 1.0e4]]
  match @verification.compute_kappa_upper(matrix, inverse_approx) {
    Some(kappa) => assert_true(kappa > 1.0e3)
    None => abort("||I - A R|| < 1 must produce a strict kappa upper bound")
  }
  let report = @verification.verify_solution_with_credibility(
    matrix,
    b,
    candidate,
    inverse_approx~,
    tolerance=0.2,
  )
  assert_true(@verification.CredibilityVerdict::is_rejected(report.verdict))
  assert_eq(report.used_method.label(), "StrictKappaUpper")
  match report.kappa_upper {
    Some(kappa) => assert_true(kappa > 1.0e3)
    None => abort("rejection by this path must record kappa_upper")
  }
  match report.error_upper_bound {
    Some(_) =>
      abort("a rejected candidate must not expose an error upper bound")
    None => ()
  }
}

///|
// 数学依据：与上一测试相同，A R = I，因此 Neumann 严格上界可用且 kappa_upper ≈ 1e4。
// 精确解 x = (1, 1) 的数学残差为零；区间向外舍入只产生机器 epsilon 量级的残差，
// 乘上 kappa_upper 后仍小于 1e-2，严格误差上界支撑肯定结论。
// 期望路径：StrictKappaUpper -> NoContradictionFound。
test "strict kappa upper path accepts within threshold" {
  let matrix : Array[Array[Float]] = [[1.0, 0.0], [0.0, 1.0e-4]]
  let b : Array[Float] = [1.0, 1.0e-4]
  let exact : Array[Float] = [1.0, 1.0]
  let inverse_approx : Array[Array[Float]] = [[1.0, 0.0], [0.0, 1.0e4]]
  let report = @verification.verify_solution_with_credibility(
    matrix,
    b,
    exact,
    inverse_approx~,
    tolerance=1.0e-2,
  )
  assert_true(
    @verification.CredibilityVerdict::is_no_contradiction_found(report.verdict),
  )
  assert_eq(report.used_method.label(), "StrictKappaUpper")
  match report.kappa_upper {
    Some(kappa) => assert_true(kappa > 1.0e3)
    None => abort("acceptance by this path must record kappa_upper")
  }
  match report.error_upper_bound {
    Some(bound) => assert_true(bound >= 0.0 && bound <= 1.0e-2)
    None =>
      abort("strict acceptance must record its relative-error upper bound")
  }
  assert_true(report.reason.contains("不构成正确性保证"))
}

///|
// 数学依据：A = diag(1, 1e-12) 极病态；取 R = 0，则 ||I - A R||_inf = ||I||_inf = 1，
// 不满足 Neumann 级数严格收缩条件，compute_kappa_upper 必须返回 None。
// 同一 R 使 Krawczyk 算子退化为 K(X) = X，区间不会收缩，interval_newton 返回 NotVerifiable。
// 期望路径：Interval Newton 不收敛 -> StrictKappaUpper 不可用 -> NotVerifiableFromResidual。
test "unverifiable when neither strict path can decide" {
  let matrix : Array[Array[@verification.Interval]] = [
    [
      @verification.Interval::new(1.0, 1.0),
      @verification.Interval::new(0.0, 0.0),
    ],
    [
      @verification.Interval::new(0.0, 0.0),
      @verification.Interval::new(1.0e-12, 1.0e-12),
    ],
  ]
  let b = @verification.IntervalVector::new([
    @verification.Interval::new(1.0, 1.0),
    @verification.Interval::new(1.0e-12, 1.0e-12),
  ])
  let zero_inverse : Array[Array[Float]] = [[0.0, 0.0], [0.0, 0.0]]
  let initial_box = @verification.IntervalVector::new([
    @verification.Interval::new(-2.0, 2.0),
    @verification.Interval::new(-2.0, 2.0),
  ])
  match
    @verification.interval_newton(
      matrix, b, zero_inverse, initial_box, 10, 1.0e-6,
    ) {
    NotVerifiable => ()
    ProvenBounded(_) => abort("R = 0 cannot contract the Krawczyk operator")
    ProvenContradiction => abort("K(X) = X is not disjoint from X")
  }

  let real_matrix : Array[Array[Float]] = [[1.0, 0.0], [0.0, 1.0e-12]]
  let real_b : Array[Float] = [1.0, 1.0e-12]
  let candidate : Array[Float] = [1.0, 1.0]
  match @verification.compute_kappa_upper(real_matrix, zero_inverse) {
    Some(_) => abort("||I - A R|| = 1 must not produce a kappa bound")
    None => ()
  }
  let report = @verification.verify_solution_with_credibility(
    real_matrix,
    real_b,
    candidate,
    inverse_approx=zero_inverse,
    initial_box~,
    interval_max_iter=10,
    tolerance=1.0e-6,
  )
  assert_true(
    @verification.CredibilityVerdict::is_not_verifiable(report.verdict),
  )
  assert_eq(report.used_method.label(), "None")
  match report.kappa_upper {
    Some(_) => abort("unavailable strict kappa must remain None")
    None => ()
  }
}

///|
// 数学依据：A = diag(2, 4)、b = (4, 8)，精确解 x = (2, 2) 满足 b - A x = 0。
// 选择 R = A^{-1} 后 ||I - A R|| = 0，Neumann 严格上界可用；零数学残差使严格误差下界为零，
// 不可能超过任何非负阈值。因此该输入只能得到 NoContradictionFound 或不可验证，绝不能被拒绝。
// 期望路径：StrictKappaUpper -> NoContradictionFound；断言非 Rejected。
test "an exact solution is never rejected" {
  let matrix : Array[Array[Float]] = [[2.0, 0.0], [0.0, 4.0]]
  let b : Array[Float] = [4.0, 8.0]
  let exact : Array[Float] = [2.0, 2.0]
  let inverse_approx : Array[Array[Float]] = [[0.5, 0.0], [0.0, 0.25]]
  let report = @verification.verify_solution_with_credibility(
    matrix,
    b,
    exact,
    inverse_approx~,
    tolerance=1.0e-6,
  )
  assert_false(@verification.CredibilityVerdict::is_rejected(report.verdict))
  assert_true(
    @verification.CredibilityVerdict::is_no_contradiction_found(report.verdict),
  )
  assert_eq(report.used_method.label(), "StrictKappaUpper")
}

///|
// 数学依据：含 NaN 的矩阵不表示有限线性系统，任何严格证书都不能建立。
// 输入校验必须先失败，并且失败方向必须是“不可验证”，不能落到 Rejected。
// 期望路径：input validation failure -> NotVerifiableFromResidual，method = None。
test "invalid input is unverifiable rather than rejected" {
  let matrix : Array[Array[Float]] = [
    [Float::reinterpret_from_int(0x7FC00000), 0.0],
    [0.0, 1.0],
  ]
  let report = @verification.verify_solution_with_credibility(
    matrix,
    [1.0, 1.0],
    [1.0, 1.0],
  )
  assert_true(
    @verification.CredibilityVerdict::is_not_verifiable(report.verdict),
  )
  assert_false(@verification.CredibilityVerdict::is_rejected(report.verdict))
  assert_eq(report.used_method.label(), "None")
}

///|
// 数学依据：A = diag(2, 4)，默认 Jacobi 近似逆为 diag(1/2, 1/4) = A^{-1}。
// 因而 ||I - A R|| = 0，Neumann 上界可用；精确解残差为零，严格上界不超过阈值。
// 期望路径：未显式提供 R 时使用 Jacobi 近似逆 -> StrictKappaUpper -> NoContradictionFound。
test "default jacobi inverse reaches the strict path" {
  let matrix : Array[Array[Float]] = [[2.0, 0.0], [0.0, 4.0]]
  let b : Array[Float] = [4.0, 8.0]
  let exact : Array[Float] = [2.0, 2.0]
  let report = @verification.verify_solution_with_credibility(
    matrix,
    b,
    exact,
    tolerance=1.0e-6,
  )
  assert_true(
    @verification.CredibilityVerdict::is_no_contradiction_found(report.verdict),
  )
  assert_eq(report.used_method.label(), "StrictKappaUpper")
  match report.kappa_upper {
    Some(kappa) => assert_true(kappa >= 1.0)
    None => abort("the Jacobi fallback must support the strict kappa path")
  }
}

///|
// 数学依据：b = 1e-6，候选 x_hat = 0.5 不在初始框 [2, 4] 内，因此区间 Newton 的交集为空
// 不能作为否定候选点的证据。免 kappa 前置门的 d_lower ≈ 0.5，不超过阈值 0.6；
// 判定随后安全跳过区间路径，改由严格 Neumann 下界处理。
// 期望路径：box excludes candidate -> StrictKappaUpper -> Rejected。
test "an excluding box does not force an interval contradiction" {
  let matrix : Array[Array[Float]] = [[1.0]]
  let b : Array[Float] = [1.0e-6]
  let candidate : Array[Float] = [0.5]
  let inverse_approx : Array[Array[Float]] = [[1.0]]
  let initial_box = @verification.IntervalVector::new([
    @verification.Interval::new(2.0, 4.0),
  ])
  let report = @verification.verify_solution_with_credibility(
    matrix,
    b,
    candidate,
    inverse_approx~,
    initial_box~,
    tolerance=0.6,
  )
  assert_true(@verification.CredibilityVerdict::is_rejected(report.verdict))
  assert_eq(report.used_method.label(), "StrictKappaUpper")
}

///|
// 数学依据：宽框 [-10, 10]^2 经 Krawczyk 收缩后可得到 ProvenBounded，但认证半径
// 受 Float 向外舍入影响而大于 1e-12。状态机不得把过宽认证框当作达标结果，必须回退到
// Neumann 严格界；对精确解，严格下界为零而严格上界仍大于 1e-12，故无法判定。
// 期望路径：ProvenBounded(radius > threshold) -> StrictKappaUpper -> NotVerifiableFromResidual。
test "a loose certified box falls back to the strict kappa path" {
  let matrix : Array[Array[@verification.Interval]] = [
    [
      @verification.Interval::new(2.0, 2.0),
      @verification.Interval::new(0.0, 0.0),
    ],
    [
      @verification.Interval::new(0.0, 0.0),
      @verification.Interval::new(4.0, 4.0),
    ],
  ]
  let b = @verification.IntervalVector::new([
    @verification.Interval::new(4.0, 4.0),
    @verification.Interval::new(8.0, 8.0),
  ])
  let inverse_approx : Array[Array[Float]] = [[0.5, 0.0], [0.0, 0.25]]
  let initial_box = @verification.IntervalVector::new([
    @verification.Interval::new(-10.0, 10.0),
    @verification.Interval::new(-10.0, 10.0),
  ])
  match
    @verification.interval_newton(
      matrix, b, inverse_approx, initial_box, 50, 1.0e-12,
    ) {
    ProvenBounded(final_box) =>
      match final_box.norm_inf() {
        Ok(radius) => assert_true(radius > 1.0e-12)
        Err(_) => abort("the proven box must have a finite radius")
      }
    ProvenContradiction => abort("the exact solution lies inside the box")
    NotVerifiable =>
      abort("Krawczyk contraction should still prove boundedness")
  }

  let real_matrix : Array[Array[Float]] = [[2.0, 0.0], [0.0, 4.0]]
  let real_b : Array[Float] = [4.0, 8.0]
  let exact : Array[Float] = [2.0, 2.0]
  let report = @verification.verify_solution_with_credibility(
    real_matrix,
    real_b,
    exact,
    inverse_approx~,
    initial_box~,
    tolerance=1.0e-12,
  )
  assert_true(
    @verification.CredibilityVerdict::is_not_verifiable(report.verdict),
  )
  assert_eq(report.used_method.label(), "StrictKappaUpper")
  match report.interval_radius {
    Some(radius) => assert_true(radius > 1.0e-12)
    None => abort("the fallback report must retain the certified radius")
  }
}
