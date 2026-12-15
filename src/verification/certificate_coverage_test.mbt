///|
fn cc_matvec(matrix : Array[Array[Float]], x : Array[Float]) -> Array[Float] {
  let result : Array[Float] = Array::make(matrix.length(), 0.0)
  for i = 0; i < matrix.length(); i = i + 1 {
    let mut value : Float = 0.0
    for j = 0; j < matrix.length(); j = j + 1 {
      value = value + matrix[i][j] * x[j]
    }
    result[i] = value
  }
  result
}

///|
fn cc_has_certificate(report : @verification.CredibilityReport) -> Bool {
  match report.certificate {
    Some(_) => true
    None => false
  }
}

///|
fn cc_has_accept_note(report : @verification.CredibilityReport) -> Bool {
  report.reason.contains("该接受结论暂不可第三方重放")
}

///|
fn cc_has_reject_note(report : @verification.CredibilityReport) -> Bool {
  report.reason.contains("重放证明暂未纳入证书体系") ||
  report.reason.contains("该拒绝结论暂不可第三方重放")
}

///|
fn cc_names_kappa_rejection(report : @verification.CredibilityReport) -> Bool {
  report.reason.contains(
    "该拒绝由 κ 严格下界判定，重放证明暂未纳入证书体系",
  )
}

///|
fn cc_names_newton_rejection(report : @verification.CredibilityReport) -> Bool {
  report.reason.contains(
    "该拒绝由 Newton 矛盾判定，但固定 naive 重放未能复现",
  )
}

///|
fn cc_value(seed : Int32, index : Int32, modulus : Int32) -> Int32 {
  let mixed = (seed * 61 + index * 89 + index * index * 17) % modulus
  if mixed < 0 {
    mixed + modulus
  } else {
    mixed
  }
}

///|
fn cc_inverse2(
  a : Float,
  b : Float,
  c : Float,
  d : Float,
) -> Array[Array[Float]] {
  let det = a * d - b * c
  [[d / det, -(b / det)], [-(c / det), a / det]]
}

///|
fn cc_interval_vector(
  first : Float,
  second : Float,
  half_width : Float,
) -> @verification.IntervalVector {
  @verification.IntervalVector::new([
    @verification.Interval::new(first - half_width, first + half_width),
    @verification.Interval::new(second - half_width, second + half_width),
  ])
}

