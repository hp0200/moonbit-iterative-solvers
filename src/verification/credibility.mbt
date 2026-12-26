///|
/// Three-state conclusion about whether a solution can be trusted.
///
/// These historical report states are an adapter over the proof-gated
/// `Judgment` API. A terminal `NoContradictionFound` is valid only with a
/// candidate-bound acceptance certificate; a terminal `Rejected` is valid only
/// with a candidate-bound refutation certificate. κ bounds and caller-box
/// contradictions are advice only. `NotVerifiableFromResidual` means no
/// replayable terminal proof was produced.
pub(all) enum CredibilityVerdict {
  /// 本结论**不构成正确性保证**。它仅表示候选端点上界证书成立。
  /// κ 附证（κ 上界 / 接受侧 κ 下界）、仿射对账与盒级结论只作为附注；
  /// 默认 Affine 仅经 hull_safe 门控，证书重放固定 naive；幂迭代下界不参与判定。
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
/// `error_upper_bound` is the strictly rounded Neumann diagnostic value. It may
/// be present on a `NotVerifiableFromResidual` advice, where it is not a
/// terminal proof. `used_method` records the diagnostic path. `kappa_upper` is the strict
/// Neumann-series bound when available, and `interval_radius` is the certified
/// Krawczyk box radius when interval Newton produced a bounded result.
/// `candidate_distance_upper` and `candidate_error_upper` are present when a
/// bounded Krawczyk box supports acceptance through the candidate-aware
/// enclosure predicate. The latter is the outward-rounded maximum distance
/// from the candidate to either endpoint of the certified box in each
/// component. `certificate` carries a self-contained terminal certificate only
/// for a candidate-bound acceptance or refutation. `advice` records κ
/// diagnostics or box-exclusion witnesses that do not form a judgment.
/// `NotVerifiableFromResidual` never carries a certificate.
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
  advice : JudgmentAdvice?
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
  advice? : JudgmentAdvice,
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
    advice,
  }
}

///|
fn report_build(
  verdict : CredibilityVerdict,
  residual_norm : Float,
  relative_residual : Float,
  condition_estimate : ConditionEstimate,
  error_upper_bound : Double?,
  reason : String,
  used_method : VerificationMethod,
  kappa_upper : Float?,
  interval_radius : Float?,
  candidate_distance_upper : Float?,
  candidate_error_upper : Float?,
  certificate : CredibilityCertificate?,
  advice : JudgmentAdvice?,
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
    advice,
  }
}

