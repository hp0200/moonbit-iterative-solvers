///|
/// Three-state conclusion about whether a solution can be trusted.
///
/// `NoContradictionFound` means interval Newton certified a bounded box, or a
/// strict Neumann-series error upper bound is below the configured threshold.
/// It remains a falsification-layer result, not a correctness guarantee.
/// `Rejected` is produced only by a Krawczyk contradiction or by a strict
/// relative-error lower bound above the threshold. `NotVerifiableFromResidual`
/// means neither strict path decides.
pub(all) enum CredibilityVerdict {
  /// 本结论**不构成正确性保证**。它仅表示：在残差容差、条件数阈值、误差上界
  /// 三重检验下，未发现足以否定该解的证据。肯定性结论由区间 Newton 或
  /// Neumann 级数严格上界支撑；幂迭代下界不参与判定。
  /// 本库定位是证伪层 / 矛盾检测层，只报真阳性，不声称避免假阳性。
  NoContradictionFound
  Rejected
  NotVerifiableFromResidual
}

///|
/// Verification path that produced, or failed to produce, a verdict.
pub(all) enum VerificationMethod {
  IntervalNewton
  StrictKappaUpper
  None
}

///|
pub fn VerificationMethod::label(self : VerificationMethod) -> String {
  match self {
    IntervalNewton => "IntervalNewton"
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
  match compute_kappa_upper(matrix, inverse_approx) {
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
}

///|
/// Verify a candidate solution with strict interval and Neumann paths.
///
/// The state machine is:
/// 1. If an `initial_box` is supplied and contains `x`, try Krawczyk interval
///    Newton. `ProvenBounded` with radius at most `threshold` yields
///    `NoContradictionFound`; `ProvenContradiction` yields `Rejected`; any
///    other result proceeds to step 2.
/// 2. With `R = inverse_approx` (or a diagonal Jacobi approximation when R is
///    omitted), compute the strict Neumann bound `kappa_upper`. A strict
///    relative-error lower bound above `threshold` yields `Rejected`; a strict
///    upper bound at most `threshold` yields `NoContradictionFound`; otherwise
///    the result is `NotVerifiableFromResidual`.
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
  let estimate = estimate_condition_number(matrix)
  match verify_solution_with_diagnostic(matrix, b, x) {
    Err(diagnostic) => {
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
      let approximate_inverse = match inverse_approx {
        Some(value) => value
        Option::None => jacobi_inverse_approx(matrix)
      }
      match initial_box {
        Some(box) => {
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
          match
            interval_newton(
              matrix_intervals, b_intervals, approximate_inverse, box, max_iter,
              threshold,
            ) {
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
              if is_finite(radius) && radius <= threshold {
                CredibilityReport::new(
                  NoContradictionFound,
                  report.residual_norm,
                  report.relative_error,
                  estimate,
                  Option::None,
                  "区间 Newton 证明解位于半径 \{radius.to_string()} 的区间框内，不超过阈值 \{threshold.to_string()}，未发现矛盾。本结论不构成正确性保证。",
                  VerificationMethod::IntervalNewton,
                  Option::None,
                  stored_radius,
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
              CredibilityReport::new(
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
        Option::None =>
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
  }
}
