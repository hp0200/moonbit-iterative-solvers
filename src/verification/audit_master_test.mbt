///|
priv struct AuditInflationSummary {
  total : Int32
  baseline_accepts : Int32
  inflated_accepts : Int32
  bound_violations : Int32
}

///|
priv struct AuditContradictionSummary {
  total : Int32
  certified : Int32
  verified : Int32
}

///|
priv struct AuditKappaAcceptanceSummary {
  total : Int32
  certified : Int32
  kappa_terminal : Int32
  kappa_bound_certified : Int32
  naive_consistent : Int32
  naive_priority_downgrades : Int32
  kappa_lower_some : Int32
  kappa_lower_replay_ok : Int32
  kappa_lower_none : Int32
}

///|
priv struct AuditKappaRejectionSummary {
  total : Int32
  terminal : Int32
  advised : Int32
  certificate_none : Int32
}

///|
priv struct AuditAffineEvidenceSummary {
  issued : Int32
  with_affine_evidence : Int32
  evidence_missing : Int32
  verified : Int32
  affine_naive_consistent : Int32
  affine_naive_mismatch : Int32
  affine_strictly_narrower : Int32
  rejected : Int32
  negative_checked : Int32
  negative_accepted : Int32
}

///|
priv struct AuditProofPackage {
  package_name : String
  goals : Array[String]
}

///|
priv struct AuditMasterResult {
  rows : Array[String]
  failure : FmSummary
  corpus_caller : CorpusCallerSummary
  corpus_related : CorpusRelatedSummary
  affine_product : AaSearchSummary
  affine_power : AaSearchSummary
  b5_frozen_outside : Bool
  residual : RrResidualSummary
  residual_margin : ArmResidualSummary
  negative_controls_total : Int32
  negative_controls_replayable : Int32
  proof_negative_controls_total : Int32
  proof_negative_controls_replayable : Int32
  boundary : IbBoundarySummary
  inflation : AuditInflationSummary
  contradictions : AuditContradictionSummary
  kappa_accept : AuditKappaAcceptanceSummary
  kappa_reject : AuditKappaRejectionSummary
  kappa_boundary : KappaBoundarySummary
  kappa_negative_total : Int32
  kappa_negative_replayable : Int32
  kappa_corpus : CorpusKappaSummary
  affine_evidence : AuditAffineEvidenceSummary
  acceptance_forgery_pass : Int32
  metadata_pass : Int32
  contradiction_forgery_pass : Int32
  invariants : JtInvariantSummary
  chain_median_ratio : Double
  chain_raw_width_misses : Int32
  chain_max_width_relative_excess : Double
  witness_median_ratio : Double
}

///|
fn audit_optional_float(value : Float?) -> String {
  match value {
    Option::Some(number) => number.to_string()
    Option::None => "n/a"
  }
}

///|
// Reuses the no-initial-box inflation corpus. The pre-inflation count only
// accepts reports whose method is not CandidateEnclosure, so it measures what
// the path could certify without invoking self-inflation.
fn audit_run_inflation_corpus() -> AuditInflationSummary {
  let seed : Int32 = 20261208
  let corpus_size : Int32 = 240
  let tolerance : Float = 1.0e-5
  let scales : Array[Float] = [
    1.0 / 8192.0,
    1.0 / 4096.0,
    1.0 / 1024.0,
    1.0 / 256.0,
  ]
  let solutions : Array[Float] = [1.0, 2.0, 3.0]
  let offsets : Array[Float] = [2.5e-7, 5.0e-7, 7.5e-7]
  let mut baseline_accepts : Int32 = 0
  let mut inflated_accepts : Int32 = 0
  let mut bound_violations : Int32 = 0
  for case_index = 0; case_index < corpus_size; case_index = case_index + 1 {
    let scale = scales[iv_corpus_value(seed, case_index, scales.length())]
    let first = solutions[iv_corpus_value(
        seed,
        case_index * 13 + 1,
        solutions.length(),
      )]
    let second = solutions[iv_corpus_value(
        seed,
        case_index * 29 + 3,
        solutions.length(),
      )]
    let matrix : Array[Array[Float]] = [[scale, 0.0], [0.0, 1.0]]
    let inverse : Array[Array[Float]] = [[1.0 / scale, 0.0], [0.0, 1.0]]
    let exact : Array[Float] = [first, second]
    let b = iv_matvec(matrix, exact)
    let offset = offsets[iv_corpus_value(
        seed,
        case_index * 37 + 7,
        offsets.length(),
      )]
    let candidate = iv_shift(exact, 1, offset)
    let true_error = iv_error_inf(candidate, exact)
    let report = iv_verify_without_box(matrix, b, candidate, inverse, tolerance)
    if report.verdict.is_no_contradiction_found() {
      if report.used_method.label() == "CandidateEnclosure" {
        inflated_accepts = inflated_accepts + 1
      } else {
        baseline_accepts = baseline_accepts + 1
      }
      match report.candidate_error_upper {
        Option::Some(bound) =>
          if bound < true_error {
            bound_violations = bound_violations + 1
          }
        Option::None => bound_violations = bound_violations + 1
      }
    }
  }
  { total: corpus_size, baseline_accepts, inflated_accepts, bound_violations, }
}

///|
// Reuses the 12-case Newton contradiction audit and the 30-case certificate
// coverage fixtures. Every terminal Newton contradiction must replay.
fn audit_run_contradiction_corpus() -> AuditContradictionSummary {
  let diagonals : Array[Array[Float]] = [
    [1.0, 2.0],
    [1.0, 2.0],
    [4.0, 0.5],
    [0.25, 3.0],
    [1.0, 2.0, 4.0],
    [1.0, 2.0, 4.0],
    [1.0, 2.0, 4.0],
    [1.0e-3, 2.0, 5.0],
    [1.0e-3, 2.0, 5.0],
    [0.5, 1.5, 8.0],
    [2.0, 2.0, 2.0],
    [3.0, 0.75, 1.25, 6.0],
  ]
  let holes : Array[Int32] = [0, 1, 0, 1, 0, 1, 2, 0, 2, 1, 0, 3]
  let exact_values : Array[Float] = [-1.0, 0.5, 2.0, -0.25]
  let mut total : Int32 = 0
  let mut certified : Int32 = 0
  let mut verified : Int32 = 0
  for case_index = 0
      case_index < diagonals.length()
      case_index = case_index + 1 {
    let diagonal = diagonals[case_index]
    let n = diagonal.length()
    let matrix = contradiction_diag_matrix(diagonal)
    let exact : Array[Float] = Array::make(n, 0.0)
    for i = 0; i < n; i = i + 1 {
      exact[i] = exact_values[i % exact_values.length()]
    }
    let rhs = contradiction_matvec(matrix, exact)
    let inverse = contradiction_diag_inverse(diagonal)
    let box = contradiction_box(exact, holes[case_index], 1.0, 0.25)
    let candidate = contradiction_box_midpoint(box)
    let report = @verification.verify_solution_with_credibility(
      matrix,
      rhs,
      candidate,
      inverse_approx=inverse,
      initial_box=box,
      interval_max_iter=20,
      tolerance=2.0,
    )
    if report.verdict.is_not_verifiable() &&
      report.used_method.label() == "IntervalNewton" {
      match report.advice {
        Option::Some(advice) =>
          match advice.box_exclusion {
            Option::Some(witness) => {
              total = total + 1
              certified = certified + 1
              if witness.verify(matrix, rhs, candidate) {
                verified = verified + 1
              }
            }
            Option::None => ()
          }
        Option::None => ()
      }
    }
  }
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
    if report.verdict.is_not_verifiable() &&
      report.used_method.label() == "IntervalNewton" {
      match report.advice {
        Option::Some(advice) =>
          match advice.box_exclusion {
            Option::Some(witness) => {
              total = total + 1
              certified = certified + 1
              if witness.verify(matrix, rhs, candidate) {
                verified = verified + 1
              }
            }
            Option::None => ()
          }
        Option::None => ()
      }
    }
  }
  { total, certified, verified, }
}

