///|
/// Three-state conclusion about whether a solution can be trusted.
///
/// `NoContradictionFound` means interval Newton certified a bounded box, or a
/// strict Neumann-series error upper bound is below the configured threshold.
/// It remains a falsification-layer result, not a correctness guarantee.
/// `Rejected` is produced by a candidate-specific error lower bound above the
/// threshold, by a Krawczyk contradiction, or by a strict relative-error lower
/// bound above the threshold. `NotVerifiableFromResidual` means no strict path
/// decides.
pub(all) enum CredibilityVerdict {
  /// 本结论**不构成正确性保证**。它仅表示：在候选误差下界、残差容差、
  /// 条件数阈值与误差上界检验下，未发现足以否定该解的证据。肯定性结论由
  /// 区间 Newton 或 Neumann 级数严格上界支撑；幂迭代下界不参与判定。
  /// 本库定位是证伪层 / 矛盾检测层，只报真阳性，不声称避免假阳性。
  NoContradictionFound
  Rejected
  NotVerifiableFromResidual
}

///|
/// Verification path that produced, or failed to produce, a verdict.
pub(all) enum VerificationMethod {
  IntervalNewton
  CandidateEnclosure
  StrictKappaUpper
  /// Also identifies the box-independent candidate error lower-bound veto.
  None
}

///|
pub fn VerificationMethod::label(self : VerificationMethod) -> String {
  match self {
    IntervalNewton => "IntervalNewton"
    CandidateEnclosure => "CandidateEnclosure"
    StrictKappaUpper => "StrictKappaUpper"
    None => "None"
  }
}

///|
pub fn CredibilityVerdict::label(self : CredibilityVerdict) -> String {
  match self {
    NoContradictionFound => "NoContradictionFound"
    Rejected => "Rejected"
    NotVerifiableFromResidual => "NotVerifiableFromResidual"
  }
}

///|
pub fn CredibilityVerdict::is_no_contradiction_found(
  self : CredibilityVerdict,
) -> Bool {
  match self {
    NoContradictionFound => true
    _ => false
  }
}

///|
pub fn CredibilityVerdict::is_rejected(self : CredibilityVerdict) -> Bool {
  match self {
    Rejected => true
    _ => false
  }
}

///|
pub fn CredibilityVerdict::is_not_verifiable(self : CredibilityVerdict) -> Bool {
  match self {
    NotVerifiableFromResidual => true
    _ => false
  }
}

///|
/// Credibility report for a candidate solution.
///
/// `error_upper_bound` is present for `NoContradictionFound` produced by the
/// strict Neumann path. It is the strictly rounded relative-error upper bound.
/// `used_method` records the strict path. `kappa_upper` is the strict
/// Neumann-series bound when available, and `interval_radius` is the certified
/// Krawczyk box radius when interval Newton produced a bounded result.
/// `candidate_distance_upper` and `candidate_error_upper` are present when a
/// bounded Krawczyk box supports acceptance through the candidate-aware
/// enclosure predicate. The latter is the outward-rounded maximum distance
/// from the candidate to either endpoint of the certified box in each
/// component. `certificate` carries a self-contained terminal certificate when
/// the verdict is backed by the certificate-enabled acceptance, lower-bound, or
/// Newton-contradiction path; `NotVerifiableFromResidual` never carries one.
pub struct CredibilityReport {
  verdict : CredibilityVerdict
  residual_norm : Float
  relative_residual : Float
  condition_estimate : ConditionEstimate
  error_upper_bound : Double?
  reason : String
  used_method : VerificationMethod
  kappa_upper : Float?
  interval_radius : Float?
  candidate_distance_upper : Float?
  candidate_error_upper : Float?
  certificate : CredibilityCertificate?
}

///|
pub fn CredibilityReport::new(
  verdict : CredibilityVerdict,
  residual_norm : Float,
  relative_residual : Float,
  condition_estimate : ConditionEstimate,
  error_upper_bound : Double?,
  reason : String,
  used_method : VerificationMethod,
  kappa_upper : Float?,
  interval_radius : Float?,
  candidate_distance_upper? : Float,
  candidate_error_upper? : Float,
  certificate? : CredibilityCertificate,
) -> CredibilityReport {
  {
    verdict,
    residual_norm,
    relative_residual,
    condition_estimate,
    error_upper_bound,
    reason,
    used_method,
    kappa_upper,
    interval_radius,
    candidate_distance_upper,
    candidate_error_upper,
    certificate,
  }
}

///|
fn report_with_reason(
  report : CredibilityReport,
  reason : String,
) -> CredibilityReport {
  match (report.candidate_distance_upper, report.candidate_error_upper) {
    (Some(distance), Some(combined)) =>
      CredibilityReport::new(
        report.verdict,
        report.residual_norm,
        report.relative_residual,
        report.condition_estimate,
        report.error_upper_bound,
        reason,
        report.used_method,
        report.kappa_upper,
        report.interval_radius,
        candidate_distance_upper=distance,
        candidate_error_upper=combined,
      )
    _ =>
      CredibilityReport::new(
        report.verdict,
        report.residual_norm,
        report.relative_residual,
        report.condition_estimate,
        report.error_upper_bound,
        reason,
        report.used_method,
        report.kappa_upper,
        report.interval_radius,
      )
  }
}

