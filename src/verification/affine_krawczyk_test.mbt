///|
fn ak_inverse2(
  a : Float,
  b : Float,
  c : Float,
  d : Float,
) -> Array[Array[Float]] {
  let det = a * d - b * c
  [[d / det, -(b / det)], [-(c / det), a / det]]
}

///|
fn ak_interval(value : Float, half_width : Float) -> @verification.Interval {
  @verification.Interval::new(value - half_width, value + half_width)
}

///|
fn ak_interval_vector(
  first : Float,
  second : Float,
  half_width : Float,
) -> @verification.IntervalVector {
  @verification.IntervalVector::new([
    ak_interval(first, half_width),
    ak_interval(second, half_width),
  ])
}

///|
fn ak_point_vector(
  first : Float,
  second : Float,
) -> @verification.IntervalVector {
  @verification.IntervalVector::new([
    @verification.Interval::new(first, first),
    @verification.Interval::new(second, second),
  ])
}

///|
fn ak_matrix2(
  a : Float,
  b : Float,
  c : Float,
  d : Float,
  half_width : Float,
) -> Array[Array[@verification.Interval]] {
  [
    [ak_interval(a, half_width), ak_interval(b, half_width)],
    [ak_interval(c, half_width), ak_interval(d, half_width)],
  ]
}

///|
fn ak_matrix2_diagonal(
  first : Float,
  second : Float,
  half_width : Float,
) -> Array[Array[@verification.Interval]] {
  [
    [ak_interval(first, half_width), @verification.Interval::new(0.0, 0.0)],
    [@verification.Interval::new(0.0, 0.0), ak_interval(second, half_width)],
  ]
}

///|
fn ak_result_label(result : @verification.VerificationResult) -> String {
  match result {
    ProvenBounded(_) => "ProvenBounded"
    ProvenContradiction => "ProvenContradiction"
    NotVerifiable => "NotVerifiable"
  }
}

///|
fn ak_box_error_upper(
  candidate : Array[Float],
  box : @verification.IntervalVector,
) -> Float {
  let mut error : Float = 0.0
  for i = 0; i < candidate.length(); i = i + 1 {
    let lower = Float::abs(candidate[i] - box.values[i].lower)
    let upper = Float::abs(candidate[i] - box.values[i].upper)
    let endpoint = Float::max(lower, upper)
    if endpoint > error {
      error = endpoint
    }
  }
  error
}

///|
fn ak_image_width_sum(image : @verification.IntervalVector) -> Double {
  let mut width : Double = 0.0
  for i = 0; i < image.length(); i = i + 1 {
    width = width +
      (image.values[i].upper.to_double() - image.values[i].lower.to_double())
  }
  width
}

///|
fn ak_median(values : Array[Double]) -> Double {
  if values.length() == 0 {
    return 0.0
  }
  let sorted : Array[Double] = Array::make(values.length(), 0.0)
  for i = 0; i < values.length(); i = i + 1 {
    sorted[i] = values[i]
  }
  for i = 0; i < sorted.length(); i = i + 1 {
    let mut minimum = i
    for j = i + 1; j < sorted.length(); j = j + 1 {
      if sorted[j] < sorted[minimum] {
        minimum = j
      }
    }
    let temporary = sorted[i]
    sorted[i] = sorted[minimum]
    sorted[minimum] = temporary
  }
  let middle = sorted.length() / 2
  if sorted.length() % 2 == 1 {
    sorted[middle]
  } else {
    (sorted[middle - 1] + sorted[middle]) * 0.5
  }
}

///|
fn ak_max_abs2(first : Float, second : Float) -> Float {
  Float::max(Float::abs(first), Float::abs(second))
}

///|
fn ak_candidate_residual_norm(
  matrix : Array[Array[Float]],
  b : Array[Float],
  candidate : Array[Float],
) -> Float {
  let n = matrix.length()
  let mut norm : Float = 0.0
  for i = 0; i < n; i = i + 1 {
    let mut value : Float = b[i]
    for j = 0; j < n; j = j + 1 {
      value = value - matrix[i][j] * candidate[j]
    }
    let magnitude = Float::abs(value)
    if magnitude > norm {
      norm = magnitude
    }
  }
  norm
}