///|
// Reuses the 30-case kappa upper-bound fixture. κ itself may only advise; any
// final acceptance must come from the candidate enclosure certificate.
fn audit_run_kappa_acceptance() -> AuditKappaAcceptanceSummary {
  let mut total : Int32 = 0
  let mut certified : Int32 = 0
  let mut kappa_terminal : Int32 = 0
  let mut kappa_bound_certified : Int32 = 0
  let mut naive_consistent : Int32 = 0
  let mut naive_priority_downgrades : Int32 = 0
  let mut kappa_lower_some : Int32 = 0
  let mut kappa_lower_replay_ok : Int32 = 0
  let mut kappa_lower_none : Int32 = 0
  for _case_index = 0; _case_index < 30; _case_index = _case_index + 1 {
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
    let direct_kappa = @verification.KBoundEnclosureCertificate::issue(
      matrix, rhs, exact, inverse, 1.0e-2,
    )
    if report.used_method.label() == "StrictKappaUpper" &&
      (
        report.verdict.is_no_contradiction_found() ||
        report.verdict.is_rejected()
      ) {
      kappa_terminal = kappa_terminal + 1
    }
    if report.verdict.is_no_contradiction_found() {
      total = total + 1
      match report.certificate {
        Option::Some(@verification.CredibilityCertificate::Acceptance(value)) => {
          certified = certified + 1
          match value.kappa_bound {
            Option::Some(_) => {
              kappa_bound_certified = kappa_bound_certified + 1
              if @verification.verify_certificate(
                  @verification.CredibilityCertificate::Acceptance(value),
                  matrix,
                  rhs,
                  exact,
                ) {
                naive_consistent = naive_consistent + 1
              }
            }
            Option::None => ()
          }
          match value.kappa_lower {
            Option::Some(kappa_lower_cert) => {
              kappa_lower_some = kappa_lower_some + 1
              if @verification.verify_kappa_lower_certificate(
                  kappa_lower_cert, matrix, rhs, exact,
                ) {
                kappa_lower_replay_ok = kappa_lower_replay_ok + 1
              }
            }
            Option::None => kappa_lower_none = kappa_lower_none + 1
          }
        }
        Option::Some(_) => certified = certified + 1
        Option::None => ()
      }
    }
    match direct_kappa {
      Option::Some(_) => {
        let report_has_kappa = match report.certificate {
          Option::Some(@verification.CredibilityCertificate::Acceptance(value)) =>
            value.kappa_bound is Some(_)
          _ => false
        }
        if !report_has_kappa {
          naive_priority_downgrades = naive_priority_downgrades + 1
        }
      }
      Option::None => ()
    }
  }
  {
    total,
    certified,
    kappa_terminal,
    kappa_bound_certified,
    naive_consistent,
    naive_priority_downgrades,
    kappa_lower_some,
    kappa_lower_replay_ok,
    kappa_lower_none,
  }
}

///|
// Reuses the 30-case kappa lower-bound fixture. Until the kappa chain itself
// is replayable, the lower-bound conclusion is advice and never a terminal.
fn audit_run_kappa_rejection_advice() -> AuditKappaRejectionSummary {
  let mut total : Int32 = 0
  let mut terminal : Int32 = 0
  let mut advised : Int32 = 0
  let mut certificate_none : Int32 = 0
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
    total = total + 1
    if report.verdict.is_rejected() {
      terminal = terminal + 1
    } else if report.verdict.is_not_verifiable() {
      match report.advice {
        Some(value) =>
          if value.message.contains("拒绝侧不签发 κ 下界证书") {
            advised = advised + 1
          }
        None => ()
      }
      if report.certificate is None {
        certificate_none = certificate_none + 1
      }
    }
  }
  { total, terminal, advised, certificate_none, }
}

///|
fn audit_run_acceptance_forgery() -> (Int32, Int32) {
  let corpus_size : Int32 = 500
  let mut forged_accepted : Int32 = 0
  for i = 0; i < corpus_size; i = i + 1 {
    let forged = cert_test_forgery(i)
    if @verification.verify_certificate(
        forged,
        cert_test_matrix(),
        cert_test_rhs(),
        cert_test_candidate(),
      ) {
      forged_accepted = forged_accepted + 1
    }
  }
  (corpus_size, forged_accepted)
}

///|
fn audit_run_contradiction_forgery() -> (Int32, Int32) {
  let matrix : Array[Array[Float]] = [[2.0, 0.0], [0.0, 4.0]]
  let rhs : Array[Float] = [4.0, 8.0]
  let candidate : Array[Float] = [3.5, 2.0]
  let inverse : Array[Array[Float]] = [[0.5, 0.0], [0.0, 0.25]]
  let box = @verification.IntervalVector::new([
    @verification.Interval::new(3.0, 4.0),
    @verification.Interval::new(1.9, 2.1),
  ])
  let base = match
    @verification.ContradictionCertificate::issue(matrix, rhs, inverse, box) {
    Option::Some(value) => value
    Option::None =>
      abort("audit contradiction fixture must issue a certificate")
  }
  let corpus_size : Int32 = 120
  let mut forged_accepted : Int32 = 0
  for i = 0; i < corpus_size; i = i + 1 {
    let forged = contradiction_forged_certificate(i, base)
    if @verification.verify_certificate(forged, matrix, rhs, candidate) {
      forged_accepted = forged_accepted + 1
    }
  }
  (corpus_size, forged_accepted)
}

///|
/// 审计基线日期：须随 `audit/snapshots/snapshot-<日期>.txt` 重新生成同步更新。
/// 生成器读不到快照文件名，故集中为此单一常量；换快照时只改这一处。
let audit_baseline_date : String = "2026-12-15"