///|
/// Name the proof path of a terminal rejection that has no replayable
/// certificate. The explicit `certificate == None` remains visible to callers;
/// the reason text only explains why that terminal conclusion cannot yet be
/// replayed by the minimal certificate verifier.
fn unreplayable_rejection_note(report : CredibilityReport) -> String {
  match report.used_method {
    IntervalNewton =>
      "该拒绝由 Newton 矛盾判定，但固定 naive 重放未能复现 X ∩ K(X) = ∅，暂不可第三方重放。"
    StrictKappaUpper =>
      "该拒绝由 κ 严格下界判定，重放证明暂未纳入证书体系。"
    CandidateEnclosure | None => "该拒绝结论暂不可第三方重放。"
  }
}

///|
/// Terminal reports without a replayable certificate must say so explicitly.
/// This keeps the contract's promise no larger than observable behavior.
fn finalize_terminal_report(report : CredibilityReport) -> CredibilityReport {
  match report.certificate {
    Some(_) => report
    None =>
      if report.verdict.is_no_contradiction_found() {
        if report.reason.contains("该接受结论暂不可第三方重放") {
          report
        } else {
          report_with_reason(
            report,
            "\{report.reason} 该接受结论暂不可第三方重放。",
          )
        }
      } else if report.verdict.is_rejected() {
        let note = unreplayable_rejection_note(report)
        if report.reason.contains(note) {
          report
        } else {
          report_with_reason(report, "\{report.reason} \{note}")
        }
      } else {
        report
      }
  }
}

///|
fn sanitize_residual_tolerance(value : Float) -> Float {
  if is_finite(value) && value >= 0.0 {
    value
  } else {
    verification_tolerance
  }
}

///|
fn sanitize_condition_threshold(value : Float) -> Float {
  if is_finite(value) && value > 0.0 {
    value
  } else {
    default_condition_threshold
  }
}

///|
fn unestimated_condition() -> ConditionEstimate {
  ConditionEstimate::new(
    positive_infinity(),
    false,
    false,
    0.0,
    0.0,
    0,
    false,
    0.0,
    0.0,
    0.0,
  )
}

///|
fn jacobi_inverse_approx(matrix : Array[Array[Float]]) -> Array[Array[Float]] {
  let n = matrix.length()
  let result : Array[Array[Float]] = Array::make(n, [])
  for i = 0; i < n; i = i + 1 {
    let row : Array[Float] = Array::make(n, 0.0)
    if i < matrix[i].length() {
      let diagonal = matrix[i][i]
      if is_finite(diagonal) && diagonal != 0.0 {
        let reciprocal : Float = 1.0 / diagonal
        if is_finite(reciprocal) {
          row[i] = reciprocal
        }
      }
    }
    result[i] = row
  }
  result
}

///|
fn interval_box_contains_point(
  box : IntervalVector,
  point : Array[Float],
) -> Bool {
  if box.length() != point.length() {
    return false
  }
  for i = 0; i < point.length(); i = i + 1 {
    let value = box.values[i]
    if point[i] < value.lower || point[i] > value.upper {
      return false
    }
  }
  true
}

///|
/// Componentwise infinity-norm upper bound for the distance from `x_hat` to a
/// closed interval box.
///
/// For each component this computes
///
/// ```text
/// max(0, x_hat_j - upper_j, lower_j - x_hat_j)
/// ```
///
/// with upward rounding on the subtractions, positive component gaps, and the
/// final maximum. If `x_hat` is strictly inside the box, the distance is zero;
/// on a boundary, outward rounding may report one ulp of positive distance.
fn distance_to_box_upper(x_hat : Array[Float], box : IntervalVector) -> Float {
  if x_hat.length() != box.length() {
    return positive_infinity()
  }
  let mut distance : Float = 0.0
  for i = 0; i < x_hat.length(); i = i + 1 {
    if !x_hat[i].is_nan() &&
      !x_hat[i].is_inf() &&
      !box.values[i].lower.is_nan() &&
      !box.values[i].lower.is_inf() &&
      !box.values[i].upper.is_nan() &&
      !box.values[i].upper.is_inf() {
      let upper_gap = next_up(x_hat[i] - box.values[i].upper)
      let lower_gap = next_up(box.values[i].lower - x_hat[i])
      let positive_gap = Float::max(upper_gap, lower_gap)
      if positive_gap > 0.0 {
        let component = next_up(positive_gap)
        if component > distance {
          distance = component
        }
      }
    } else {
      return positive_infinity()
    }
  }
  if distance > 0.0 {
    next_up(distance)
  } else {
    0.0
  }
}