///|
priv struct AkWitnessSummary {
  case_count : Int32
  witness_count : Int32
  median_ratio : Double
}

///|
// 十个固定夹具：A 含区间宽度、远离对角占优、条件数温和，候选为标称真解。
// 单步 Krawczyk 已足够区分两个后端：naive 未严格收缩，仿射共享 A 符号后严格收缩。
fn ak_run_witness_corpus(emit : Bool) -> AkWitnessSummary {
  let nominal_solution : Array[Float] = [0.7, -1.1]
  let cases : Array[(Float, Float, Float, Float, Float, Float)] = [
    (0.32302535, 1.9340352, 2.2051551, 0.13843097, 0.08038348, 0.09591901),
    (0.39901483, 1.0650203, -0.34508306, 1.8932455, 0.017197981, 0.08967668),
    (-0.25030944, 1.3761979, -0.9873476, -0.68642163, 0.039195944, 0.106306314),
    (1.3406801, 0.58595085, 1.2189012, -0.17007023, 0.0056684446, 0.028598487),
    (0.0064798854, 0.8153494, 1.58738, -2.2292192, 0.01591342, 0.07196614),
    (0.007389706, 1.7890333, -2.019547, -0.025807718, 0.0653972, 0.07127297),
    (-1.9296745, 2.397468, 1.4371853, 2.0090148, 0.07975431, 0.09556466),
    (1.121569, 1.6053739, -0.95718956, 1.8115754, 0.04521209, 0.08531386),
    (-0.5043177, 2.2736018, -1.4621735, -2.027069, 0.07716009, 0.16218138),
    (-1.6624596, 2.3994145, -2.2641125, 0.57217216, 0.059968837, 0.10568872),
  ]
  let ratios : Array[Double] = []
  let mut witness_count : Int32 = 0
  for case_index = 0; case_index < cases.length(); case_index = case_index + 1 {
    let (a, b, c, d, width, radius) = cases[case_index]
    let matrix = ak_matrix2(a, b, c, d, width)
    let rhs_first = a * nominal_solution[0] + b * nominal_solution[1]
    let rhs_second = c * nominal_solution[0] + d * nominal_solution[1]
    let rhs = ak_point_vector(rhs_first, rhs_second)
    let inverse = ak_inverse2(a, b, c, d)
    let initial_box = ak_interval_vector(
      nominal_solution[0],
      nominal_solution[1],
      radius,
    )
    let naive = @verification.interval_newton(
      matrix,
      rhs,
      inverse,
      initial_box,
      1,
      1.0e-9,
      krawczyk_backend=@verification.krawczyk_backend_naive,
    )
    let affine = @verification.interval_newton(
      matrix,
      rhs,
      inverse,
      initial_box,
      1,
      1.0e-9,
      krawczyk_backend=@verification.krawczyk_backend_affine,
    )
    let naive_label = ak_result_label(naive)
    let affine_label = ak_result_label(affine)
    if emit {
      println(
        "witness case=\{case_index.to_string()} naive=\{naive_label} affine=\{affine_label}",
      )
    }
    if naive_label == "NotVerifiable" && affine_label == "ProvenBounded" {
      witness_count = witness_count + 1
    }
    match
      (
        @verification.try_krawczyk_operator(matrix, rhs, inverse, initial_box),
        @verification.try_krawczyk_operator_affine(
          matrix, rhs, inverse, initial_box,
        ),
      ) {
      (Ok(naive_image), Ok(affine_image)) => {
        let naive_width = ak_image_width_sum(naive_image)
        let affine_width = ak_image_width_sum(affine_image)
        if naive_width > 0.0 {
          ratios.push(affine_width / naive_width)
        }
      }
      _ => abort("witness image computation failed")
    }
  }
  let median_ratio = ak_median(ratios)
  if emit {
    println(
      "witness width ratio: count=\{witness_count.to_string()} median=\{median_ratio.to_string()}",
    )
  }
  { case_count: cases.length(), witness_count, median_ratio, }
}

