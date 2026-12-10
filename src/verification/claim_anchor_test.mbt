///|
// P4 claim-to-evidence anchors. The public claims are backed by the same
// runtime counters that feed the machine-generated audit table. Keeping the
// assertions here prevents a documentation edit from silently changing a
// number without a failing test.
test "claim anchors: three public properties match runtime counters" {
  let audit = audit_master_result()
  let invariants = audit.invariants
  assert_eq(invariants.cases, 480)
  assert_eq(invariants.unproven_terminal, 0)
  assert_eq(invariants.misaligned_paths, 0)
  assert_eq(invariants.malicious_box_cases, 240)
  assert_eq(invariants.malicious_box_false_kills, 0)

  let related = audit.corpus_related
  assert_eq(related.product_samples, 10000000)
  assert_eq(related.product_hits, 0)
  assert_eq(related.power_samples, 100000)
  assert_eq(related.power_hits, 0)
  assert_eq(related.fallback_active, 1779)
  assert_false(audit.b5_frozen_outside)

  let residual = audit.residual
  assert_eq(residual.checked, 145)
  assert_eq(residual.skipped_fallback_hulls, 855)
  assert_eq(residual.undercounts, 0)
  assert_eq(residual.margin_violations, 0)
  assert_eq(residual.explicit_margin_cases, 145)
  assert_eq(residual.no_numeric_margin, 0)
  let margin = audit.residual_margin
  assert_eq(margin.checked, 1000)
  assert_eq(margin.unrounded_undercounts, 513)
  assert_eq(margin.margin_violations, 0)

  let audit_rows = audit.rows
  let mut report = ""
  for row in audit_rows {
    report = report + row
  }
  assert_true(report.contains("unproven_terminal"))
  assert_true(report.contains("misaligned_paths"))
  assert_true(report.contains("product 10000000/0"))
  assert_true(report.contains("power 100000/0"))
  assert_true(report.contains("fallback_active=1779"))
  assert_true(report.contains("frozen_outside=false"))
  assert_true(report.contains("unrounded_undercounts=513"))
  assert_true(report.contains("margin_violations=0"))
  println(
    "CLAIM-ANCHOR property1 unproven_terminal=\{invariants.unproven_terminal} misaligned_paths=\{invariants.misaligned_paths} cases=\{invariants.cases}",
  )
  println(
    "CLAIM-ANCHOR property2 product=\{related.product_samples}/\{related.product_hits} power=\{related.power_samples}/\{related.power_hits} fallback_active=\{related.fallback_active} b5_frozen_outside=\{audit.b5_frozen_outside}",
  )
  println(
    "CLAIM-ANCHOR property3 b6_checked=\{residual.checked} wp3_checked=\{margin.checked} undercounts=\{residual.undercounts} margin_violations=\{residual.margin_violations} unrounded_undercounts=\{margin.unrounded_undercounts} explicit_margin_cases=\{residual.explicit_margin_cases}",
  )
}
