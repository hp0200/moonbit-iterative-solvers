///|
/// Three-state conclusion about whether a solution can be trusted.
///
/// `Credible` means the residual passed and a deliberately optimistic
/// residual-to-error bound is below the configured threshold. `Rejected`
/// means the residual failed, the condition estimate exceeds the reciprocal
/// machine precision, or the error bound is at least one. `NotVerifiableFromResidual`
/// means the condition estimate did not converge, is too dispersed, or the
/// bound lies between the threshold and one.
pub(all) enum CredibilityVerdict {
  Credible
  Rejected
  NotVerifiableFromResidual
}

///|
pub fn CredibilityVerdict::label(self : CredibilityVerdict) -> String {
  match self {
    Credible => "Credible"
    Rejected => "Rejected"
    NotVerifiableFromResidual => "NotVerifiableFromResidual"
  }
}

///|
pub fn CredibilityVerdict::is_credible(self : CredibilityVerdict) -> Bool {
  match self {
    Credible => true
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
/// `error_upper_bound` is present only for a `Credible` verdict. It is the
/// first-order bound `kappa_hat * relative_residual`, expressed as `Double`
/// so callers can inspect the bound without narrowing it back to `Float`.
/// Because `kappa_hat` is a lower estimate, this bound is optimistic and is
/// not a strict proof of the true relative error.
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
let credibility_restart_spread_limit : Double = 10.0

///|
fn is_finite_double(value : Double) -> Bool {
  !value.is_nan() && !value.is_inf()
}

///|
/// Decide whether an independently computed residual supports accepting a
/// solution.
///
/// The decision order is fixed:
/// 1. Recompute `r = b - Ax`; a relative residual above the tolerance is
///    `Rejected`.
/// 2. Estimate `kappa(A)` with the multi-start power iteration.
/// 3. If the estimate did not converge, return `NotVerifiableFromResidual`.
/// 4. If `kappa_hat > 1 / eps_mach`, return `Rejected`.
/// 5. If the restart `spread > 10`, return `NotVerifiableFromResidual`.
/// 6. Compute `bound = kappa_hat * relative_residual`. A bound at least one
///    is `Rejected`; a bound below `condition_threshold` is `Credible` with an
///    explicit optimistic-estimate warning; the remaining interval is
///    `NotVerifiableFromResidual`.
///
/// `kappa_hat` is a lower estimate, so the bound is optimistic rather than a
/// guarantee. The default residual tolerance is `verification_tolerance`, and
/// the default bound threshold is `default_condition_threshold`.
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
        if !estimate.converged {
          let cause = condition_failure_reason(matrix)
          CredibilityReport::new(
            NotVerifiableFromResidual,
            report.residual_norm,
            relative,
            estimate,
            None,
            "条件数估计未收敛，无法给出可信判定（condition estimate not converged）: \{cause}. A passing residual is insufficient for a reliable verdict; use a direct method or a structure-aware analysis.",
          )
        } else if !estimate.estimable {
          let cause = condition_failure_reason(matrix)
          CredibilityReport::new(
            NotVerifiableFromResidual,
            report.residual_norm,
            relative,
            estimate,
            None,
            "条件数不可估计，无法给出可信判定（condition number is not estimable）: \{cause}.",
          )
        } else if !is_finite(estimate.kappa) ||
          estimate.kappa.to_double() > 1.0 / credibility_machine_epsilon {
          CredibilityReport::new(
            Rejected,
            report.residual_norm,
            relative,
            estimate,
            None,
            "条件数估计超过机器精度倒数，矩阵接近奇异（kappa_hat > 1 / eps_mach）; a residual-based error bound cannot support acceptance.",
          )
        } else if estimate.spread > credibility_restart_spread_limit {
          CredibilityReport::new(
            NotVerifiableFromResidual,
            report.residual_norm,
            relative,
            estimate,
            None,
            "多次重启结果离散度超过 10 倍，条件数估计不可靠（restart spread > 10）; a residual-based verdict is not reliable.",
          )
        } else {
          let bound = estimate.kappa.to_double() * relative.to_double()
          if !is_finite_double(bound) || bound >= 1.0 {
            CredibilityReport::new(
              Rejected,
              report.residual_norm,
              relative,
              estimate,
              None,
              "误差上界 >= 1，扰动理论不提供有效保证（the error bound is trivial）; reject acceptance.",
            )
          } else if bound < threshold.to_double() {
            let qualification = if estimate.is_well_conditioned {
              "well-conditioned; "
            } else {
              ""
            }
            CredibilityReport::new(
              Credible,
              report.residual_norm,
              relative,
              estimate,
              Some(bound),
              "\{qualification}残差达标，乐观误差上界为 \{bound.to_string()}，低于阈值。本判定基于幂迭代条件数下界估计，真实条件数可能更大，误差上界为乐观估计（optimistic estimate, not a guarantee）.",
            )
          } else {
            CredibilityReport::new(
              NotVerifiableFromResidual,
              report.residual_norm,
              relative,
              estimate,
              None,
              "误差上界介于阈值和 1 之间，无法给出可信判定（the error bound is between the threshold and one）.",
            )
          }
        }
      }
    }
  }
}