///|
test "affine krawczyk single-step witness corpus" {
  let summary = ak_run_witness_corpus(true)
  assert_true(summary.case_count >= 10)
  assert_eq(summary.witness_count, summary.case_count)
  assert_true(summary.median_ratio < 1.0)
}

///|
// 接受语料（advisory-only）：naive 接受的每一例，仿射不得退回拒绝或不可验证；
// 候选端点误差上界不得小于真实误差。仿射回退到 naive 壳时允许舍入级宽度差，
// 但相对 naive 超过 1e-4 的放宽仍计为违例。判决链始终只走 naive。
test "affine krawczyk preserves acceptance and reports sound bounds" {
  let diagonal_first : Array[Float] = [1.5, 2.0, 2.5, 3.0]
  let diagonal_second : Array[Float] = [1.2, 2.0, 3.5]
  let widths : Array[Float] = [0.0, 0.001, 0.005]
  let shifts : Array[Float] = [0.0, 1.0e-7, -1.0e-7]
  let ratios : Array[Double] = []
  let mut checked : Int32 = 0
  let mut accepted_pairs : Int32 = 0
  let mut acceptance_flips : Int32 = 0
  let mut bound_violations : Int32 = 0
  let mut raw_bound_misses : Int32 = 0
  let mut max_bound_relative_excess : Double = 0.0
  let mut false_accepts : Int32 = 0
  for case_index = 0; case_index < 36; case_index = case_index + 1 {
    let first = diagonal_first[case_index % diagonal_first.length()]
    let second = diagonal_second[case_index % diagonal_second.length()]
    let width = widths[case_index % widths.length()]
    let true_first : Float = 0.5 + 0.1 * Float::from_int(case_index % 5)
    let true_second : Float = -1.0 + 0.1 * Float::from_int(case_index % 7)
    let shift_first = shifts[case_index % shifts.length()]
    let shift_second = shifts[(case_index + 1) % shifts.length()]
    let candidate : Array[Float] = [
      true_first + shift_first,
      true_second + shift_second,
    ]
    let true_error = ak_max_abs2(shift_first, shift_second)
    let matrix = ak_matrix2_diagonal(first, second, width)
    let rhs = ak_point_vector(first * true_first, second * true_second)
    let inverse : Array[Array[Float]] = [
      [1.0 / first, 0.0],
      [0.0, 1.0 / second],
    ]
    let initial_box = ak_interval_vector(candidate[0], candidate[1], 1.0)
    let naive = @verification.interval_newton(
      matrix,
      rhs,
      inverse,
      initial_box,
      20,
      1.0e-6,
      krawczyk_backend=@verification.krawczyk_backend_naive,
    )
    let affine = @verification.interval_newton(
      matrix,
      rhs,
      inverse,
      initial_box,
      20,
      1.0e-6,
      krawczyk_backend=@verification.krawczyk_backend_affine,
    )
    checked = checked + 1
    match (naive, affine) {
      (ProvenBounded(naive_box), ProvenBounded(affine_box)) => {
        accepted_pairs = accepted_pairs + 1
        let naive_bound = ak_box_error_upper(candidate, naive_box)
        let affine_bound = ak_box_error_upper(candidate, affine_box)
        if affine_bound > naive_bound {
          raw_bound_misses = raw_bound_misses + 1
          let excess = (affine_bound - naive_bound).to_double()
          let relative_excess = if naive_bound > 0.0 {
            excess / naive_bound.to_double()
          } else {
            excess
          }
          if relative_excess > max_bound_relative_excess {
            max_bound_relative_excess = relative_excess
          }
          if relative_excess > 1.0e-4 {
            bound_violations = bound_violations + 1
          }
        }
        if true_error > affine_bound {
          false_accepts = false_accepts + 1
        }
        if naive_bound > 0.0 {
          ratios.push(affine_bound.to_double() / naive_bound.to_double())
        }
      }
      (ProvenBounded(_), _) => acceptance_flips = acceptance_flips + 1
      (_, ProvenBounded(_)) =>
        // A tightening outside the naive acceptance set is not a regression.
        ()
      _ => ()
    }
  }
  let median_ratio = ak_median(ratios)
  println(
    "accepted corpus: checked=\{checked.to_string()} accepted_pairs=\{accepted_pairs.to_string()} acceptance_flips=\{acceptance_flips.to_string()} bound_violations=\{bound_violations.to_string()} raw_bound_misses=\{raw_bound_misses.to_string()} max_bound_relative_excess=\{max_bound_relative_excess.to_string()} false_accepts=\{false_accepts.to_string()} median_bound_ratio=\{median_ratio.to_string()}",
  )
  assert_eq(checked, 36)
  assert_eq(accepted_pairs, checked)
  assert_eq(acceptance_flips, 0)
  assert_eq(bound_violations, 0)
  assert_eq(false_accepts, 0)
}