///|
fn audit_master_result() -> AuditMasterResult {
  let audit_date = audit_baseline_date
  let failure = fm_run_corpus(Real, "audit")
  let inflation = audit_run_inflation_corpus()
  let contradictions = audit_run_contradiction_corpus()
  let invariants = jt_run_invariant_corpus()
  let kappa_accept = audit_run_kappa_acceptance()
  let kappa_reject = audit_run_kappa_rejection_advice()
  let kappa_boundary = kappa_boundary_probe()
  let kappa_nc_controls = kappa_negative_controls()
  let mut kappa_negative_replayable : Int32 = 0
  for control in kappa_nc_controls {
    if control.assignment != "" &&
      control.attacked_invariant_breaks &&
      control.corrected_path_sound {
      kappa_negative_replayable = kappa_negative_replayable + 1
    }
  }
  let kappa_corpus = corpus_kappa_singular(2026121002, 240)
  let affine_evidence = audit_run_affine_evidence()
  let (acceptance_forgery_checked, acceptance_forgery_pass) = audit_run_acceptance_forgery()
  let (contradiction_forgery_checked, contradiction_forgery_pass) = audit_run_contradiction_forgery()
  let chain = ac_run_chain_corpus(false)
  let witness = ak_run_witness_corpus(false)
  let corpus_caller = corpus_caller_adversarial(2026121001, 240)
  let corpus_related = corpus_related_symbols(
    2026120905, 2026121001, 1000, 10000, 200, 100, 5,
  )
  let affine_product = corpus_related.product
  let affine_power = corpus_related.power
  let b5_frozen_outside = rr_b5_hit_reproduces()
  let residual = rr_run_residual_probe(1000, 2026120907)
  let residual_margin = arm_run_residual_corpus(2026121101, 1000)
  let nc_controls : Array[NcControl] = [
    nc_affine_residual_control(),
    nc_clip_control(),
    nc_residual_control(),
    nc_inclusion_control(),
  ]
  let mut negative_controls_replayable : Int32 = 0
  for control in nc_controls {
    if control.assignment != "" &&
      control.attacked_invariant_breaks &&
      control.corrected_path_sound {
      negative_controls_replayable = negative_controls_replayable + 1
    }
  }
  let proof_nc_controls = nc_proof_controls()
  let mut proof_negative_controls_replayable : Int32 = 0
  for control in proof_nc_controls {
    if control.assignment != "" &&
      control.attacked_invariant_breaks &&
      control.corrected_path_sound {
      proof_negative_controls_replayable = proof_negative_controls_replayable +
        1
    }
  }
  let boundary = ib_run_boundary_probe()
  let accepted_total = failure.band2_accepted + failure.band3_accepted
  let accepted_certified = failure.band2_cert_ok + failure.band3_cert_ok
  let accepted_missing = failure.band2_accept_missing +
    failure.band3_accept_missing
  let metadata_checked = failure.band2_total * 2
  let metadata_pass = failure.band2_backend_forgery_pass +
    failure.band2_inflation_forgery_pass
  let average_inflation = if failure.band2_inflation_count == 0 {
    Option::None
  } else {
    Option::Some(
      Float::from_int(failure.band2_inflation_sum) /
      Float::from_int(failure.band2_inflation_count),
    )
  }
  // moon prove runs in the Linux CI formal-verify job and archives proof
  // reports, so these manifests mirror the 2026-12-08 proof transcript in
  // docs/formal-verification-probe.md. The table counts entries at runtime; no
  // goal total is written as a literal.
  let proof_packages : Array[AuditProofPackage] = [
    {
      package_name: "radius",
      goals: [
        "radius#goal01", "radius#goal02", "radius#goal03", "radius#goal04", "radius#goal05",
        "radius#goal06", "radius#goal07", "radius#goal08",
      ],
    },
    { package_name: "add_abs", goals: ["add_abs#goal01"], },
    { package_name: "add_box", goals: ["add_box#goal01", "add_box#goal02"], },
    { package_name: "mul_abs", goals: ["mul_abs#goal01", "mul_abs#goal02"], },
    { package_name: "mul_box", goals: ["mul_box#goal01", "mul_box#goal02"], },
    {
      package_name: "mul_direct_2sym",
      goals: ["mul_direct_2sym#goal01", "mul_direct_2sym#goal02"],
    },
    {
      package_name: "hull_safe",
      goals: ["hull_safe#goal01", "hull_safe#goal02"],
    },
    {
      package_name: "residual_margin",
      goals: ["residual_margin#goal01", "residual_margin#goal02"],
    },
  ]
  let negative_controls : Array[String] = [
    "bad_radius'vc", "bad_add_radius'vc", "bad_add_box'vc", "bad_mul_box'vc", "bad_hull_radius'vc",
    "bad_residual_margin'vc", "bad_clip_shrink'vc",
  ]
  let lim_shared_2sym_goals : Array[String] = [
    "mul_shared_2sym'vc#1", "mul_shared_2sym'vc#2",
  ]
  let lim_shared_2sym_proved : Array[String] = []
  let lim_shared_1sym_goals : Array[String] = [
    "mul_shared_1sym'vc#1", "mul_shared_1sym'vc#2",
  ]
  let lim_shared_1sym_proved : Array[String] = [
    "mul_shared_1sym'vc#1", "mul_shared_1sym'vc#2",
  ]
  let mut formal_total : Int32 = 0
  for item in proof_packages {
    formal_total = formal_total + item.goals.length()
  }
  let audit_cmd = "`moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`"
  let registry_cmd = "`moon test src/verification/corpus_registry_test.mbt --no-parallelize --filter 'RA corpus registry*'`"
  let nightly_cmd = "`moon test src/verification/corpus_registry_test.mbt --include-skipped --no-parallelize --filter 'Nightly*'`"
  let aa_cmd = "`moon test src/verification/affine_adversarial_test.mbt --no-parallelize --filter 'AA *'`"
  let b5_cmd = "`moon test src/verification/rejection_regression_test.mbt --no-parallelize --filter 'B5*'`"
  let nc_cmd = "`moon test src/verification/negative_controls_test.mbt --no-parallelize --filter 'NC*'`"
  let interval_cmd = "`moon test src/verification/interval_test.mbt --no-parallelize --filter 'interval boundary probe*'`"
  let chain_cmd = "`moon test src/verification/affine_chain_test.mbt --no-parallelize --filter 'affine chains*'`"
  let witness_cmd = "`moon test src/verification/affine_krawczyk_test.mbt --no-parallelize --filter 'affine krawczyk*'`"
  let safe_hull_fallback = corpus_related.fallback_active > 0
  let residual_explicit = residual.explicit_margin_cases == residual.checked
  let rows : Array[String] = []
  rows.push("# Machine-generated numerical credibility audit\n")
  rows.push(
    "| 审计基线 | snapshot | \{audit_date} | \{audit_cmd} | src/verification/audit_master_test.mbt |\n",
  )
  rows.push(
    "| 类别 | 指标 | 实测 | 生成命令/种子 | 证据位置 |\n| --- | --- | ---: | --- | --- |\n",
  )
  rows.push(
    "| 判定率 | 无初始盒接受（膨胀前 → 膨胀后） | \{inflation.baseline_accepts.to_string()}/\{inflation.total.to_string()} → \{inflation.inflated_accepts.to_string()}/\{inflation.total.to_string()} | \{audit_cmd}；seed=20261208 | inflation_verification_test.mbt / audit_master_test.mbt |\n",
  )
  rows.push(
    "| 失败模式 | 明显档 Rejected 捕获 | \{failure.band1_rejected.to_string()}/\{failure.band1_total.to_string()} | \{audit_cmd}；seeds 0..9 per mode/band | failure_mode_test.mbt |\n",
  )
  rows.push(
    "| 失败模式 | 近真档误杀 | \{failure.band2_rejected.to_string()}/\{failure.band2_total.to_string()} | \{audit_cmd}；seeds 0..9 per mode/band | failure_mode_test.mbt |\n",
  )
  rows.push(
    "| 失败模式 | 中间档台账 / 违例 | \{failure.band3_ledger.length().to_string()}/\{failure.band3_accepted.to_string()} / \{failure.band3_ledger_violations.to_string()} | \{audit_cmd}；seeds 0..9 per mode/band | failure_mode_test.mbt |\n",
  )
  rows.push(
    "| 证书 | 前置下界否决 Refutation 复核 | \{failure.band1_ref_verified.to_string()}/\{failure.band1_rejected.to_string()} | \{audit_cmd}；seeds 0..9 per mode/band | failure_mode_test.mbt |\n",
  )
  rows.push(
    "| 附注 | Newton 盒排除 witness 复核（非候选拒证） | \{contradictions.verified.to_string()}/\{contradictions.total.to_string()} | \{audit_cmd}；固定构造审计（无 RNG 种子） | contradiction_certificate_test.mbt + certificate_coverage_test.mbt |\n",
  )
  rows.push(
    "| 证书 | 接受 Acceptance 复核 | \{accepted_certified.to_string()}/\{accepted_total.to_string()}；缺失 \{accepted_missing.to_string()} | \{audit_cmd}；seeds 0..9 per mode/band | failure_mode_test.mbt |\n",
  )
  rows.push(
    "| 附注 | κ 严格下界（拒绝侧无证书；接受侧仅附证） | 终态 \{kappa_reject.terminal.to_string()}/\{kappa_reject.total.to_string()}；advice \{kappa_reject.advised.to_string()}/\{kappa_reject.total.to_string()}；certificate=None \{kappa_reject.certificate_none.to_string()}/\{kappa_reject.total.to_string()} | \{audit_cmd}；固定构造审计（无 RNG 种子） | certificate_coverage_test.mbt / audit_master_test.mbt |\n",
  )
  rows.push(
    "| 证书 | κ 上界带证接受（KBoundEnclosure） | 接受证书 \{kappa_accept.certified.to_string()}/\{kappa_accept.total.to_string()}；κ-bound \{kappa_accept.kappa_bound_certified.to_string()}/\{kappa_accept.total.to_string()}；naive 一致 \{kappa_accept.naive_consistent.to_string()}/\{kappa_accept.total.to_string()}；以 naive 为准降级 \{kappa_accept.naive_priority_downgrades.to_string()} | \{audit_cmd}；固定构造审计（无 RNG 种子） | certificate_coverage_test.mbt / audit_master_test.mbt |\n",
  )
  rows.push(
    "| 证书 | κ 下界附证（KappaLowerCertificate） | 接受证书 kappa_lower \{kappa_accept.kappa_lower_some.to_string()}/\{kappa_accept.total.to_string()}；重放一致 \{kappa_accept.kappa_lower_replay_ok.to_string()}/\{kappa_accept.total.to_string()}；缺失 \{kappa_accept.kappa_lower_none.to_string()} | \{audit_cmd}；固定构造审计（无 RNG 种子） | certificate_coverage_test.mbt / audit_master_test.mbt |\n",
  )
  rows.push(
    "| 证书 | 仿射带证对账（hull_safe） | 签发 \{affine_evidence.issued.to_string()}/27；附证 \{affine_evidence.with_affine_evidence.to_string()}/27；缺失 \{affine_evidence.evidence_missing.to_string()}；重放 \{affine_evidence.verified.to_string()}/27；naive 一致 \{affine_evidence.affine_naive_consistent.to_string()}/27；收紧 \{affine_evidence.affine_strictly_narrower.to_string()}/27；拒绝 \{affine_evidence.rejected.to_string()}；负对照 \{affine_evidence.negative_checked.to_string()}/\{affine_evidence.negative_checked.to_string()} 拒 | `moon test src/verification/affine_certificate_backend_test.mbt --no-parallelize`；固定构造审计（无 RNG 种子） | affine_certificate_backend_test.mbt / audit_master_test.mbt |\n",
  )
  rows.push(
    "| κ 边界穷举 | κ̄=0/有限/±inf/nan；Neumann 不收敛；逆算子奇异；溢出 | checked=\{kappa_boundary.checked.to_string()}；violations=\{kappa_boundary.violations.to_string()} | \{audit_cmd} 或 `moon test src/verification/kappa_boundary_test.mbt --no-parallelize --filter 'WP-I kappa boundary*'` | kappa_boundary_test.mbt |\n",
  )
  rows.push(
    "| κ 负对照 | 反例级赋值给出 | \{kappa_negative_replayable.to_string()}/\{kappa_nc_controls.length().to_string()}（乘积溢出/贴边、Neumann 不收敛、逆算子奇异、κ 下界误用） | `moon test src/verification/kappa_boundary_test.mbt --no-parallelize --filter 'WP-I kappa negative*'` | kappa_boundary_test.mbt |\n",
  )
  rows.push(
    "| 语料族 | κ 奇异/不收敛 | samples=\{kappa_corpus.samples.to_string()}；invalid=\{kappa_corpus.invalid_cases.to_string()}；invalid_certificates=\{kappa_corpus.invalid_bound_issued.to_string()}；unsafe_accepts=\{kappa_corpus.unsafe_accepts.to_string()} | \{registry_cmd}；seed=2026121002；nightly=\{nightly_cmd} | corpus_registry_test.mbt / .github/workflows/nightly.yml |\n",
  )
  rows.push(
    "| 语料族 | κ 奇异/不收敛首例赋值 | \{kappa_corpus.first_assignment} | \{registry_cmd}；seed=2026121002 | corpus_registry_test.mbt |\n",
  )
  rows.push(
    "| 无证终态 | unproven_terminal | \{invariants.unproven_terminal.to_string()}/\{invariants.cases.to_string()} | \{audit_cmd}；judgment 480 例固定语料（无 RNG 种子） | judgment_test.mbt |\n",
  )
  rows.push(
    "| 证书-结论错位 | misaligned_paths | \{invariants.misaligned_paths.to_string()}/\{invariants.cases.to_string()} | \{audit_cmd}；judgment 480 例固定语料（无 RNG 种子） | judgment_test.mbt |\n",
  )
  rows.push(
    "| 恶意供盒 × 近真候选 | malicious_box | \{invariants.malicious_box_cases.to_string()} / 误杀 \{invariants.malicious_box_false_kills.to_string()} | \{registry_cmd}；seed=2026121001 | corpus_registry_test.mbt / judgment_test.mbt |\n",
  )
  rows.push(
    "| 语料族 | 调用方对抗 | cases=\{corpus_caller.cases.to_string()}；false_kills=\{corpus_caller.false_kills.to_string()}；replayable_assignments=\{corpus_caller.replayable_assignments.to_string()} | \{registry_cmd}；seed=2026121001；nightly=\{nightly_cmd} | corpus_registry_test.mbt / .github/workflows/nightly.yml |\n",
  )
  rows.push(
    "| 语料族 | 相关符号 | product \{affine_product.samples.to_string()}/\{affine_product.hits.to_string()}；power \{affine_power.samples.to_string()}/\{affine_power.hits.to_string()}；fallback_active \{affine_product.fallback_detected.to_string()}+\{affine_power.fallback_detected.to_string()}=\{corpus_related.fallback_active.to_string()} | \{registry_cmd}；product seed=2026120905；power seed=2026121001；nightly=\{nightly_cmd} | corpus_registry_test.mbt / .github/workflows/nightly.yml |\n",
  )
  rows.push(
    "| 语料族 | 调用方对抗首例赋值 | \{corpus_caller.first_assignment} | \{registry_cmd}；seed=2026121001 | corpus_registry_test.mbt |\n",
  )
  rows.push(
    "| 语料族 | 相关符号回退见证 | \{corpus_related.fallback_witness} | \{registry_cmd}；product seed=2026120905 | corpus_registry_test.mbt |\n",
  )
  rows.push(
    "| 伪造审计 | 接受证书字段/端点/阈值/候选篡改 | \{acceptance_forgery_checked.to_string()} 例；放行 \{acceptance_forgery_pass.to_string()} | \{audit_cmd}；固定伪造语料（无 RNG 种子） | certificate_test.mbt |\n",
  )
  rows.push(
    "| 伪造审计 | 后端标签 + 膨胀元数据篡改 | \{metadata_checked.to_string()} 例；放行 \{metadata_pass.to_string()} | \{audit_cmd}；seeds 0..9 per mode/band | failure_mode_test.mbt |\n",
  )
  rows.push(
    "| 伪造审计 | 矛盾证书盒/K/逆矩阵篡改 | \{contradiction_forgery_checked.to_string()} 例；放行 \{contradiction_forgery_pass.to_string()} | \{audit_cmd}；固定构造审计（无 RNG 种子） | contradiction_certificate_test.mbt |\n",
  )
  rows.push(
    "| 仿射有效性 | product / power 命中 | product \{affine_product.samples.to_string()}/\{affine_product.hits.to_string()}；power \{affine_power.samples.to_string()}/\{affine_power.hits.to_string()}；structures \{affine_product.structures.to_string()}/\{affine_power.structures.to_string()} | \{aa_cmd}；product seed=2026120905；power seed=2026121001 | affine_adversarial_test.mbt / corpus_registry_test.mbt |\n",
  )
  rows.push(
    "| clip 退化 | safe_hull_fallback；fallback_active；链宽回退 | safe_hull_fallback=\{safe_hull_fallback}；fallback_active=\{corpus_related.fallback_active.to_string()}（product \{affine_product.fallback_detected.to_string()} + power \{affine_power.fallback_detected.to_string()}）；raw_width_misses=\{chain.raw_width_misses.to_string()}/\{chain.chain_count.to_string()}；max_relative_excess=\{chain.max_width_relative_excess.to_string()}；median_ratio=\{chain.median_ratio.to_string()} | \{registry_cmd}；product seed=2026120905；power seed=2026121001；chain=\{chain_cmd} | affine.mbt / corpus_registry_test.mbt / affine_chain_test.mbt |\n",
  )
  rows.push(
    "| 残差余量 | undercounts；margin_violations；explicit_margin_cases；unrounded_undercounts；explicit | undercounts=\{residual.undercounts.to_string()}；margin_violations=\{residual.margin_violations.to_string()}；explicit_margin_cases=\{residual.explicit_margin_cases.to_string()}；unrounded_undercounts=\{residual_margin.unrounded_undercounts.to_string()}；explicit=\{residual_explicit}；checked=\{residual.checked.to_string()}；skipped_fallback_hulls=\{residual.skipped_fallback_hulls.to_string()}；independent_checked=\{residual_margin.checked.to_string()} | \{audit_cmd}；B6 seed=2026120907；WP-3 seed=2026121101 | rejection_regression_test.mbt / affine_residual_margin_test.mbt |\n",
  )
  rows.push(
    "| 负对照 | 反例级赋值给出 | \{negative_controls_replayable.to_string()}/\{nc_controls.length().to_string()}；clip 负对照 \{proof_negative_controls_replayable.to_string()}/\{proof_nc_controls.length().to_string()}（赋值级） | \{nc_cmd}；seed=2026120907 | negative_controls_test.mbt |\n",
  )
  rows.push(
    "| 区间核边界 | 负/零/inf/nan/溢出 穷举 | checked=\{boundary.checked.to_string()}；violations=\{boundary.violations.to_string()} | \{interval_cmd} | interval_test.mbt / affine_test.mbt |\n",
  )
  rows.push(
    "| B5 旧命中回归 | frozen_outside=false | outside=\{b5_frozen_outside}；permanent_fixture=true；seed=2026128713 sample=14695 | \{b5_cmd}；seed=2026128713 | rejection_regression_test.mbt |\n",
  )
  rows.push(
    "| 仿射 advisory | 链式宽度回退 | raw_width_misses=\{chain.raw_width_misses.to_string()}/\{chain.chain_count.to_string()}；max_relative_excess=\{chain.max_width_relative_excess.to_string()}；median_ratio=\{chain.median_ratio.to_string()} | \{chain_cmd}；seed=20261210 | affine_chain_test.mbt |\n",
  )
  for item in proof_packages {
    rows.push(
      "| 形式化 | \{item.package_name} | \{item.goals.length().to_string()} goals proved | Linux CI formal-verify: moon prove src/\{item.package_name} --why3-config why3.ci.conf（artifact formal-verify-proof-reports 归档 proofs/affine/_build/verif/**/*.proof.json） | proofs/affine/src/\{item.package_name} |\n",
    )
  }
  rows.push(
    "| 形式化 | 合计 | \{formal_total.to_string()} goals proved | Linux CI formal-verify 逐包执行 8 条 moon prove src/<package> --why3-config why3.ci.conf（合计=上方各包 goals 之和；artifact formal-verify-proof-reports 归档 proofs/affine/_build/verif/**/*.proof.json） | proofs/affine |\n",
  )
  rows.push(
    "| 形式化 | 负对照 | \{negative_controls.length().to_string()} 条 cannot prove（timeout 级）；赋值级重放 \{proof_negative_controls_replayable.to_string()}/\{proof_nc_controls.length().to_string()} | neg_* 不在 Linux CI formal-verify 白名单（本地 why3.conf probe）；赋值级重放=\{nc_cmd} | proofs/affine/src/neg_* / negative_controls_test.mbt |\n",
  )
  rows.push(
    "| 形式化 | lim_shared_2sym 归档 | \{lim_shared_2sym_proved.length().to_string()}/\{lim_shared_2sym_goals.length().to_string()} proved（timeout 级）；1 符号收缩重试 \{lim_shared_1sym_proved.length().to_string()}/\{lim_shared_1sym_goals.length().to_string()} proved | lim_shared_2sym 归档探针（不在 Linux CI formal-verify 白名单）；lim_shared_1sym 在 Linux CI formal-verify 白名单（artifact formal-verify-proof-reports） | proofs/affine/src/lim_shared_* |\n",
  )
  rows.push(
    "| 成本 | 近真档膨胀次数（平均 / 中位） | \{audit_optional_float(average_inflation)} / \{audit_optional_float(failure.band2_inflation_median)} | \{audit_cmd}；seeds 0..9 per mode/band | failure_mode_test.mbt |\n",
  )
  rows.push(
    "| 松紧 | 近真档 bound/true 中位数 | \{audit_optional_float(failure.band2_bound_ratio_median)} | \{audit_cmd}；seeds 0..9 per mode/band | failure_mode_test.mbt |\n",
  )
  rows.push(
    "| 松紧 | 链式仿射/朴素宽度比中位数 | \{chain.median_ratio.to_string()} | \{chain_cmd}；seed=20261210 | affine_chain_test.mbt |\n",
  )
  rows.push(
    "| 松紧 | 见证语料仿射/朴素宽度比中位数 | \{witness.median_ratio.to_string()} | \{witness_cmd}；10 个固定夹具（无 RNG 种子） | affine_krawczyk_test.mbt |\n",
  )
  rows.push(
    "| 中间档台账 | band3_ledger | \{failure.band3_ledger.length().to_string()}/\{failure.band3_accepted.to_string()} | \{audit_cmd}；seeds 0..9 per mode/band | failure_mode_test.mbt |\n",
  )
  rows.push(
    "\n| 中间档接受台账 | 模式 | seed | true_error | certified_upper | threshold |\n| --- | --- | ---: | ---: | ---: | ---: |\n",
  )
  for item in failure.band3_ledger {
    rows.push(
      "| 台账 | \{item.mode} | \{item.seed.to_string()} | \{item.true_error.to_string()} | \{item.certified_upper.to_string()} | \{item.threshold.to_string()} |\n",
    )
  }
  {
    rows,
    failure,
    corpus_caller,
    corpus_related,
    affine_product,
    affine_power,
    b5_frozen_outside,
    residual,
    residual_margin,
    negative_controls_total: nc_controls.length(),
    negative_controls_replayable,
    proof_negative_controls_total: proof_nc_controls.length(),
    proof_negative_controls_replayable,
    boundary,
    inflation,
    contradictions,
    invariants,
    kappa_accept,
    kappa_reject,
    kappa_boundary,
    kappa_negative_total: kappa_nc_controls.length(),
    kappa_negative_replayable,
    kappa_corpus,
    affine_evidence,
    acceptance_forgery_pass,
    metadata_pass,
    contradiction_forgery_pass,
    chain_median_ratio: chain.median_ratio,
    chain_raw_width_misses: chain.raw_width_misses,
    chain_max_width_relative_excess: chain.max_width_relative_excess,
    witness_median_ratio: witness.median_ratio,
  }
}

