///|
/// Three-state conclusion about whether a solution can be trusted.
///
/// `NoContradictionFound` means the residual passed and the strict Gershgorin
/// upper bound on the relative error is below the configured threshold. It is
/// a falsification-layer result, not a correctness guarantee. `Rejected` means
/// the residual failed, the lower condition estimate exceeds the reciprocal
/// machine precision, or the lower-bound error product is at least one.
/// `NotVerifiableFromResidual` means neither the strict upper bound nor the
/// lower-bound rejection test establishes a verdict.
pub(all) enum CredibilityVerdict {
  /// 本结论**不构成正确性保证**。它仅表示：在残差容差、条件数阈值、误差上界
  /// 三重检验下，未发现足以否定该解的证据。肯定性结论由 Gershgorin 严格上界支撑；
  /// 幂迭代下界不提供误差上界保证。
  /// 本库定位是证伪层 / 矛盾检测层，只报真阳性，不声称避免假阳性。
  NoContradictionFound
  Rejected
  NotVerifiableFromResidual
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
/// `error_upper_bound` is present only for a `NoContradictionFound` verdict.
/// It is the strict Gershgorin condition bound multiplied by the relative
/// residual, expressed as `Double` so callers can inspect the bound without
/// narrowing it back to `Float`. The lower-bound path based on power and
/// shifted inverse iteration never supplies this field: κ̂_lower × 相对残差 is
/// only a lower estimate of the true error, not an upper bound.
pub struct CredibilityReport {
  verdict : CredibilityVerdict
  residual_norm : Float
  relative_residual : Float
  condition_estimate : ConditionEstimate
  error_upper_bound : Double?
  reason : String
}

///|
pub fn CredibilityReport::new(
  verdict : CredibilityVerdict,
  residual_norm : Float,
  relative_residual : Float,
  condition_estimate : ConditionEstimate,
  error_upper_bound : Double?,
  reason : String,
) -> CredibilityReport {
  {
    verdict,
    residual_norm,
    relative_residual,
    condition_estimate,
    error_upper_bound,
    reason,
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
    positive_infinity().to_double(),
    1.0,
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
let credibility_machine_epsilon : Double = 2.220446049250313e-16

///|
fn is_finite_double(value : Double) -> Bool {
  !value.is_nan() && !value.is_inf()
}

///|
/// Decide whether an independently computed residual supports a
/// `NoContradictionFound` verdict.
///
/// 只有 Gershgorin 严格上界能支撑肯定性结论（NoContradictionFound）；
/// 幂迭代下界仅用于 Rejected 判定（下界超容差则真实误差必然超容差，
/// 可安全拒绝）。
///
/// κ̂_lower × 相对残差 是真实误差**下界**的估计，不是上界。
/// 真实误差可能显著大于此值。**本路径不提供误差上界保证**，
/// 仅用于 Rejected 判定。
///
/// The decision order is fixed:
/// 1. Recompute `r = b - Ax`; a relative residual above the tolerance is
///    `Rejected`.
/// 2. Estimate the lower condition number `kappa_lower` with the multi-start
///    power and shifted inverse iterations. If it exceeds `1 / eps_mach`,
///    return `Rejected`.
/// 3. Compute the Gershgorin upper bound `kappa_upper`. If it is present and
///    `kappa_upper * relative_residual < condition_threshold`, return
///    `NoContradictionFound`.
/// 4. If `kappa_lower * relative_residual >= 1`, return `Rejected`.
/// 5. Otherwise return `NotVerifiableFromResidual`.
///
/// Malformed, ragged, or non-finite inputs remain
/// `NotVerifiableFromResidual` because the residual is not well defined. The
/// default residual tolerance is `verification_tolerance`, and the default
/// bound threshold is `default_condition_threshold`.
pub fn verify_solution_with_credibility(
  matrix : Array[Array[Float]],
  b : Array[Float],
  x : Array[Float],
  tolerance? : Float,
  condition_threshold? : Float,
) -> CredibilityReport {
  let residual_tolerance = match tolerance {
    Some(value) => sanitize_residual_tolerance(value)
    None => verification_tolerance
  }
  let threshold = match condition_threshold {
    Some(value) => sanitize_condition_threshold(value)
    None => default_condition_threshold
  }
  match verify_solution_with_diagnostic(matrix, b, x) {
    Err(diagnostic) => {
      let code = @diagnostics.SolverDiagnostic::error_code(diagnostic)
      let message = @diagnostics.SolverDiagnostic::message(diagnostic)
      let estimate = estimate_condition_number_with_threshold(matrix, threshold)
      CredibilityReport::new(
        NotVerifiableFromResidual,
        positive_infinity(),
        positive_infinity(),
        estimate,
        None,
        "Input is not verifiable (\{code}): \{message} A residual check cannot support acceptance.",
      )
    }
    Ok(report) => {
      let relative = report.relative_error
      if !is_finite(relative) || relative > residual_tolerance {
        CredibilityReport::new(
          Rejected,
          report.residual_norm,
          relative,
          unestimated_condition(),
          None,
          "Residual exceeds tolerance; the solution does not satisfy the equation.",
        )
      } else {
        let estimate = estimate_condition_number_with_threshold(
          matrix, threshold,
        )
        let kappa_lower = estimate.kappa.to_double()
        let relative_double = relative.to_double()
        if !is_finite_double(kappa_lower) ||
          kappa_lower > 1.0 / credibility_machine_epsilon {
          return CredibilityReport::new(
            Rejected,
            report.residual_norm,
            relative,
            estimate,
            None,
            "条件数下界估计超过机器精度倒数，矩阵接近奇异（kappa_lower > 1 / eps_mach）; a residual-based error bound cannot support acceptance.",
          )
        }
        let gershgorin = gershgorin_bound(matrix)
        match gershgorin.kappa_upper {
          Some(kappa_upper) => {
            let upper_bound = kappa_upper * relative_double
            if is_finite_double(upper_bound) &&
              upper_bound < threshold.to_double() {
              return CredibilityReport::new(
                NoContradictionFound,
                report.residual_norm,
                relative,
                estimate,
                Some(upper_bound),
                "残差达标，Gershgorin 条件数严格上界为 \{kappa_upper.to_string()}，误差上界 \{upper_bound.to_string()} 低于阈值，未发现矛盾（strict Gershgorin upper bound; NoContradictionFound）。本结论不构成正确性保证。",
              )
            }
          }
          None => ()
        }
        let lower_bound = kappa_lower * relative_double
        if !is_finite_double(lower_bound) || lower_bound >= 1.0 {
          CredibilityReport::new(
            Rejected,
            report.residual_norm,
            relative,
            estimate,
            None,
            "条件数下界估计与相对残差之积 >= 1，误差下界已使扰动理论失效（kappa_lower * relative_residual >= 1）; reject acceptance.",
          )
        } else {
          CredibilityReport::new(
            NotVerifiableFromResidual,
            report.residual_norm,
            relative,
            estimate,
            None,
            "Gershgorin 严格上界不可用或未低于阈值，且条件数下界误差乘积小于 1，无法给出肯定性结论（neither the strict upper bound nor the lower-bound rejection test decides）.",
          )
        }
      }
    }
  }
}