///|
fn ak_verify(
  matrix : Array[Array[Float]],
  b : Array[Float],
  candidate : Array[Float],
  inverse : Array[Array[Float]],
  initial_box : @verification.IntervalVector?,
  tolerance : Float,
  backend : @verification.KrawczykBackend,
) -> @verification.CredibilityReport {
  match initial_box {
    Some(box) =>
      @verification.verify_solution_with_credibility(
        matrix,
        b,
        candidate,
        inverse_approx=inverse,
        initial_box=box,
        interval_max_iter=20,
        tolerance~,
        krawczyk_backend=backend,
      )
    None =>
      @verification.verify_solution_with_credibility(
        matrix,
        b,
        candidate,
        inverse_approx=inverse,
        interval_max_iter=20,
        tolerance~,
        krawczyk_backend=backend,
      )
  }
}

///|
// 下界拒绝门在 Krawczyk 之前执行；两个后端必须逐字一致，不得有旁路。
test "affine backend leaves veto paths unchanged" {
  let diagonal : Array[Array[Float]] = [
    [4.0, 0.0, 0.0],
    [0.0, 3.0, 0.0],
    [0.0, 0.0, 2.0],
  ]
  let diagonal_inverse : Array[Array[Float]] = [
    [0.25, 0.0, 0.0],
    [0.0, 1.0 / 3.0, 0.0],
    [0.0, 0.0, 0.5],
  ]
  let diagonal_rhs : Array[Float] = [4.0, 6.0, 6.0]
  let large_candidate : Array[Float] = [101.0, 2.0, 3.0]
  let diagonal_box = @verification.IntervalVector::new([
    @verification.Interval::new(-10.0, 10.0),
    @verification.Interval::new(-10.0, 10.0),
    @verification.Interval::new(-10.0, 10.0),
  ])
  let naive_large = ak_verify(
    diagonal,
    diagonal_rhs,
    large_candidate,
    diagonal_inverse,
    Some(diagonal_box),
    1.0e-6,
    @verification.krawczyk_backend_naive,
  )
  let affine_large = ak_verify(
    diagonal,
    diagonal_rhs,
    large_candidate,
    diagonal_inverse,
    Some(diagonal_box),
    1.0e-6,
    @verification.krawczyk_backend_affine,
  )
  assert_eq(naive_large.verdict.label(), affine_large.verdict.label())
  assert_eq(naive_large.used_method.label(), affine_large.used_method.label())
  assert_eq(naive_large.reason, affine_large.reason)
  let neumann_matrix : Array[Array[Float]] = [[0.0, 1.0], [1.0, 0.0]]
  let neumann_rhs : Array[Float] = [2.0, 1.0]
  let neumann_candidate : Array[Float] = [1.0, 2.0]
  let zero_inverse : Array[Array[Float]] = [[0.0, 0.0], [0.0, 0.0]]
  let naive_neumann = ak_verify(
    neumann_matrix,
    neumann_rhs,
    neumann_candidate,
    zero_inverse,
    None,
    1.0e-12,
    @verification.krawczyk_backend_naive,
  )
  let affine_neumann = ak_verify(
    neumann_matrix,
    neumann_rhs,
    neumann_candidate,
    zero_inverse,
    None,
    1.0e-12,
    @verification.krawczyk_backend_affine,
  )
  assert_eq(naive_neumann.verdict.label(), affine_neumann.verdict.label())
  assert_eq(
    naive_neumann.used_method.label(),
    affine_neumann.used_method.label(),
  )
  assert_eq(naive_neumann.reason, affine_neumann.reason)
  println(
    "veto parity: large=\{naive_large.verdict.label()} neumann=\{naive_neumann.verdict.label()}",
  )
}