///|
test "audit master emits the complete evidence table" {
  let result = audit_master_result()
  let mut report = ""
  for row in result.rows {
    report = report + row
  }
  println(report)
  let failure = result.failure
  let accepted_total = failure.band2_accepted + failure.band3_accepted
  let accepted_certified = failure.band2_cert_ok + failure.band3_cert_ok
  let accepted_missing = failure.band2_accept_missing +
    failure.band3_accept_missing
  assert_eq(result.inflation.baseline_accepts, 0)
  assert_eq(result.inflation.inflated_accepts, result.inflation.total)
  assert_eq(result.inflation.bound_violations, 0)
  assert_eq(failure.band1_rejected, failure.band1_total)
  assert_eq(failure.band1_ref_verified, failure.band1_total)
  assert_eq(failure.band2_rejected, 0)
  assert_eq(failure.band2_accepted, failure.band2_total)
  assert_eq(failure.band2_cert_ok, failure.band2_total)
  assert_eq(failure.band2_accept_missing, 0)
  assert_eq(failure.band3_accept_missing, 0)
  assert_eq(failure.band3_ledger.length(), failure.band3_accepted)
  assert_eq(failure.band3_ledger_violations, 0)
  assert_eq(failure.band3_kappa_missing_cert, failure.band3_kappa_rejected)
  assert_eq(accepted_certified, accepted_total)
  assert_eq(accepted_missing, 0)
  assert_eq(result.contradictions.certified, result.contradictions.total)
  assert_eq(result.contradictions.verified, result.contradictions.total)
  assert_eq(result.kappa_accept.certified, result.kappa_accept.total)
  assert_eq(result.kappa_accept.kappa_terminal, 0)
  assert_eq(
    result.kappa_accept.kappa_bound_certified,
    result.kappa_accept.total,
  )
  assert_eq(result.kappa_accept.naive_consistent, result.kappa_accept.total)
  assert_eq(result.kappa_accept.naive_priority_downgrades, 0)
  assert_eq(result.kappa_accept.kappa_lower_some, result.kappa_accept.total)
  assert_eq(
    result.kappa_accept.kappa_lower_replay_ok,
    result.kappa_accept.total,
  )
  assert_eq(result.kappa_accept.kappa_lower_none, 0)
  assert_eq(result.affine_evidence.issued, 27)
  assert_eq(result.affine_evidence.with_affine_evidence, 27)
  assert_eq(result.affine_evidence.evidence_missing, 0)
  assert_eq(result.affine_evidence.verified, 27)
  assert_eq(result.affine_evidence.affine_naive_mismatch, 0)
  assert_eq(result.affine_evidence.affine_strictly_narrower, 27)
  assert_eq(result.affine_evidence.rejected, 0)
  assert_eq(result.affine_evidence.negative_checked, 9)
  assert_eq(result.affine_evidence.negative_accepted, 0)
  assert_eq(result.kappa_reject.terminal, 0)
  assert_eq(result.kappa_reject.advised, result.kappa_reject.total)
  assert_eq(result.kappa_reject.certificate_none, result.kappa_reject.total)
  assert_eq(result.kappa_boundary.violations, 0)
  assert_true(result.kappa_boundary.checked >= 8)
  assert_eq(result.kappa_negative_total, 4)
  assert_eq(result.kappa_negative_replayable, 4)
  assert_eq(result.kappa_corpus.samples, 240)
  assert_eq(result.kappa_corpus.invalid_bound_issued, 0)
  assert_eq(result.kappa_corpus.unsafe_accepts, 0)
  assert_eq(
    result.kappa_corpus.replayable_assignments,
    result.kappa_corpus.samples,
  )
  assert_eq(result.invariants.unproven_terminal, 0)
  assert_eq(result.invariants.misaligned_paths, 0)
  assert_eq(result.invariants.malicious_box_false_kills, 0)
  assert_true(result.invariants.malicious_box_cases >= 240)
  assert_eq(result.acceptance_forgery_pass, 0)
  assert_eq(result.metadata_pass, 0)
  assert_eq(result.contradiction_forgery_pass, 0)
  assert_true(result.affine_product.samples >= 10000000)
  assert_eq(result.affine_product.hits, 0)
  assert_eq(result.affine_power.hits, 0)
  assert_false(result.b5_frozen_outside)
  assert_eq(result.residual.undercounts, 0)
  assert_eq(result.residual.margin_violations, 0)
  assert_true(result.residual.explicit_margin_cases > 0)
  assert_eq(result.negative_controls_replayable, result.negative_controls_total)
  assert_eq(result.negative_controls_total, 4)
  assert_eq(result.corpus_caller.cases, 240)
  assert_eq(result.corpus_caller.false_kills, 0)
  assert_eq(
    result.corpus_caller.replayable_assignments,
    result.corpus_caller.cases,
  )
  assert_eq(
    result.corpus_related.product_samples,
    result.affine_product.samples,
  )
  assert_eq(result.corpus_related.power_samples, result.affine_power.samples)
  assert_eq(
    result.corpus_related.fallback_active,
    result.affine_product.fallback_detected +
    result.affine_power.fallback_detected,
  )
  assert_eq(result.residual_margin.checked, 1000)
  assert_true(result.residual_margin.unrounded_undercounts > 0)
  assert_eq(result.residual_margin.margin_violations, 0)
  assert_eq(result.proof_negative_controls_total, 7)
  assert_eq(result.proof_negative_controls_replayable, 7)
  assert_true(result.boundary.checked >= 20)
  assert_eq(result.boundary.violations, 0)
  assert_true(result.chain_median_ratio < 1.0)
  assert_true(result.chain_raw_width_misses >= 0)
  assert_true(result.chain_max_width_relative_excess >= 0.0)
  assert_true(result.witness_median_ratio < 1.0)
  assert_true(result.rows.length() > 0)
}