///|
/// Candidate-specific error upper bound derived from a certified enclosure.
///
/// If every coordinate of the true solution lies in `box`, then for every
/// component
///
/// ```text
/// |x_hat_j - x*_j| <= max(|x_hat_j - lower_j|, |x_hat_j - upper_j|)
/// ```
///
/// because the absolute value is convex and its maximum on an interval is
/// attained at an endpoint. Taking the maximum over components and rounding
/// every subtraction upward gives a sound infinity-norm certificate.
///
/// This is intentionally stricter than `d(x_hat, B) + rad(B)` with a
/// half-width radius. That shorter expression is only sufficient when the
/// true solution is the box midpoint (or the box is centred at the candidate);
/// for an asymmetric certified box it can understate the distance to the
/// farther face.
fn enclosure_error_upper(x_hat : Array[Float], box : IntervalVector) -> Float {
  if x_hat.length() != box.length() {
    return positive_infinity()
  }
  let mut error : Float = 0.0
  for i = 0; i < x_hat.length(); i = i + 1 {
    if x_hat[i].is_nan() ||
      x_hat[i].is_inf() ||
      box.values[i].lower.is_nan() ||
      box.values[i].lower.is_inf() ||
      box.values[i].upper.is_nan() ||
      box.values[i].upper.is_inf() ||
      box.values[i].lower > box.values[i].upper {
      return positive_infinity()
    }
    let lower_gap = next_up(Float::abs(x_hat[i] - box.values[i].lower))
    let upper_gap = next_up(Float::abs(x_hat[i] - box.values[i].upper))
    let component = next_up(Float::max(lower_gap, upper_gap))
    if component > error {
      error = component
    }
  }
  if error > 0.0 {
    next_up(error)
  } else {
    0.0
  }
}

///|
/// Strict upper bound for `||A||_inf`, the maximum row absolute sum.
///
/// Every non-zero accumulation is rounded upward with `next_up`. The caller
/// validates the matrix first; non-finite sums fail closed as positive infinity.
fn norm_upper_inf(matrix : Array[Array[Float]]) -> Float {
  let mut norm : Float = 0.0
  for row in matrix {
    let mut row_sum : Float = 0.0
    for value in row {
      let magnitude = Float::abs(value)
      if magnitude != 0.0 {
        row_sum = next_up(row_sum + magnitude)
        if !is_finite(row_sum) {
          return positive_infinity()
        }
      }
    }
    if row_sum > norm {
      norm = row_sum
    }
  }
  norm
}

///|
/// Interval enclosure of one residual component `b_i - sum_j A_ij x_j`.
///
/// The accumulator starts as the point interval `[b_i, b_i]`. Every product is
/// formed with `Interval::mul`, every subtraction with `Interval::sub`, and all
/// operations round outward. Any invalid input, overflow, NaN, or interval
/// operation error makes the certificate unavailable.
fn residual_interval_row(
  matrix : Array[Array[Float]],
  b : Array[Float],
  x : Array[Float],
  i : Int32,
) -> Interval? {
  let n = matrix.length()
  if i < 0 || i >= n || b.length() != n || x.length() != n {
    return Option::None
  }
  let row = matrix[i]
  if row.length() != n {
    return Option::None
  }
  let mut residual = Interval::new(b[i], b[i])
  for j = 0; j < n; j = j + 1 {
    let product_interval = Interval::new(row[j], row[j])
    let x_interval = Interval::new(x[j], x[j])
    let product = match product_interval.mul(x_interval) {
      Ok(value) => value
      Err(_) => return Option::None
    }
    residual = match residual.sub(product) {
      Ok(value) => value
      Err(_) => return Option::None
    }
    if !residual.is_valid() {
      return Option::None
    }
  }
  Option::Some(residual)
}

///|
/// Rigorous lower bound for `||b - A x||_inf`.
///
/// For each residual interval `[l, u]`, the absolute-value lower bound is zero
/// when the interval contains zero and `min(|l|, |u|)` otherwise. The maximum
/// over components bounds the infinity norm from below; the final result is
/// rounded downward. Any unavailable row interval makes the whole certificate
/// unavailable.
fn r_lower_inf(
  matrix : Array[Array[Float]],
  b : Array[Float],
  x : Array[Float],
) -> Float? {
  if matrix.length() != b.length() {
    return Option::None
  }
  let mut lower : Float = 0.0
  for i = 0; i < matrix.length(); i = i + 1 {
    let residual = match residual_interval_row(matrix, b, x, i) {
      Option::Some(value) => value
      Option::None => return Option::None
    }
    let component : Float = if residual.lower <= 0.0 && residual.upper >= 0.0 {
      0.0
    } else {
      Float::min(Float::abs(residual.lower), Float::abs(residual.upper))
    }
    if component > lower {
      lower = component
    }
  }
  if lower == 0.0 {
    Option::Some(0.0)
  } else {
    Option::Some(next_down(lower))
  }
}