///|
// 仿射允许把 na?ve 的区间矛盾降为不可验证，因为两套过近似不互相嵌套；
// 禁止反方向：naive 不可验证而仿射矛盾，或 naive 接受而仿射不接受。
test "affine backend contradiction deviations are bounded" {
  let nominal_solution : Array[Float] = [0.7, -1.1]
  let cases : Array[(Float, Float, Float, Float, Float)] = [
    (0.32302535, 1.9340352, 2.2051551, 0.13843097, 0.08038348),
    (0.39901483, 1.0650203, -0.34508306, 1.8932455, 0.017197981),
    (-0.25030944, 1.3761979, -0.9873476, -0.68642163, 0.039195944),
    (1.3406801, 0.58595085, 1.2189012, -0.17007023, 0.0056684446),
    (0.0064798854, 0.8153494, 1.58738, -2.2292192, 0.01591342),
    (0.007389706, 1.7890333, -2.019547, -0.025807718, 0.0653972),
  ]
  let centers : Array[Float] = [0.0, 0.5, 1.0, 2.0, 4.0]
  let radii : Array[Float] = [0.02, 0.08, 0.2]
  let mut checked : Int32 = 0
  let mut downgrades : Int32 = 0
  let mut reverse_rejections : Int32 = 0
  let mut reverse_acceptance : Int32 = 0
  for case_index = 0; case_index < cases.length(); case_index = case_index + 1 {
    let (a, b, c, d, width) = cases[case_index]
    let matrix_values : Array[Array[Float]] = [[a, b], [c, d]]
    let matrix = ak_matrix2(a, b, c, d, width)
    let rhs = ak_point_vector(
      a * nominal_solution[0] + b * nominal_solution[1],
      c * nominal_solution[0] + d * nominal_solution[1],
    )
    let inverse = ak_inverse2(a, b, c, d)
    for center_index = 0
        center_index < centers.length()
        center_index = center_index + 1 {
      for radius_index = 0
          radius_index < radii.length()
          radius_index = radius_index + 1 {
        let center = centers[center_index]
        let radius = radii[radius_index]
        let initial_box = ak_interval_vector(center, center + 0.5, radius)
        let candidate : Array[Float] = [center, center + 0.5]
        let naive = @verification.interval_newton(
          matrix,
          rhs,
          inverse,
          initial_box,
          20,
          1.0e-9,
          krawczyk_backend=@verification.krawczyk_backend_naive,
        )
        let affine = @verification.interval_newton(
          matrix,
          rhs,
          inverse,
          initial_box,
          20,
          1.0e-9,
          krawczyk_backend=@verification.krawczyk_backend_affine,
        )
        let naive_label = ak_result_label(naive)
        let affine_label = ak_result_label(affine)
        checked = checked + 1
        if naive_label == "ProvenContradiction" &&
          affine_label == "NotVerifiable" {
          downgrades = downgrades + 1
          let residual = ak_candidate_residual_norm(
            matrix_values,
            [rhs.values[0].lower, rhs.values[1].lower],
            candidate,
          )
          println(
            "contradiction downgrade: case=\{case_index.to_string()} center=\{center.to_string()} radius=\{radius.to_string()} residual_inf=\{residual.to_string()} reason=affine over-enclosure is wider than the naive contradiction certificate",
          )
        }
        if naive_label == "NotVerifiable" &&
          affine_label == "ProvenContradiction" {
          reverse_rejections = reverse_rejections + 1
        }
        if naive_label == "ProvenBounded" && affine_label != "ProvenBounded" {
          reverse_acceptance = reverse_acceptance + 1
        }
      }
    }
  }
  println(
    "deviation corpus: checked=\{checked.to_string()} downgrades=\{downgrades.to_string()} reverse_rejections=\{reverse_rejections.to_string()} reverse_acceptance=\{reverse_acceptance.to_string()}",
  )
  assert_eq(checked, cases.length() * centers.length() * radii.length())
  assert_eq(reverse_rejections, 0)
  assert_eq(reverse_acceptance, 0)
}