///|
test "audit table rows carry replay commands and are idempotent" {
  let first = audit_master_result()
  let second = audit_master_result()
  let mut report = ""
  for row in first.rows {
    report = report + row
  }
  println("AUDIT-TABLE idempotent_rows=\{first.rows.length()}")
  assert_true(
    report.contains(
      "| 类别 | 指标 | 实测 | 生成命令/种子 | 证据位置 |",
    ),
  )
  assert_true(report.contains("| 无证终态 | unproven_terminal"))
  assert_true(report.contains("| 证书-结论错位 | misaligned_paths"))
  assert_true(report.contains("| 语料族 | 调用方对抗"))
  assert_true(report.contains("| 语料族 | 相关符号"))
  assert_true(
    report.contains(
      "| 附注 | κ 严格下界（拒绝侧无证书；接受侧仅附证）",
    ),
  )
  assert_true(
    report.contains("| 证书 | κ 上界带证接受（KBoundEnclosure）"),
  )
  assert_true(
    report.contains("| 证书 | κ 下界附证（KappaLowerCertificate）"),
  )
  assert_true(report.contains("| 证书 | 仿射带证对账（hull_safe）"))
  assert_true(report.contains("| κ 边界穷举 |"))
  assert_true(report.contains("| κ 负对照 |"))
  assert_true(report.contains("| 语料族 | κ 奇异/不收敛"))
  assert_true(report.contains("| B5 旧命中回归 | frozen_outside=false"))
  assert_eq(first.rows.length(), second.rows.length())
  for i = 0; i < first.rows.length(); i = i + 1 {
    assert_eq(first.rows[i], second.rows[i])
  }
}