///|
/// Candidate-specific error lower bound without a condition number.
///
/// For a consistent, invertible system and any exact solution `x`,
///
/// ```text
/// b - A x_hat = A (x - x_hat)
/// ||b - A x_hat||_inf <= ||A||_inf * ||x - x_hat||_inf
/// ```
///
/// and therefore
///
/// ```text
/// ||e(x_hat)||_inf >= ||b - A x_hat||_inf / ||A||_inf.
/// ```
///
/// The residual lower bound is derived from outward-rounded interval rows and
/// the row-sum matrix norm is rounded upward. The certificate chain is
///
/// ```text
/// ||x - x_hat||_inf >= ||b - A x_hat||_inf / ||A||_inf
///                    >= r_lower / norm_upper.
/// ```
///
/// This path depends only on the candidate, never on an initial interval box or
/// a condition number. If the interval residual certificate is unavailable, the
/// result is `None` so the caller skips this gate rather than rejecting.
fn lower_bound_candidate(
  matrix : Array[Array[Float]],
  b : Array[Float],
  x : Array[Float],
) -> Float? {
  let r_lower = match r_lower_inf(matrix, b, x) {
    Option::Some(value) => value
    Option::None => return Option::None
  }
  let norm_upper = norm_upper_inf(matrix)
  if !is_finite(r_lower) ||
    !is_finite(norm_upper) ||
    r_lower < 0.0 ||
    norm_upper <= 0.0 {
    return Option::None
  }
  if r_lower == 0.0 {
    return Option::Some(0.0)
  }
  let quotient = r_lower / norm_upper
  if quotient.is_nan() {
    return Option::None
  }
  if quotient.is_inf() {
    return Option::Some(positive_infinity())
  }
  let d_lower = next_down(quotient)
  if d_lower < 0.0 {
    Option::Some(0.0)
  } else {
    Option::Some(d_lower)
  }
}

///|
fn strict_kappa_report(
  matrix : Array[Array[Float]],
  b : Array[Float],
  x : Array[Float],
  residual_norm : Float,
  relative_residual : Float,
  estimate : ConditionEstimate,
  inverse_approx : Array[Array[Float]],
  interval_radius : Float?,
  threshold : Float,
) -> CredibilityReport {
  let report = match compute_kappa_upper(matrix, inverse_approx) {
    Option::None =>
      CredibilityReport::new(
        NotVerifiableFromResidual,
        residual_norm,
        relative_residual,
        estimate,
        Option::None,
        "Neumann 级数严格条件数上界不可用（||I - A R||_inf >= 1 或输入无效），无法完成严格判定。",
        VerificationMethod::None,
        Option::None,
        interval_radius,
      )
    Some(kappa_upper) => {
      let lower = strict_residual_bound(
        matrix, b, x, inverse_approx, kappa_upper,
      )
      let upper = strict_error_upper_bound(
        matrix, b, x, inverse_approx, kappa_upper,
      )
      if lower > threshold {
        CredibilityReport::new(
          Rejected,
          residual_norm,
          relative_residual,
          estimate,
          Option::None,
          "严格相对误差下界 \{lower.to_string()} 超过阈值 \{threshold.to_string()}（kappa_upper = \{kappa_upper.to_string()}）。",
          VerificationMethod::StrictKappaUpper,
          Some(kappa_upper),
          interval_radius,
        )
      } else if upper <= threshold {
        CredibilityReport::new(
          NoContradictionFound,
          residual_norm,
          relative_residual,
          estimate,
          Some(upper.to_double()),
          "Neumann 级数严格相对误差上界 \{upper.to_string()} 不超过阈值 \{threshold.to_string()}，未发现矛盾（kappa_upper = \{kappa_upper.to_string()}）。本结论不构成正确性保证。",
          VerificationMethod::StrictKappaUpper,
          Some(kappa_upper),
          interval_radius,
        )
      } else {
        CredibilityReport::new(
          NotVerifiableFromResidual,
          residual_norm,
          relative_residual,
          estimate,
          Option::None,
          "严格相对误差区间 [\{lower.to_string()}, \{upper.to_string()}] 跨越阈值 \{threshold.to_string()}，无法判定。",
          VerificationMethod::StrictKappaUpper,
          Some(kappa_upper),
          interval_radius,
        )
      }
    }
  }
  finalize_terminal_report(report)
}

///|
/// Relative half-width used to seed the self-certifying inflation box.
let inflation_initial_epsilon : Float = 1.0e-10

///|
/// Multiplicative radius growth applied after a failed strict-containment test.
let inflation_growth_epsilon : Float = 0.1

///|
/// Hard upper bound on self-inflation iterations.
let inflation_kmax : Int32 = 512

///|
/// Stop expanding once a component radius exceeds this multiple of its scale.
let inflation_radius_max : Float = 1.0e6

///|
priv struct InflationOutcome {
  result : VerificationResult
  iterations : Int32
  stop_reason : String
  proof_box : IntervalVector?
}

///|
/// Build the initial self-certification box `x_hat +/- delta0`, where
/// `delta0_j = inflation_initial_epsilon * max(1, |x_hat_j|)`. Endpoints are
/// rounded outward so that a sub-ulp delta still produces a non-degenerate
/// interval instead of collapsing to a point.
fn inflation_initial_box(x_hat : Array[Float]) -> IntervalVector? {
  let n = x_hat.length()
  let values : Array[Interval] = Array::make(n, Interval::new(0.0, 0.0))
  for i = 0; i < n; i = i + 1 {
    if !is_finite(x_hat[i]) {
      return Option::None
    }
    let scale = Float::max(1.0, Float::abs(x_hat[i]))
    let delta = next_up(inflation_initial_epsilon * scale)
    let lower = next_down(x_hat[i] - delta)
    let upper = next_up(x_hat[i] + delta)
    if !is_finite(lower) || !is_finite(upper) || lower > upper {
      return Option::None
    }
    values[i] = Interval::new(lower, upper)
  }
  Option::Some(IntervalVector::new(values))
}

