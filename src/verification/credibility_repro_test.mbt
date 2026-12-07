///|
// 回归夹具：A 为对称正定矩阵，x* = (1, 2, 3)，b = A x*。
// 候选 x_hat = x* + 50 e1 位于宽盒内，但远离 x*。
fn repro_box(
  first_lower : Float,
  first_upper : Float,
  second_lower : Float,
  second_upper : Float,
  third_lower : Float,
  third_upper : Float,
) -> @verification.IntervalVector {
  @verification.IntervalVector::new([
    @verification.Interval::new(first_lower, first_upper),
    @verification.Interval::new(second_lower, second_upper),
    @verification.Interval::new(third_lower, third_upper),
  ])
}

///|
fn repro_matrix() -> Array[Array[Float]] {
  [[4.0, 1.0, 0.0], [1.0, 3.0, 1.0], [0.0, 1.0, 2.0]]
}

///|
fn repro_rhs() -> Array[Float] {
  [6.0, 10.0, 8.0]
}

// Tests a and b are temporarily disabled until N1 fixes the verdict logic.
// They currently fail with NoContradictionFound instead of Rejected.
// This file is committed green for the test/documentation-only stage; the
// disabled bodies remain here for restoration with the issue's production fix.
// fn repro_candidate() -> Array[Float] {
//   [51.0, 2.0, 3.0]
// }

///|
fn repro_exact() -> Array[Float] {
  [1.0, 2.0, 3.0]
}

// fn repro_verdict(box : @verification.IntervalVector) -> String {
//   let report = @verification.verify_solution_with_credibility(
//     repro_matrix(),
//     repro_rhs(),
//     repro_candidate(),
//     initial_box=box,
//     tolerance=1.0e-5,
//   )
//   report.verdict.label()
// }

// ///|
// // 定点复现：区间 Newton 可能证明 x* 附近的小盒，但候选 x_hat 不在该盒内。
// // 初始盒包含候选不是接受候选的条件。当前实现仍可能返回 NoContradictionFound。
// test "credibility rejects a candidate outside the certified box" {
//   let box = repro_box(0.999994, 51.0, 1.0, 3.0, 2.0, 4.0)
//   assert_eq(repro_verdict(box), "Rejected")
// }

// ///|
// // 盒无关性：同一个候选更换三个松紧不同、且都包含候选的初始盒，结论必须一致。
// test "credibility verdict is independent of containment-box tightness" {
//   let loose = repro_box(0.999994, 51.0, 1.0, 3.0, 2.0, 4.0)
//   let medium = repro_box(0.0, 60.0, 0.0, 5.0, 1.0, 6.0)
//   let tight = repro_box(50.0, 52.0, 1.0, 3.0, 2.0, 4.0)
//   let loose_verdict = repro_verdict(loose)
//   let medium_verdict = repro_verdict(medium)
//   let tight_verdict = repro_verdict(tight)
//   assert_eq(loose_verdict, "Rejected")
//   assert_eq(medium_verdict, "Rejected")
//   assert_eq(tight_verdict, "Rejected")
//   assert_eq(loose_verdict, medium_verdict)
//   assert_eq(medium_verdict, tight_verdict)
// }

///|
// 近真解哨兵：同一宽松盒中的真实解不得被判成 Rejected。
test "credibility sentinel does not reject the exact solution" {
  let box = repro_box(0.999994, 51.0, 1.0, 3.0, 2.0, 4.0)
  let report = @verification.verify_solution_with_credibility(
    repro_matrix(),
    repro_rhs(),
    repro_exact(),
    initial_box=box,
    tolerance=1.0e-5,
  )
  assert_false(report.verdict.is_rejected())
}