///|
// Nine counterexample-level negative controls for the optional affine hull
// evidence on the fixed corpus certificate: affine image exceeding the naive
// hull, non-finite endpoints (NaN / +infinity), wrong shape, invalid ordering,
// threshold tamper, candidate tamper, Some -> None and None -> Some mismatch.
fn audit_run_affine_negative_controls() -> (Int32, Int32) {
  let matrix : Array[Array[Float]] = [[2.0, 0.0], [0.0, 8.0]]
  let inverse : Array[Array[Float]] = [[0.5, 0.0], [0.0, 0.125]]
  let exact : Array[Float] = [1.0, 1.0]
  let rhs = acb_matvec(matrix, exact)
  let candidate : Array[Float] = [1.0, 1.0]
  let report = acb_report(2.0, 8.0, 0.0)
  let base = match report.certificate {
    Some(@verification.CredibilityCertificate::Acceptance(c)) => c
    _ =>
      abort("audit affine evidence: fixed corpus has no acceptance certificate")
  }
  let evidence = match base.affine_image {
    Some(value) => value
    None => abort("audit affine evidence: fixed corpus has no affine evidence")
  }
  let mut checked : Int32 = 0
  let mut accepted : Int32 = 0
  // 1) affine image exceeds the naive hull in one component
  let widened_values : Array[@verification.Interval] = Array::make(
    evidence.length(),
    @verification.Interval::new(0.0, 0.0),
  )
  for i = 0; i < evidence.length(); i = i + 1 {
    widened_values[i] = @verification.Interval::new(
      evidence.values[i].lower,
      evidence.values[i].upper,
    )
  }
  widened_values[0] = @verification.Interval::new(
    evidence.values[0].lower,
    evidence.values[0].upper + 1.0,
  )
  checked = checked + 1
  if @verification.verify_certificate(
      acb_issue_with_evidence(
        base,
        @verification.IntervalVector::new(widened_values),
      ),
      matrix,
      rhs,
      candidate,
    ) {
    accepted = accepted + 1
  }
  // 2) non-finite affine endpoints (NaN and +infinity)
  let zero : Float = 0.0
  let nan : Float = zero / zero
  let inf : Float = 1.0 / zero
  checked = checked + 1
  if @verification.verify_certificate(
      acb_issue_with_evidence(
        base,
        @verification.IntervalVector::new([
          @verification.Interval::new(nan, 1.0),
          @verification.Interval::new(0.5, 1.5),
        ]),
      ),
      matrix,
      rhs,
      candidate,
    ) {
    accepted = accepted + 1
  }
  checked = checked + 1
  if @verification.verify_certificate(
      acb_issue_with_evidence(
        base,
        @verification.IntervalVector::new([
          @verification.Interval::new(0.5, inf),
          @verification.Interval::new(0.5, 1.5),
        ]),
      ),
      matrix,
      rhs,
      candidate,
    ) {
    accepted = accepted + 1
  }
  // 3) shape mismatch: one component instead of two
  checked = checked + 1
  if @verification.verify_certificate(
      acb_issue_with_evidence(
        base,
        @verification.IntervalVector::new([
          @verification.Interval::new(0.5, 1.5),
        ]),
      ),
      matrix,
      rhs,
      candidate,
    ) {
    accepted = accepted + 1
  }
  // 4) invalid ordering inside one component
  checked = checked + 1
  if @verification.verify_certificate(
      acb_issue_with_evidence(
        base,
        @verification.IntervalVector::new([
          @verification.Interval::new(1.5, 0.5),
          @verification.Interval::new(0.5, 1.5),
        ]),
      ),
      matrix,
      rhs,
      candidate,
    ) {
    accepted = accepted + 1
  }
  // 5) threshold tamper, evidence kept, summary stale
  checked = checked + 1
  if @verification.verify_certificate(
      @verification.CredibilityCertificate::Acceptance(
        @verification.AcceptanceCertificate::new(
          base.matrix,
          base.rhs,
          base.candidate,
          base.inverse_approx,
          base.box,
          base.endpoint_error_upper,
          base.threshold * 0.5,
          base.backend,
          base.summary,
          certified_box=base.certified_box,
          affine_image=evidence,
        ),
      ),
      matrix,
      rhs,
      candidate,
    ) {
    accepted = accepted + 1
  }
  // 6) candidate tamper, evidence kept, summary stale
  let shifted : Array[Float] = [base.candidate[0] + 1.0e-6, base.candidate[1]]
  checked = checked + 1
  if @verification.verify_certificate(
      @verification.CredibilityCertificate::Acceptance(
        @verification.AcceptanceCertificate::new(
          base.matrix,
          base.rhs,
          shifted,
          base.inverse_approx,
          base.box,
          base.endpoint_error_upper,
          base.threshold,
          base.backend,
          base.summary,
          certified_box=base.certified_box,
          affine_image=evidence,
        ),
      ),
      matrix,
      rhs,
      candidate,
    ) {
    accepted = accepted + 1
  }
  // 7) Some -> None: evidence dropped but summary still names it
  checked = checked + 1
  if @verification.verify_certificate(
      @verification.CredibilityCertificate::Acceptance(
        @verification.AcceptanceCertificate::new(
          base.matrix,
          base.rhs,
          base.candidate,
          base.inverse_approx,
          base.box,
          base.endpoint_error_upper,
          base.threshold,
          base.backend,
          base.summary,
          certified_box=base.certified_box,
        ),
      ),
      matrix,
      rhs,
      candidate,
    ) {
    accepted = accepted + 1
  }
  // 8) None -> Some: evidence attached to a certificate issued without it
  let naive_report = @verification.verify_solution_with_credibility(
    matrix,
    rhs,
    candidate,
    inverse_approx=inverse,
    initial_box=acb_start_box(),
    interval_max_iter=50,
    tolerance=1.0e-4,
    krawczyk_backend=@verification.krawczyk_backend_naive,
  )
  let naive_base = match naive_report.certificate {
    Some(@verification.CredibilityCertificate::Acceptance(c)) => c
    _ =>
      abort("audit affine evidence: naive corpus has no acceptance certificate")
  }
  checked = checked + 1
  if @verification.verify_certificate(
      @verification.CredibilityCertificate::Acceptance(
        @verification.AcceptanceCertificate::new(
          naive_base.matrix,
          naive_base.rhs,
          naive_base.candidate,
          naive_base.inverse_approx,
          naive_base.box,
          naive_base.endpoint_error_upper,
          naive_base.threshold,
          naive_base.backend,
          naive_base.summary,
          certified_box=naive_base.certified_box,
          affine_image=evidence,
        ),
      ),
      matrix,
      rhs,
      candidate,
    ) {
    accepted = accepted + 1
  }
  (checked, accepted)
}