///|
/// Expand every component around the current midpoint by
/// `next_up(next_up(r * (1 + epsilon_inf)) + delta0)`. The boolean result is
/// true when the relative radius exceeds `Rmax`; in that case the caller stops
/// as `NotVerifiable` rather than expanding without a bound.
fn inflation_expand_box(
  box : IntervalVector,
  delta0 : Array[Float],
) -> (IntervalVector?, Bool) {
  let midpoint = match box.midpoint() {
    Ok(value) => value
    Err(_) => return (Option::None, false)
  }
  let radii = match box.radius() {
    Ok(value) => value
    Err(_) => return (Option::None, false)
  }
  if midpoint.length() != delta0.length() || radii.length() != delta0.length() {
    return (Option::None, false)
  }
  let factor = next_up(1.0 + inflation_growth_epsilon)
  let values : Array[Interval] = Array::make(
    radii.length(),
    Interval::new(0.0, 0.0),
  )
  let mut radius_limit = false
  for i = 0; i < radii.length(); i = i + 1 {
    let scaled = next_up(radii[i] * factor)
    let radius = next_up(scaled + delta0[i])
    if !is_finite(radius) {
      return (Option::None, false)
    }
    let scale = Float::max(1.0, Float::abs(midpoint[i]))
    let relative = radius / scale
    if !is_finite(relative) || relative > inflation_radius_max {
      radius_limit = true
    }
    let lower = next_down(midpoint[i] - radius)
    let upper = next_up(midpoint[i] + radius)
    if !is_finite(lower) || !is_finite(upper) || lower > upper {
      return (Option::None, false)
    }
    values[i] = Interval::new(lower, upper)
  }
  if radius_limit {
    (Option::None, true)
  } else {
    (Option::Some(IntervalVector::new(values)), false)
  }
}

///|
/// Self-certifying inflation from the candidate alone.
///
/// Start with `X0 = x_hat +/- delta0`. In each step compute the configured
/// Krawczyk image `K(X)`. A strict inclusion `K(X) subset int(X)` proves a
/// bounded enclosure, and the returned box is the required intersection
/// `X intersect K(X)`. Otherwise expand around `mid(X)` and retry. This path
/// never uses a caller-supplied initial box and never turns a local empty
/// intersection into a rejection: a failed inclusion only causes expansion.
fn verify_by_inflation(
  matrix : Array[Array[Float]],
  b : Array[Float],
  x_hat : Array[Float],
  inverse_approx : Array[Array[Float]],
  backend : KrawczykBackend,
) -> InflationOutcome {
  let matrix_intervals = match real_matrix_as_intervals(matrix) {
    Ok(value) => value
    Err(_) =>
      return {
        result: NotVerifiable,
        iterations: 0,
        stop_reason: "input_error",
        proof_box: Option::None,
      }
  }
  let b_intervals = point_interval_vector(b)
  let delta0 : Array[Float] = Array::make(x_hat.length(), 0.0)
  for i = 0; i < x_hat.length(); i = i + 1 {
    let scale = Float::max(1.0, Float::abs(x_hat[i]))
    delta0[i] = next_up(inflation_initial_epsilon * scale)
  }
  let mut current = match inflation_initial_box(x_hat) {
    Option::Some(value) => value
    Option::None =>
      return {
        result: NotVerifiable,
        iterations: 0,
        stop_reason: "initial_box_error",
        proof_box: Option::None,
      }
  }
  for iteration = 0; iteration < inflation_kmax; iteration = iteration + 1 {
    let image = match
      try_krawczyk_operator_with_backend(
        matrix_intervals, b_intervals, inverse_approx, current, backend,
      ) {
      Ok(value) => value
      Err(_) =>
        return {
          result: NotVerifiable,
          iterations: iteration + 1,
          stop_reason: "operator_error",
          proof_box: Option::None,
        }
    }
    if vector_is_strictly_inside(image, current) {
      match intersect_interval_vectors(current, image) {
        Ok(Option::Some(certified)) =>
          return {
            result: ProvenBounded(certified),
            iterations: iteration + 1,
            stop_reason: "strict_inclusion",
            proof_box: Option::Some(current),
          }
        Ok(Option::None) =>
          return {
            result: NotVerifiable,
            iterations: iteration + 1,
            stop_reason: "empty_intersection",
            proof_box: Option::None,
          }
        Err(_) =>
          return {
            result: NotVerifiable,
            iterations: iteration + 1,
            stop_reason: "intersection_error",
            proof_box: Option::None,
          }
      }
    }
    let (expanded, radius_limit) = inflation_expand_box(current, delta0)
    if radius_limit {
      return {
        result: NotVerifiable,
        iterations: iteration + 1,
        stop_reason: "Rmax",
        proof_box: Option::None,
      }
    }
    current = match expanded {
      Option::Some(value) => value
      Option::None =>
        return {
          result: NotVerifiable,
          iterations: iteration + 1,
          stop_reason: "expansion_error",
          proof_box: Option::None,
        }
    }
  }
  {
    result: NotVerifiable,
    iterations: inflation_kmax,
    stop_reason: "kmax",
    proof_box: Option::None,
  }
}

