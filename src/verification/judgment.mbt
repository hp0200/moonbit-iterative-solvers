///|
/// Fixed declaration carried by every refutation proof.
pub let refutation_claim : String = "存在解必满足候选误差下界 d_lower > tolerance。"

///|
/// Fixed declaration carried by every enclosure proof.
pub let enclosure_claim : String = "认证包围包含真解，且候选到包围端点的误差上界 <= tolerance。"

///|
/// Fixed declaration for the retired contradiction certificate. It is only a
/// witness about the supplied box and can never justify rejecting the candidate.
pub let box_exclusion_claim : String = "您提供的盒内无解，仅供参考，不构成对候选的判定；该见证不可独立支撑对候选的拒绝。"

///|
/// Replayable witness that one caller-supplied box contains no solution.
///
/// This is deliberately not a `Proof`. It cannot appear in `Judgment::Proven`.
pub struct BoxExclusionWitness {
  certificate : ContradictionCertificate
}

///|
pub fn BoxExclusionWitness::new(
  certificate : ContradictionCertificate,
) -> BoxExclusionWitness {
  { certificate, }
}

///|
pub fn BoxExclusionWitness::verify(
  self : BoxExclusionWitness,
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  candidate : Array[Float],
) -> Bool {
  verify_certificate(
    CredibilityCertificate::Contradiction(self.certificate),
    matrix,
    rhs,
    candidate,
  )
}

///|
/// Candidate-bound acceptance enclosure. The wrapped acceptance certificate is
/// the replayable form: fixed naive Krawczyk inclusion, certified intersection,
/// and candidate endpoint upper bound at most the threshold.
pub struct EnclosureCertificate {
  acceptance : AcceptanceCertificate
}

///|
pub fn EnclosureCertificate::new(
  acceptance : AcceptanceCertificate,
) -> EnclosureCertificate {
  { acceptance, }
}

///|
pub fn EnclosureCertificate::verify(
  self : EnclosureCertificate,
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  candidate : Array[Float],
) -> Bool {
  verify_certificate(
    CredibilityCertificate::Acceptance(self.acceptance),
    matrix,
    rhs,
    candidate,
  )
}

///|
pub fn EnclosureCertificate::claim(self : EnclosureCertificate) -> String {
  match self.acceptance.kappa_bound {
    Option::Some(value) => value.claim()
    Option::None => enclosure_claim
  }
}

///|
/// The only two terminal proof forms.
pub(all) enum Proof {
  Refutation(RefutationCertificate)
  Enclosure(EnclosureCertificate)
}

///|
pub fn Proof::claim(self : Proof) -> String {
  match self {
    Refutation(_) => refutation_claim
    Enclosure(value) => value.claim()
  }
}

///|
pub fn Proof::verify(
  self : Proof,
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  candidate : Array[Float],
) -> Bool {
  match self {
    Refutation(value) =>
      verify_certificate(
        CredibilityCertificate::Refutation(value),
        matrix,
        rhs,
        candidate,
      )
    Enclosure(value) => value.verify(matrix, rhs, candidate)
  }
}

///|
/// Structured non-terminal advice. `box_exclusion` is diagnostic only.
pub struct JudgmentAdvice {
  message : String
  used_method : VerificationMethod
  box_exclusion : BoxExclusionWitness?
}

///|
pub fn JudgmentAdvice::new(
  message : String,
  used_method : VerificationMethod,
  box_exclusion? : BoxExclusionWitness,
) -> JudgmentAdvice {
  { message, used_method, box_exclusion, }
}

///|
/// A terminal judgment is impossible without one of the two proof forms.
pub(all) enum Judgment {
  Proven(Proof)
  NotVerifiable(JudgmentAdvice)
}

///|
pub fn Judgment::is_proven(self : Judgment) -> Bool {
  match self {
    Proven(_) => true
    NotVerifiable(_) => false
  }
}

///|
pub fn Judgment::is_not_verifiable(self : Judgment) -> Bool {
  match self {
    Proven(_) => false
    NotVerifiable(_) => true
  }
}

///|
fn judgment_from_report(
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  candidate : Array[Float],
  report : CredibilityReport,
) -> Judgment {
  match (report.verdict, report.certificate) {
    (Rejected, Some(CredibilityCertificate::Refutation(value))) => {
      let proof = Proof::Refutation(value)
      if proof.verify(matrix, rhs, candidate) {
        Proven(proof)
      } else {
        NotVerifiable(
          JudgmentAdvice::new(
            "拒绝证书重放失败，终态降级为 NotVerifiable。",
            report.used_method,
          ),
        )
      }
    }
    (NoContradictionFound, Some(CredibilityCertificate::Acceptance(value))) => {
      let proof = Proof::Enclosure(EnclosureCertificate::new(value))
      if proof.verify(matrix, rhs, candidate) {
        Proven(proof)
      } else {
        NotVerifiable(
          JudgmentAdvice::new(
            "接受证书重放失败，终态降级为 NotVerifiable。",
            report.used_method,
          ),
        )
      }
    }
    (_, Some(CredibilityCertificate::Contradiction(value))) =>
      NotVerifiable(
        JudgmentAdvice::new(
          box_exclusion_claim,
          VerificationMethod::IntervalNewton,
          box_exclusion=BoxExclusionWitness::new(value),
        ),
      )
    _ => NotVerifiable(JudgmentAdvice::new(report.reason, report.used_method))
  }
}

///|
/// Proof-producing entry point. Terminal outcomes are only `Proven(Proof)`;
/// κ diagnostics, caller-box exclusions, invalid input, and failed inflation
/// remain `NotVerifiable` advice.
pub fn judge(
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  candidate : Array[Float],
  tolerance? : Float,
  inverse_approx? : Array[Array[Float]],
  initial_box? : IntervalVector,
) -> Judgment {
  let threshold = match tolerance {
    Some(value) => value
    None => verification_tolerance
  }
  let report = match (inverse_approx, initial_box) {
    (Some(inverse), Some(box)) =>
      verify_solution_with_credibility(
        matrix,
        rhs,
        candidate,
        inverse_approx=inverse,
        initial_box=box,
        tolerance=threshold,
      )
    (Some(inverse), None) =>
      verify_solution_with_credibility(
        matrix,
        rhs,
        candidate,
        inverse_approx=inverse,
        tolerance=threshold,
      )
    (None, Some(box)) =>
      verify_solution_with_credibility(
        matrix,
        rhs,
        candidate,
        initial_box=box,
        tolerance=threshold,
      )
    (None, None) =>
      verify_solution_with_credibility(
        matrix,
        rhs,
        candidate,
        tolerance=threshold,
      )
  }
  judgment_from_report(matrix, rhs, candidate, report)
}