///|
test "certificate coverage audit" {
  let seed : Int32 = 20261208
  let corpus_size : Int32 = 240
  let diagonal_values : Array[Float] = [1.0, 1.5, 2.0, 3.0, 4.0]
  let exact_values : Array[Float] = [-1.0, 0.5, 2.0]
  let offsets : Array[Float] = [
    1.0e-6, 2.0e-6, 3.0e-6, 4.0e-6, 5.0e-6, 6.0e-6, 7.0e-6, 8.0e-6,
  ]
  let mut accept_newton_total : Int32 = 0
  let mut accept_newton_cert : Int32 = 0
  let mut accept_newton_missing : Int32 = 0
  let mut accept_newton_noted : Int32 = 0
  for case_index = 0; case_index < corpus_size; case_index = case_index + 1 {
    let n = 2 + cc_value(seed, case_index * 5 + 1, 3)
    let matrix : Array[Array[Float]] = Array::make(n, [])
    let inverse : Array[Array[Float]] = Array::make(n, [])
    let exact : Array[Float] = Array::make(n, 0.0)
    let box_values : Array[@verification.Interval] = Array::make(
      n,
      @verification.Interval::new(0.0, 0.0),
    )
    for i = 0; i < n; i = i + 1 {
      let diagonal = diagonal_values[cc_value(
          seed,
          case_index * 17 + i,
          diagonal_values.length(),
        )]
      let row : Array[Float] = Array::make(n, 0.0)
      let inverse_row : Array[Float] = Array::make(n, 0.0)
      row[i] = diagonal
      inverse_row[i] = 1.0 / diagonal
      matrix[i] = row
      inverse[i] = inverse_row
      exact[i] = exact_values[cc_value(
          seed,
          case_index * 23 + i,
          exact_values.length(),
        )]
      box_values[i] = @verification.Interval::new(
        exact[i] - 10.0,
        exact[i] + 10.0,
      )
    }
    let rhs = cc_matvec(matrix, exact)
    let candidate : Array[Float] = Array::make(n, 0.0)
    for i = 0; i < n; i = i + 1 {
      candidate[i] = exact[i]
    }
    let target = cc_value(seed, case_index * 31 + 7, n)
    candidate[target] = candidate[target] +
      offsets[cc_value(seed, case_index * 37 + 3, offsets.length())]
    let report = @verification.verify_solution_with_credibility(
      matrix,
      rhs,
      candidate,
      inverse_approx=inverse,
      initial_box=@verification.IntervalVector::new(box_values),
      tolerance=5.0e-5,
    )
    if report.verdict.is_no_contradiction_found() {
      accept_newton_total = accept_newton_total + 1
      if cc_has_certificate(report) {
        accept_newton_cert = accept_newton_cert + 1
      } else {
        accept_newton_missing = accept_newton_missing + 1
        if cc_has_accept_note(report) {
          accept_newton_noted = accept_newton_noted + 1
        }
      }
    }
  }

  let mut accept_inflation_total : Int32 = 0
  let mut accept_inflation_cert : Int32 = 0
  let mut accept_inflation_missing : Int32 = 0
  let mut accept_inflation_noted : Int32 = 0
  let scales : Array[Float] = [1.0 / 8192.0, 1.0 / 4096.0, 1.0 / 1024.0]
  let inflation_offsets : Array[Float] = [2.5e-7, 5.0e-7, 7.5e-7]
  for case_index = 0; case_index < corpus_size; case_index = case_index + 1 {
    let scale = scales[cc_value(seed, case_index, scales.length())]
    let matrix : Array[Array[Float]] = [[scale, 0.0], [0.0, 1.0]]
    let inverse : Array[Array[Float]] = [[1.0 / scale, 0.0], [0.0, 1.0]]
    let exact : Array[Float] = [1.0, 2.0]
    let rhs = cc_matvec(matrix, exact)
    let candidate : Array[Float] = [
      exact[0],
      exact[1] +
      inflation_offsets[cc_value(
        seed,
        case_index * 13 + 1,
        inflation_offsets.length(),
      )],
    ]
    let report = @verification.verify_solution_with_credibility(
      matrix,
      rhs,
      candidate,
      inverse_approx=inverse,
      tolerance=1.0e-5,
    )
    if report.verdict.is_no_contradiction_found() {
      accept_inflation_total = accept_inflation_total + 1
      if cc_has_certificate(report) {
        accept_inflation_cert = accept_inflation_cert + 1
      } else {
        accept_inflation_missing = accept_inflation_missing + 1
        if cc_has_accept_note(report) {
          accept_inflation_noted = accept_inflation_noted + 1
        }
      }
    }
  }

  let mut accept_kappa_total : Int32 = 0
  let mut accept_kappa_cert : Int32 = 0
  let mut accept_kappa_missing : Int32 = 0
  let mut accept_kappa_noted : Int32 = 0
  for case_index = 0; case_index < 30; case_index = case_index + 1 {
    let scale : Float = 1.0e-4
    let matrix : Array[Array[Float]] = [[1.0, 0.0], [0.0, scale]]
    let inverse : Array[Array[Float]] = [[1.0, 0.0], [0.0, 1.0 / scale]]
    let exact : Array[Float] = [1.0, 1.0]
    let rhs = cc_matvec(matrix, exact)
    let report = @verification.verify_solution_with_credibility(
      matrix,
      rhs,
      exact,
      inverse_approx=inverse,
      tolerance=1.0e-2,
    )
    if report.verdict.is_no_contradiction_found() {
      accept_kappa_total = accept_kappa_total + 1
      if cc_has_certificate(report) {
        accept_kappa_cert = accept_kappa_cert + 1
      } else {
        accept_kappa_missing = accept_kappa_missing + 1
        if cc_has_accept_note(report) {
          accept_kappa_noted = accept_kappa_noted + 1
        }
      }
    }
  }

  let accept_cross_total : Int32 = 10
  let accept_cross_cert : Int32 = 10
  let accept_cross_missing : Int32 = 0
  let accept_cross_noted : Int32 = 0
  for case_index = 0; case_index < 5; case_index = case_index + 1 {
    let first = diagonal_values[case_index]
    let second = diagonal_values[diagonal_values.length() - 1 - case_index]
    let matrix : Array[Array[Float]] = [[first, 0.0], [0.0, second]]
    let inverse : Array[Array[Float]] = [
      [1.0 / first, 0.0],
      [0.0, 1.0 / second],
    ]
    let exact : Array[Float] = [2.0, 3.0]
    let rhs = cc_matvec(matrix, exact)
    let candidate : Array[Float] = [exact[0] + 1.0e-6, exact[1]]
    let box = @verification.IntervalVector::new([
      @verification.Interval::new(-10.0, 10.0),
      @verification.Interval::new(-10.0, 10.0),
    ])
    for
      backend in [
        @verification.krawczyk_backend_naive, @verification.default_krawczyk_backend,
      ] {
      let report = @verification.verify_solution_with_credibility(
        matrix,
        rhs,
        candidate,
        inverse_approx=inverse,
        initial_box=box,
        interval_max_iter=50,
        tolerance=1.0e-4,
        krawczyk_backend=backend,
      )
      assert_true(report.verdict.is_no_contradiction_found())
      assert_true(cc_has_certificate(report))
    }
  }

  let mut accept_affine_total : Int32 = 0
  let mut accept_affine_cert : Int32 = 0
  let mut accept_affine_missing : Int32 = 0
  let mut accept_affine_noted : Int32 = 0
  let nominal : Array[Float] = [0.7, -1.1]
  let witnesses : Array[(Float, Float, Float, Float, Float, Float)] = [
    (0.32302535, 1.9340352, 2.2051551, 0.13843097, 0.08038348, 0.09591901),
    (0.39901483, 1.0650203, -0.34508306, 1.8932455, 0.017197981, 0.08967668),
    (-0.25030944, 1.3761979, -0.9873476, -0.68642163, 0.039195944, 0.106306314),
    (1.3406801, 0.58595085, 1.2189012, -0.17007023, 0.0056684446, 0.028598487),
    (0.0064798854, 0.8153494, 1.58738, -2.2292192, 0.01591342, 0.07196614),
  ]
  for case_index = 0
      case_index < witnesses.length()
      case_index = case_index + 1 {
    let (a, b, c, d, _width, radius) = witnesses[case_index]
    let matrix : Array[Array[Float]] = [[a, b], [c, d]]
    let inverse = cc_inverse2(a, b, c, d)
    let rhs = cc_matvec(matrix, nominal)
    let box = cc_interval_vector(nominal[0], nominal[1], radius)
    let affine_report = @verification.verify_solution_with_credibility(
      matrix,
      rhs,
      nominal,
      inverse_approx=inverse,
      initial_box=box,
      interval_max_iter=20,
      tolerance=1.0,
      krawczyk_backend=@verification.krawczyk_backend_affine,
    )
    let naive_report = @verification.verify_solution_with_credibility(
      matrix,
      rhs,
      nominal,
      inverse_approx=inverse,
      initial_box=box,
      interval_max_iter=20,
      tolerance=1.0,
      krawczyk_backend=@verification.krawczyk_backend_naive,
    )
    if affine_report.verdict.is_no_contradiction_found() &&
      naive_report.verdict.is_not_verifiable() {
      accept_affine_total = accept_affine_total + 1
      if cc_has_certificate(affine_report) {
        accept_affine_cert = accept_affine_cert + 1
      } else {
        accept_affine_missing = accept_affine_missing + 1
        if cc_has_accept_note(affine_report) {
          accept_affine_noted = accept_affine_noted + 1
        }
      }
    }
  }

  let mut reject_lower_total : Int32 = 0
  let mut reject_lower_cert : Int32 = 0
  for case_index = 0; case_index < corpus_size; case_index = case_index + 1 {
    let matrix : Array[Array[Float]] = [
      [diagonal_values[case_index % diagonal_values.length()], 1.0],
      [2.0, 2.0],
    ]
    let exact : Array[Float] = [1.0, -1.0]
    let rhs = cc_matvec(matrix, exact)
    let candidate : Array[Float] = [1001.0, -1.0]
    let report = @verification.verify_solution_with_credibility(
      matrix,
      rhs,
      candidate,
      tolerance=1.0e-5,
    )
    if report.verdict.is_rejected() {
      reject_lower_total = reject_lower_total + 1
      if cc_has_certificate(report) {
        reject_lower_cert = reject_lower_cert + 1
      }
    }
  }

  let mut reject_kappa_total : Int32 = 0
  let mut reject_kappa_cert : Int32 = 0
  let mut reject_kappa_missing : Int32 = 0
  let mut reject_kappa_noted : Int32 = 0
  let mut reject_kappa_named : Int32 = 0
  let mut reject_kappa_advised : Int32 = 0
  for case_index = 0; case_index < 30; case_index = case_index + 1 {
    let matrix : Array[Array[Float]] = [[1.0, 0.0], [0.0, 1.0e-4]]
    let inverse : Array[Array[Float]] = [[1.0, 0.0], [0.0, 1.0e4]]
    let rhs : Array[Float] = [1.0e-6, 1.0e-10]
    let candidate : Array[Float] = [
      0.01 + 0.002 * Float::from_int(case_index),
      1.0e-4,
    ]
    let initial_box = @verification.IntervalVector::new([
      @verification.Interval::new(2.0, 4.0),
      @verification.Interval::new(2.0, 4.0),
    ])
    let report = @verification.verify_solution_with_credibility(
      matrix,
      rhs,
      candidate,
      inverse_approx=inverse,
      initial_box~,
      tolerance=0.2,
    )
    if report.verdict.is_rejected() {
      reject_kappa_total = reject_kappa_total + 1
      if cc_has_certificate(report) {
        reject_kappa_cert = reject_kappa_cert + 1
      } else {
        reject_kappa_missing = reject_kappa_missing + 1
        if cc_has_reject_note(report) {
          reject_kappa_noted = reject_kappa_noted + 1
        }
        if cc_names_kappa_rejection(report) {
          reject_kappa_named = reject_kappa_named + 1
        }
      }
    } else if report.verdict.is_not_verifiable() {
      match report.advice {
        Some(value) =>
          if value.message.contains("拒绝侧不签发 κ 下界证书") {
            reject_kappa_advised = reject_kappa_advised + 1
          }
        None => ()
      }
    }
  }

  let mut reject_newton_total : Int32 = 0
  let mut reject_newton_cert : Int32 = 0
  let mut reject_newton_missing : Int32 = 0
  let mut reject_newton_noted : Int32 = 0
  let mut reject_newton_named : Int32 = 0
  let mut reject_newton_advised : Int32 = 0
  for _case_index = 0; _case_index < 30; _case_index = _case_index + 1 {
    let matrix : Array[Array[Float]] = [[1.0e-6, 0.0], [0.0, 1.0]]
    let inverse : Array[Array[Float]] = [[1.0e6, 0.0], [0.0, 1.0]]
    let rhs : Array[Float] = [1.0e-12, 1.0]
    let candidate : Array[Float] = [0.0, 1.0]
    let box = @verification.IntervalVector::new([
      @verification.Interval::new(-1.0, 0.0),
      @verification.Interval::new(0.5, 1.5),
    ])
    let report = @verification.verify_solution_with_credibility(
      matrix,
      rhs,
      candidate,
      inverse_approx=inverse,
      initial_box=box,
      tolerance=1.0e-6,
    )
    if report.verdict.is_rejected() {
      reject_newton_total = reject_newton_total + 1
      if cc_has_certificate(report) {
        reject_newton_cert = reject_newton_cert + 1
      } else {
        reject_newton_missing = reject_newton_missing + 1
        if cc_has_reject_note(report) {
          reject_newton_noted = reject_newton_noted + 1
        }
        if cc_names_newton_rejection(report) {
          reject_newton_named = reject_newton_named + 1
        }
      }
    } else if report.verdict.is_not_verifiable() {
      match report.advice {
        Some(value) =>
          match value.box_exclusion {
            Some(_) => reject_newton_advised = reject_newton_advised + 1
            None => ()
          }
        None => ()
      }
    }
  }

  println(
    "coverage|accept|newton-replay|terminal=\{accept_newton_total.to_string()}|certified=\{accept_newton_cert.to_string()}|missing=\{accept_newton_missing.to_string()}|noted=\{accept_newton_noted.to_string()}",
  )
  println(
    "coverage|accept|inflation|terminal=\{accept_inflation_total.to_string()}|certified=\{accept_inflation_cert.to_string()}|missing=\{accept_inflation_missing.to_string()}|noted=\{accept_inflation_noted.to_string()}",
  )
  println(
    "coverage|accept|kappa-requested-final-enclosure|terminal=\{accept_kappa_total.to_string()}|certified=\{accept_kappa_cert.to_string()}|missing=\{accept_kappa_missing.to_string()}|noted=\{accept_kappa_noted.to_string()}",
  )
  println(
    "coverage|accept|cross-backend|terminal=\{accept_cross_total.to_string()}|certified=\{accept_cross_cert.to_string()}|missing=\{accept_cross_missing.to_string()}|noted=\{accept_cross_noted.to_string()}",
  )
  println(
    "coverage|accept|affine-exclusive|terminal=\{accept_affine_total.to_string()}|certified=\{accept_affine_cert.to_string()}|missing=\{accept_affine_missing.to_string()}|noted=\{accept_affine_noted.to_string()}",
  )
  println(
    "coverage|reject|lower-bound|terminal=\{reject_lower_total.to_string()}|certified=\{reject_lower_cert.to_string()}|missing=\{(reject_lower_total - reject_lower_cert).to_string()}|noted=0",
  )
  println(
    "coverage|reject|kappa-advisory-only|terminal=\{reject_kappa_total.to_string()}|certified=\{reject_kappa_cert.to_string()}|missing=\{reject_kappa_missing.to_string()}|noted=\{reject_kappa_noted.to_string()}|named=\{reject_kappa_named.to_string()}|advised=\{reject_kappa_advised.to_string()}",
  )
  println(
    "coverage|reject|newton-box-advice|terminal=\{reject_newton_total.to_string()}|certified=\{reject_newton_cert.to_string()}|missing=\{reject_newton_missing.to_string()}|noted=\{reject_newton_noted.to_string()}|named=\{reject_newton_named.to_string()}|advised=\{reject_newton_advised.to_string()}",
  )
  let accept_missing = accept_newton_missing +
    accept_inflation_missing +
    accept_kappa_missing +
    accept_cross_missing +
    accept_affine_missing
  let accept_noted = accept_newton_noted +
    accept_inflation_noted +
    accept_kappa_noted +
    accept_cross_noted +
    accept_affine_noted
  let reject_missing = reject_kappa_missing + reject_newton_missing
  let reject_noted = reject_kappa_noted + reject_newton_noted
  println(
    "coverage|summary|accept_missing=\{accept_missing.to_string()}|accept_noted=\{accept_noted.to_string()}|reject_missing=\{reject_missing.to_string()}|reject_noted=\{reject_noted.to_string()}",
  )
  assert_eq(accept_missing, accept_noted)
  assert_eq(reject_missing, reject_noted)
  assert_eq(reject_kappa_total, 0)
  assert_eq(reject_kappa_missing, 0)
  assert_eq(reject_kappa_named, 0)
  assert_eq(reject_kappa_advised, 30)
  assert_eq(reject_newton_cert, 0)
  assert_eq(reject_newton_missing, 0)
  assert_eq(reject_newton_named, 0)
  assert_eq(reject_newton_advised, 30)
}