///|
fn inflation_fallback_report(
  base : CredibilityReport,
  outcome : InflationOutcome,
) -> CredibilityReport {
  CredibilityReport::new(
    base.verdict,
    base.residual_norm,
    base.relative_residual,
    base.condition_estimate,
    base.error_upper_bound,
    "\{base.reason} 自认证膨胀未产生可接受的候选包围：inflation_iterations = \{outcome.iterations.to_string()}，kmax = \{inflation_kmax.to_string()}，stop = \{outcome.stop_reason}。",
    base.used_method,
    base.kappa_upper,
    base.interval_radius,
  )
}

///|
fn certificate_backend_of(backend : KrawczykBackend) -> CertificateBackend {
  match backend {
    Affine => CertificateBackend::Affine
    Naive => CertificateBackend::Naive
  }
}

///|
fn issue_acceptance_certificate(
  matrix : Array[Array[Float]],
  b : Array[Float],
  x : Array[Float],
  inverse_approx : Array[Array[Float]],
  proof_box : IntervalVector?,
  threshold : Float,
  backend : KrawczykBackend,
) -> CredibilityCertificate? {
  let start = match proof_box {
    Option::Some(value) => value
    Option::None => return Option::None
  }
  let matrix_intervals = match real_matrix_as_intervals(matrix) {
    Ok(value) => value
    Err(_) => return Option::None
  }
  let b_intervals = point_interval_vector(b)
  let naive = interval_newton_with_proof(
    matrix_intervals,
    b_intervals,
    inverse_approx,
    start,
    50,
    threshold,
    Naive,
  )
  let certified = match naive.result {
    ProvenBounded(value) => value
    ProvenContradiction | NotVerifiable => return Option::None
  }
  let proof = match naive.proof_box {
    Option::Some(value) => value
    Option::None => return Option::None
  }
  let certificate = AcceptanceCertificate::issue(
    matrix,
    b,
    x,
    inverse_approx,
    proof,
    threshold,
    certificate_backend_of(backend),
    certified_box=certified,
  )
  let wrapped = CredibilityCertificate::Acceptance(certificate)
  if verify_certificate(wrapped, matrix, b, x) {
    Option::Some(wrapped)
  } else {
    Option::None
  }
}

///|
fn issue_refutation_certificate(
  matrix : Array[Array[Float]],
  b : Array[Float],
  x : Array[Float],
  threshold : Float,
) -> CredibilityCertificate? {
  match RefutationCertificate::issue(matrix, b, x, threshold) {
    Option::Some(value) =>
      Option::Some(CredibilityCertificate::Refutation(value))
    Option::None => Option::None
  }
}

///|
fn issue_contradiction_certificate(
  matrix : Array[Array[Float]],
  b : Array[Float],
  inverse_approx : Array[Array[Float]],
  box : IntervalVector?,
) -> CredibilityCertificate? {
  let witness = match box {
    Option::Some(value) => value
    Option::None => return Option::None
  }
  match ContradictionCertificate::issue(matrix, b, inverse_approx, witness) {
    Option::Some(value) =>
      Option::Some(CredibilityCertificate::Contradiction(value))
    Option::None => Option::None
  }
}

///|
fn attach_certificate(
  report : CredibilityReport,
  certificate : CredibilityCertificate?,
) -> CredibilityReport {
  match certificate {
    Option::None => finalize_terminal_report(report)
    Option::Some(value) =>
      match (report.candidate_distance_upper, report.candidate_error_upper) {
        (Some(distance), Some(combined)) =>
          CredibilityReport::new(
            report.verdict,
            report.residual_norm,
            report.relative_residual,
            report.condition_estimate,
            report.error_upper_bound,
            report.reason,
            report.used_method,
            report.kappa_upper,
            report.interval_radius,
            candidate_distance_upper=distance,
            candidate_error_upper=combined,
            certificate=value,
          )
        _ =>
          CredibilityReport::new(
            report.verdict,
            report.residual_norm,
            report.relative_residual,
            report.condition_estimate,
            report.error_upper_bound,
            report.reason,
            report.used_method,
            report.kappa_upper,
            report.interval_radius,
            certificate=value,
          )
      }
  }
}

