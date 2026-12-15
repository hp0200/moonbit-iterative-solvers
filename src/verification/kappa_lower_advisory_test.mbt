///|
test "WP-H kappa lower advice cannot reject a near-true candidate" {
  let matrix : Array[Array[Float]] = [[1.0, 0.0], [0.0, 1.0e-4]]
  let inverse : Array[Array[Float]] = [[1.0, 0.0], [0.0, 1.0e4]]
  let exact : Array[Float] = [1.0e-6, 1.0e-6]
  let rhs = kb_matvec(matrix, exact)
  let candidate : Array[Float] = [0.03, 1.0e-4]
  let box = @verification.IntervalVector::new([
    @verification.Interval::new(2.0, 4.0),
    @verification.Interval::new(2.0, 4.0),
  ])
  let tolerance : Float = 0.2
  let report = @verification.verify_solution_with_credibility(
    matrix,
    rhs,
    candidate,
    inverse_approx=inverse,
    initial_box=box,
    tolerance~,
  )
  let advice_message = match report.advice {
    Option::Some(value) => value.message
    Option::None => ""
  }
  println(
    "WP-H verdict=\{report.verdict.label()} method=\{report.used_method.label()} cert=\{report.certificate is Some(_)} advice=\{advice_message}",
  )
  assert_false(report.verdict.is_rejected())
  assert_true(report.verdict.is_not_verifiable())
  assert_true(report.certificate is None)
  assert_true(advice_message.contains("拒绝侧不签发 κ 下界证书"))
  assert_true(advice_message.contains("KappaLowerCertificate 附证"))
}