///|
// Reuses the 27-case fixed corpus of affine_certificate_backend_test.mbt:
// A = diag(d1, d2), d in {2, 4, 8}, x* = [1, 1], exact inverse, start box
// [0.5, 1.5]^2, tolerance 1.0e-4, offsets {0, 1.0e-6, 5.0e-6}. No RNG.
fn audit_run_affine_evidence() -> AuditAffineEvidenceSummary {
  let diagonals : Array[Float] = [2.0, 4.0, 8.0]
  let offsets : Array[Float] = [0.0, 1.0e-6, 5.0e-6]
  let mut issued : Int32 = 0
  let mut with_affine_evidence : Int32 = 0
  let mut evidence_missing : Int32 = 0
  let mut verified : Int32 = 0
  let mut affine_naive_consistent : Int32 = 0
  let mut affine_strictly_narrower : Int32 = 0
  let mut rejected : Int32 = 0
  for i = 0; i < diagonals.length(); i = i + 1 {
    for j = 0; j < diagonals.length(); j = j + 1 {
      for k = 0; k < offsets.length(); k = k + 1 {
        let d1 = diagonals[i]
        let d2 = diagonals[j]
        let offset = offsets[k]
        let matrix : Array[Array[Float]] = [[d1, 0.0], [0.0, d2]]
        let inverse : Array[Array[Float]] = [[1.0 / d1, 0.0], [0.0, 1.0 / d2]]
        let exact : Array[Float] = [1.0, 1.0]
        let rhs = acb_matvec(matrix, exact)
        let candidate : Array[Float] = [1.0 + offset, 1.0]
        let report = acb_report(d1, d2, offset)
        if report.verdict.is_rejected() {
          rejected = rejected + 1
        }
        if report.verdict.is_no_contradiction_found() {
          issued = issued + 1
          match report.certificate {
            Some(cert) => {
              if @verification.verify_certificate(cert, matrix, rhs, candidate) {
                verified = verified + 1
              }
              match cert {
                @verification.CredibilityCertificate::Acceptance(c) =>
                  match c.affine_image {
                    Some(affine) => {
                      with_affine_evidence = with_affine_evidence + 1
                      match acb_naive_image(matrix, rhs, inverse, c.box) {
                        Some(naive) => {
                          if @verification.hull_safe(affine, naive) {
                            affine_naive_consistent = affine_naive_consistent +
                              1
                          }
                          if acb_width(affine) < acb_width(naive) {
                            affine_strictly_narrower = affine_strictly_narrower +
                              1
                          }
                        }
                        None => ()
                      }
                    }
                    None => evidence_missing = evidence_missing + 1
                  }
                _ => ()
              }
            }
            None => ()
          }
        }
      }
    }
  }
  let (negative_checked, negative_accepted) = audit_run_affine_negative_controls()
  {
    issued,
    with_affine_evidence,
    evidence_missing,
    verified,
    affine_naive_consistent,
    affine_naive_mismatch: with_affine_evidence - affine_naive_consistent,
    affine_strictly_narrower,
    rejected,
    negative_checked,
    negative_accepted,
  }
}