///|
/// A terminal verdict without a candidate-bound replayable proof is not a
/// judgment. Downgrade it to `NotVerifiableFromResidual` and preserve the
/// diagnostic reason as advice. This is the runtime counterpart of the
/// `Judgment` type gate.
fn finalize_terminal_report(report : CredibilityReport) -> CredibilityReport {
  let has_matching_proof = match (report.verdict, report.certificate) {
    (NoContradictionFound, Some(CredibilityCertificate::Acceptance(_))) => true
    (Rejected, Some(CredibilityCertificate::Refutation(_))) => true
    _ => false
  }
  if has_matching_proof {
    return report
  }
  let advice = match (report.advice, report.certificate) {
    (Some(value), _) => value
    (None, Some(CredibilityCertificate::Contradiction(value))) =>
      JudgmentAdvice::new(
        box_exclusion_claim,
        VerificationMethod::IntervalNewton,
        box_exclusion=BoxExclusionWitness::new(value),
      )
    (None, _) =>
      JudgmentAdvice::new(
        "\{report.reason} 未签发可重放证书，按“判定即证明”契约降级为 NotVerifiable。",
        report.used_method,
      )
  }
  if report.verdict.is_not_verifiable() && report.certificate is None {
    return report
  }
  let message = if report.verdict.is_not_verifiable() {
    "\{report.reason} 该附注不携带可重放证书。"
  } else {
    "\{report.reason} 未签发可重放证书，按“判定即证明”契约降级为 NotVerifiable。"
  }
  report_build(
    NotVerifiableFromResidual,
    report.residual_norm,
    report.relative_residual,
    report.condition_estimate,
    report.error_upper_bound,
    message,
    report.used_method,
    report.kappa_upper,
    report.interval_radius,
    report.candidate_distance_upper,
    report.candidate_error_upper,
    None,
    Some(advice),
  )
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
/// Kappa-lower conclusions are advice-only by construction. This helper's
/// return type is `JudgmentAdvice`, so this exit cannot construct `Rejected`
/// or any other terminal verdict. The mathematical lower bound is diagnostic;
/// the candidate-level rejection authority remains exclusively the interval
/// residual RefutationCertificate.
fn kappa_lower_advisory_only(
  lower : Float,
  threshold : Float,
  kappa_upper : Float,
) -> JudgmentAdvice {
  let message = "κ 严格相对误差下界 \{lower.to_string()} 超过阈值 \{threshold.to_string()}（kappa_upper = \{kappa_upper.to_string()}）。拒绝侧不签发 κ 下界证书：该下界只能进入 advice，类型上不可达 Rejected；接受侧的 κ 下界仅作为 KappaLowerCertificate 附证（AcceptanceCertificate.kappa_lower）；不构成终态判决。"
  JudgmentAdvice::new(message, VerificationMethod::StrictKappaUpper)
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
        let advice = kappa_lower_advisory_only(lower, threshold, kappa_upper)
        CredibilityReport::new(
          NotVerifiableFromResidual,
          residual_norm,
          relative_residual,
          estimate,
          Option::None,
          advice.message,
          VerificationMethod::StrictKappaUpper,
          Some(kappa_upper),
          interval_radius,
          advice~,
        )
      } else if upper <= threshold {
        let message = "κ 严格相对误差上界 \{upper.to_string()} 不超过阈值 \{threshold.to_string()}（kappa_upper = \{kappa_upper.to_string()}）。κ-bound 证据可由 KBoundEnclosure 嵌入既有接受证书；本路径本身仍不直接签发终态。"
        CredibilityReport::new(
          NotVerifiableFromResidual,
          residual_norm,
          relative_residual,
          estimate,
          Some(upper.to_double()),
          message,
          VerificationMethod::StrictKappaUpper,
          Some(kappa_upper),
          interval_radius,
          advice=JudgmentAdvice::new(
            message,
            VerificationMethod::StrictKappaUpper,
          ),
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
  let message = "\{base.reason} 自认证膨胀未产生可接受的候选包围：inflation_iterations = \{outcome.iterations.to_string()}，kmax = \{inflation_kmax.to_string()}，stop = \{outcome.stop_reason}。"
  report_build(
    base.verdict,
    base.residual_norm,
    base.relative_residual,
    base.condition_estimate,
    base.error_upper_bound,
    message,
    base.used_method,
    base.kappa_upper,
    base.interval_radius,
    base.candidate_distance_upper,
    base.candidate_error_upper,
    base.certificate,
    base.advice,
  )
}

///|
/// Widening-only precondition for the affine backend (`hull_safe`).
///
/// The affine path may drive the terminal decision only when its enclosure is a
/// finite, ordered tightening that stayed inside the naive interval hull: every
/// component must be contained in the matching naive component. That is the
/// "widen only" half of the precondition - an enclosure that could only come out
/// of the widening hull fallback (or of a divergent rounding path) exceeds the
/// proved naive hull and is refused. The "never trim the true value" half is
/// structural: `af_sound_mul_hull` clips nothing (B5), and the certificate replay
/// stays naive. Equal components are accepted: they clip and widen nothing.
pub fn hull_safe(affine : IntervalVector, naive : IntervalVector) -> Bool {
  let n = naive.length()
  if affine.length() != n {
    return false
  }
  for i = 0; i < n; i = i + 1 {
    let candidate_interval = affine.values[i]
    let hull_interval = naive.values[i]
    if !is_finite(candidate_interval.lower) ||
      !is_finite(candidate_interval.upper) {
      return false
    }
    if !(candidate_interval.lower <= candidate_interval.upper) {
      return false
    }
    if candidate_interval.lower < hull_interval.lower ||
      candidate_interval.upper > hull_interval.upper {
      return false
    }
  }
  true
}

///|
/// Evaluate `hull_safe` on the box a terminal decision would actually start
/// from, with the same interval matrix, point right-hand side and approximate
/// inverse the replay uses. Any unavailable component (shape, non-finite entry,
/// operator error) is reported as unsafe, so the caller keeps the naive backend.
fn affine_hull_safe(
  matrix : Array[Array[Float]],
  b : Array[Float],
  inverse_approx : Array[Array[Float]],
  box : IntervalVector,
) -> Bool {
  let matrix_intervals = match real_matrix_as_intervals(matrix) {
    Ok(value) => value
    Err(_) => return false
  }
  let b_intervals = point_interval_vector(b)
  let naive = match
    try_krawczyk_operator(matrix_intervals, b_intervals, inverse_approx, box) {
    Ok(value) => value
    Err(_) => return false
  }
  let affine = match
    try_krawczyk_operator_affine(
      matrix_intervals, b_intervals, inverse_approx, box,
    ) {
    Ok(value) => value
    Err(_) => return false
  }
  hull_safe(affine, naive)
}

///|
/// Resolve a requested backend into the backend actually driving the terminal
/// decision plus the audit label recorded on issued certificates.
///
/// `Affine` is used only when it was requested *and* the `hull_safe` pre-check
/// passed. Otherwise the chain keeps the naive replay - which is what the
/// certificate replay uses anyway - and labels the certificate `Fallback`, so an
/// audit can distinguish "affine refused" from "naive requested".
pub fn resolve_krawczyk_backend(
  requested : KrawczykBackend,
  hull_ok : Bool,
) -> (KrawczykBackend, CertificateBackend) {
  match requested {
    Affine =>
      if hull_ok {
        (KrawczykBackend::Affine, CertificateBackend::Affine)
      } else {
        (KrawczykBackend::Naive, CertificateBackend::Fallback)
      }
    Naive => (KrawczykBackend::Naive, CertificateBackend::Naive)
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
  certificate_backend : CertificateBackend,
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
  let kappa_bound = KBoundEnclosureCertificate::issue(
    matrix, b, x, inverse_approx, threshold,
  )
  // κ-lower evidence is acceptance-side only: a successful issuance is
  // attached, a refused one (`None`) is attached as `None` and never changes
  // the verdict.
  let kappa_lower = KappaLowerCertificate::issue(
    matrix, b, x, inverse_approx, threshold,
  )
  // Optional affine hull evidence: acceptance-side only, issued only when the
  // certificate backend is Affine. The affine image is recomputed on the
  // certificate proof box and attached only when it stays inside the naive
  // image (`hull_safe`); any refusal attaches `None` and never changes the
  // verdict.
  let affine_image = match certificate_backend {
    CertificateBackend::Affine =>
      match
        try_krawczyk_operator_affine(
          matrix_intervals, b_intervals, inverse_approx, proof,
        ) {
        Err(_) => Option::None
        Ok(affine) =>
          match
            try_krawczyk_operator(
              matrix_intervals, b_intervals, inverse_approx, proof,
            ) {
            Err(_) => Option::None
            Ok(naive_image) =>
              if hull_safe(affine, naive_image) {
                Some(affine)
              } else {
                Option::None
              }
          }
      }
    _ => Option::None
  }
  let certificate = AcceptanceCertificate::issue(
    matrix,
    b,
    x,
    inverse_approx,
    proof,
    threshold,
    certificate_backend,
    certified_box=certified,
    kappa_bound?,
    kappa_lower?,
    affine_image?,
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
    Option::Some(value) => {
      let wrapped = CredibilityCertificate::Refutation(value)
      if verify_certificate(wrapped, matrix, b, x) {
        Option::Some(wrapped)
      } else {
        Option::None
      }
    }
    Option::None => Option::None
  }
}

///|
fn box_exclusion_advice(
  matrix : Array[Array[Float]],
  b : Array[Float],
  inverse_approx : Array[Array[Float]],
  box : IntervalVector?,
) -> JudgmentAdvice {
  let witness = match box {
    Option::Some(value) => value
    Option::None =>
      return JudgmentAdvice::new(
        box_exclusion_claim,
        VerificationMethod::IntervalNewton,
      )
  }
  match ContradictionCertificate::issue(matrix, b, inverse_approx, witness) {
    Option::Some(certificate) =>
      JudgmentAdvice::new(
        box_exclusion_claim,
        VerificationMethod::IntervalNewton,
        box_exclusion=BoxExclusionWitness::new(certificate),
      )
    Option::None =>
      JudgmentAdvice::new(
        box_exclusion_claim,
        VerificationMethod::IntervalNewton,
      )
  }
}

///|
fn box_exclusion_report(
  residual_norm : Float,
  relative_residual : Float,
  estimate : ConditionEstimate,
  matrix : Array[Array[Float]],
  b : Array[Float],
  inverse_approx : Array[Array[Float]],
  box : IntervalVector?,
  prefix : String,
) -> CredibilityReport {
  let message = "\{prefix} \{box_exclusion_claim}"
  report_build(
    NotVerifiableFromResidual,
    residual_norm,
    relative_residual,
    estimate,
    Option::None,
    message,
    VerificationMethod::IntervalNewton,
    Option::None,
    Option::None,
    Option::None,
    Option::None,
    Option::None,
    Some(box_exclusion_advice(matrix, b, inverse_approx, box)),
  )
}

///|
fn attach_certificate(
  report : CredibilityReport,
  certificate : CredibilityCertificate?,
) -> CredibilityReport {
  let reason = match certificate {
    Option::Some(CredibilityCertificate::Acceptance(value)) =>
      match value.kappa_bound {
        Option::Some(kappa) =>
          "\{report.reason} κ-bound 接受证书：kappa_upper = \{kappa.kappa_upper.to_string()}，residual_upper = \{kappa.residual_upper.to_string()}，rhs_norm_lower = \{kappa.rhs_norm_lower.to_string()}，relative_error_upper = \{kappa.relative_error_upper.to_string()}，candidate_norm = \{kappa.candidate_norm.to_string()}，absolute_error_upper = \{kappa.absolute_error_upper.to_string()}。"
        Option::None => report.reason
      }
    _ => report.reason
  }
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
            reason,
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
            reason,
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
///    `ProvenContradiction` is box-level advice only: it proves that the
///    caller-supplied box has no solution, not that the candidate is bad. It
///    never yields a candidate-level `Rejected` verdict.
///    Every other enclosure result proceeds to step 2.
/// 2. With `R = inverse_approx` (or a diagonal Jacobi approximation when R is
///    omitted), compute the strict Neumann bound `kappa_upper`. On the rejection
///    side the κ lower conclusion remains advice-only and cannot construct
///    `Rejected`; on the acceptance side it may be attached as replayable
///    `KappaLowerCertificate` evidence on an already accepted enclosure. The
///    κ upper conclusion may be embedded as replayable `KBoundEnclosure`
///    evidence in an already accepted enclosure. Neither is a third terminal
///    channel.
/// 3. When `initial_box` was omitted and the Neumann path above remains
///    `NotVerifiableFromResidual`, run self-inflation from `x_hat` alone:
///    start with `X0 = x_hat +/- delta0` and expand around `mid(X)` until
///    `K(X) subset int(X)`, a radius limit, or the iteration budget. A bounded
///    result still must pass the same candidate endpoint certificate before it
///    can be accepted. This path cannot bypass the step-0 veto and never adds a
///    new rejection rule. The default backend is `Affine`, gated by
///    `hull_safe`; certificate replay remains fixed to the naive Krawczyk
///    operator, and affine-vs-naive disagreement defers to naive (with
///    `Fallback` labeling when the gate refuses affine).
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
  // The caller-requested backend is honored, but the affine backend may only
  // enter the terminal decision after the `hull_safe` pre-check below: its
  // enclosure has to be a finite tightening that stayed inside the naive
  // (independently proved) hull. When the check fails the chain keeps the naive
  // replay and the certificate records `Fallback`, so an audit can tell "affine
  // refused" from "naive requested".
  let requested_backend = match krawczyk_backend {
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
      let decision_box = match initial_box {
        Some(box) => Option::Some(box)
        Option::None => inflation_initial_box(x)
      }
      let hull_ok = match requested_backend {
        Affine =>
          match decision_box {
            Option::Some(box) =>
              affine_hull_safe(matrix, b, approximate_inverse, box)
            Option::None => false
          }
        Naive => false
      }
      let (backend, certificate_backend) = resolve_krawczyk_backend(
        requested_backend, hull_ok,
      )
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
                    certificate_backend,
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
            ProvenContradiction =>
              box_exclusion_report(
                report.residual_norm,
                report.relative_error,
                estimate,
                matrix,
                b,
                approximate_inverse,
                newton.proof_box,
                "区间 Newton 在给定初始框内发现 X ∩ K(X) = ∅。该结论仅说明盒内无解，不构成对候选的判定。",
              )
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
          // Self-inflation sizes its own boxes, so a `hull_safe` verdict taken on
          // the seed box does not transfer to the expanded ones. The expansion
          // therefore stays naive - which is also the operator the certificate
          // replay repeats - and an affine request is recorded as `Fallback` so an
          // audit still shows the downgrade.
          let (inflation_backend, inflation_certificate_backend) = resolve_krawczyk_backend(
            requested_backend, false,
          )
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
            matrix, b, x, approximate_inverse, inflation_backend,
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
                    inflation_certificate_backend,
                  ),
                )
              } else {
                inflation_fallback_report(strict_report, inflation)
              }
            }
            ProvenContradiction =>
              box_exclusion_report(
                report.residual_norm,
                report.relative_error,
                estimate,
                matrix,
                b,
                approximate_inverse,
                inflation.proof_box,
                "自认证膨胀在盒内发现 X ∩ K(X) = ∅。该结论仅说明盒内无解，不构成对候选的判定。",
              )
            NotVerifiable => inflation_fallback_report(strict_report, inflation)
          }
        }
      }
    }
  }
}