///|
/// Verify a candidate solution with strict interval and Neumann paths.
///
/// The state machine is:
/// 0. After input validation, compute the box- and kappa-independent candidate
///    error lower bound `d_lower` from outward-rounded interval residuals. If
///    `d_lower > threshold`, return `Rejected` immediately. If the interval
///    certificate is unavailable, skip this gate and continue to the remaining
///    strict paths. No initial-box or interval path can bypass a successful veto.
/// 1. If an `initial_box` is supplied and contains `x`, try Krawczyk interval
///    Newton. For `ProvenBounded`, acceptance requires a finite radius and a
///    finite endpoint certificate
///    `max_j max(|x_hat_j - lower_j|, |x_hat_j - upper_j|) <= threshold`.
///    This bounds `||x - x_hat||_inf` for every `x` in the certified box.
///    `ProvenContradiction` yields `Rejected`, with a replayable contradiction
///    certificate when the fixed naive image is also disjoint; otherwise the
///    report keeps `certificate == None` and names the unreplayable path.
///    Every other enclosure result proceeds to step 2.
/// 2. With `R = inverse_approx` (or a diagonal Jacobi approximation when R is
///    omitted), compute the strict Neumann bound `kappa_upper`. A strict
///    relative-error lower bound above `threshold` yields `Rejected`; a strict
///    upper bound at most `threshold` yields `NoContradictionFound`; otherwise
///    the result is `NotVerifiableFromResidual`.
/// 3. When `initial_box` was omitted and the Neumann path above remains
///    `NotVerifiableFromResidual`, run self-inflation from `x_hat` alone:
///    start with `X0 = x_hat +/- delta0` and expand around `mid(X)` until
///    `K(X) subset int(X)`, a radius limit, or the iteration budget. A bounded
///    result still must pass the same candidate endpoint certificate before it
///    can be accepted. This path cannot bypass the step-0 veto and never adds a
///    new rejection rule.
///
/// The lower and upper error bounds are distinct. A single one-sided scalar
/// cannot both certify acceptance and reject without losing soundness.
///
/// `tolerance` is the threshold used by both strict paths. The legacy
/// `condition_threshold` named argument is accepted as a fallback when
/// `tolerance` is omitted. The condition estimate is diagnostic only and never
/// decides the verdict.
pub fn verify_solution_with_credibility(
  matrix : Array[Array[Float]],
  b : Array[Float],
  x : Array[Float],
  inverse_approx? : Array[Array[Float]],
  initial_box? : IntervalVector,
  interval_max_iter? : Int32,
  tolerance? : Float,
  condition_threshold? : Float,
  krawczyk_backend? : KrawczykBackend,
) -> CredibilityReport {
  let threshold = match tolerance {
    Some(value) => sanitize_residual_tolerance(value)
    Option::None =>
      match condition_threshold {
        Some(value) => sanitize_condition_threshold(value)
        Option::None => verification_tolerance
      }
  }
  let max_iter = match interval_max_iter {
    Some(value) => if value > 0 { value } else { 20 }
    Option::None => 20
  }
  let backend = match krawczyk_backend {
    Some(value) => value
    Option::None => default_krawczyk_backend
  }
  match verify_solution_with_diagnostic(matrix, b, x) {
    Err(diagnostic) => {
      let estimate = estimate_condition_number(matrix)
      let code = @diagnostics.SolverDiagnostic::error_code(diagnostic)
      let message = @diagnostics.SolverDiagnostic::message(diagnostic)
      CredibilityReport::new(
        NotVerifiableFromResidual,
        positive_infinity(),
        positive_infinity(),
        estimate,
        Option::None,
        "Input is not verifiable (\{code}): \{message} No strict verification path is available.",
        VerificationMethod::None,
        Option::None,
        Option::None,
      )
    }
    Ok(report) => {
      // main@04c65e6 移除的是数学错误的 kappa_lower 否决：kappa_lower 不是
      // 单侧误差界。本门不同，它使用数学正确的
      // ||x - x_hat||_inf >= ||b - A x_hat||_inf / ||A||_inf，
      // 与 kappa 和初始盒均无关。证书可用时，它必须在任何区间或 Neumann 分支之前执行。
      match lower_bound_candidate(matrix, b, x) {
        Option::Some(d_lower) =>
          if d_lower > threshold {
            let r_lower = match r_lower_inf(matrix, b, x) {
              Option::Some(value) => value.to_string()
              Option::None => "unavailable"
            }
            let norm_upper = norm_upper_inf(matrix)
            let rejection = CredibilityReport::new(
              Rejected,
              report.residual_norm,
              report.relative_error,
              unestimated_condition(),
              Option::None,
              "免 κ 误差下界门：d_lower = \{d_lower.to_string()}，r_lower = \{r_lower}，||A||∞ upper = \{norm_upper.to_string()}；d_lower 超过阈值 \{threshold.to_string()}，候选被 Rejected。",
              VerificationMethod::None,
              Option::None,
              Option::None,
            )
            return attach_certificate(
              rejection,
              issue_refutation_certificate(matrix, b, x, threshold),
            )
          }
        Option::None => ()
      }
      let estimate = estimate_condition_number(matrix)
      let approximate_inverse = match inverse_approx {
        Some(value) => value
        Option::None => jacobi_inverse_approx(matrix)
      }
      match initial_box {
        Some(box) => {
          // 候选位于 initial_box 中只是 Newton 迭代可执行的入口前置条件；
          // 它与接受无关。接受只由候选到认证框端点的误差上界决定。
          if !interval_box_contains_point(box, x) {
            return strict_kappa_report(
              matrix,
              b,
              x,
              report.residual_norm,
              report.relative_error,
              estimate,
              approximate_inverse,
              Option::None,
              threshold,
            )
          }
          let matrix_intervals = match real_matrix_as_intervals(matrix) {
            Ok(value) => value
            Err(_) =>
              return strict_kappa_report(
                matrix,
                b,
                x,
                report.residual_norm,
                report.relative_error,
                estimate,
                approximate_inverse,
                Option::None,
                threshold,
              )
          }
          let b_intervals = point_interval_vector(b)
          let newton = interval_newton_with_proof(
            matrix_intervals, b_intervals, approximate_inverse, box, max_iter, threshold,
            backend,
          )
          match newton.result {
            ProvenBounded(certified) => {
              let radius = match certified.norm_inf() {
                Ok(value) => value
                Err(_) => positive_infinity()
              }
              let stored_radius = if is_finite(radius) {
                Some(radius)
              } else {
                Option::None
              }
              let distance = distance_to_box_upper(x, certified)
              let combined_error_upper = enclosure_error_upper(x, certified)
              if is_finite(radius) &&
                is_finite(combined_error_upper) &&
                combined_error_upper <= threshold {
                let acceptance = CredibilityReport::new(
                  NoContradictionFound,
                  report.residual_norm,
                  report.relative_error,
                  estimate,
                  Option::None,
                  "候选感知区间接受：distance_upper = \{distance.to_string()}，radius = \{radius.to_string()}，combined_error_upper = \{combined_error_upper.to_string()}；combined_error_upper 不超过阈值 \{threshold.to_string()}，未发现矛盾。本结论不构成正确性保证。",
                  VerificationMethod::CandidateEnclosure,
                  Option::None,
                  stored_radius,
                  candidate_distance_upper=distance,
                  candidate_error_upper=combined_error_upper,
                )
                attach_certificate(
                  acceptance,
                  issue_acceptance_certificate(
                    matrix,
                    b,
                    x,
                    approximate_inverse,
                    newton.proof_box,
                    threshold,
                    backend,
                  ),
                )
              } else {
                strict_kappa_report(
                  matrix,
                  b,
                  x,
                  report.residual_norm,
                  report.relative_error,
                  estimate,
                  approximate_inverse,
                  stored_radius,
                  threshold,
                )
              }
            }
            ProvenContradiction => {
              let rejection = CredibilityReport::new(
                Rejected,
                report.residual_norm,
                report.relative_error,
                estimate,
                Option::None,
                "区间 Newton 在给定初始框内发现 X ∩ K(X) = ∅，证明该框内无解。",
                VerificationMethod::IntervalNewton,
                Option::None,
                Option::None,
              )
              attach_certificate(
                rejection,
                issue_contradiction_certificate(
                  matrix,
                  b,
                  approximate_inverse,
                  newton.proof_box,
                ),
              )
            }
            NotVerifiable =>
              strict_kappa_report(
                matrix,
                b,
                x,
                report.residual_norm,
                report.relative_error,
                estimate,
                approximate_inverse,
                Option::None,
                threshold,
              )
          }
        }
        Option::None => {
          let strict_report = strict_kappa_report(
            matrix,
            b,
            x,
            report.residual_norm,
            report.relative_error,
            estimate,
            approximate_inverse,
            Option::None,
            threshold,
          )
          if !strict_report.verdict.is_not_verifiable() {
            return strict_report
          }
          let inflation = verify_by_inflation(
            matrix, b, x, approximate_inverse, backend,
          )
          match inflation.result {
            ProvenBounded(certified) => {
              let radius = match certified.norm_inf() {
                Ok(value) => value
                Err(_) => positive_infinity()
              }
              let stored_radius = if is_finite(radius) {
                Some(radius)
              } else {
                Option::None
              }
              let distance = distance_to_box_upper(x, certified)
              let combined_error_upper = enclosure_error_upper(x, certified)
              if is_finite(radius) &&
                is_finite(combined_error_upper) &&
                combined_error_upper <= threshold {
                let acceptance = CredibilityReport::new(
                  NoContradictionFound,
                  report.residual_norm,
                  report.relative_error,
                  estimate,
                  Option::None,
                  "自认证膨胀区间接受：inflation_iterations = \{inflation.iterations.to_string()}，distance_upper = \{distance.to_string()}，radius = \{radius.to_string()}，combined_error_upper = \{combined_error_upper.to_string()}；combined_error_upper 不超过阈值 \{threshold.to_string()}，未发现矛盾。本结论不构成正确性保证。",
                  VerificationMethod::CandidateEnclosure,
                  Option::None,
                  stored_radius,
                  candidate_distance_upper=distance,
                  candidate_error_upper=combined_error_upper,
                )
                attach_certificate(
                  acceptance,
                  issue_acceptance_certificate(
                    matrix,
                    b,
                    x,
                    approximate_inverse,
                    inflation.proof_box,
                    threshold,
                    backend,
                  ),
                )
              } else {
                inflation_fallback_report(strict_report, inflation)
              }
            }
            ProvenContradiction => {
              let rejection = CredibilityReport::new(
                Rejected,
                report.residual_norm,
                report.relative_error,
                estimate,
                Option::None,
                "自认证膨胀在盒内发现 X ∩ K(X) = ∅，证明该框内无解。",
                VerificationMethod::IntervalNewton,
                Option::None,
                Option::None,
              )
              attach_certificate(
                rejection,
                issue_contradiction_certificate(
                  matrix,
                  b,
                  approximate_inverse,
                  inflation.proof_box,
                ),
              )
            }
            NotVerifiable => inflation_fallback_report(strict_report, inflation)
          }
        }
      }
    }
  }
}
