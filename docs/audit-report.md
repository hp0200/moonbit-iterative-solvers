# Numerical Credibility Audit

- Generator: `src/verification/audit_master_test.mbt`
- Capture command: `moon test src/verification/audit_master_test.mbt --no-parallelize`
- Audit generator commit: `5da01c3`
- Date: 2026-12-08

Every number below is emitted by the test's runtime corpus counters. The block is
pasted verbatim from stdout; the only hand-written content is this header. The
formal-proof rows are manifest lengths mirroring the `moon prove` transcript in
`docs/formal-verification-probe.md` because proving is deliberately not part of
production CI.

Reconciliation: the brief cited `34.4` for the near-band inflation cost. The
runtime mean is `34.37143` (the 34.4 figure); the runtime median of the
per-case counts is `32`. Both are printed without adjustment.

```markdown
# Machine-generated numerical credibility audit
| 审计基线 | 采集日期 | 证据 |
| --- | --- | --- |
| snapshot | 2026-12-08 | src/verification/audit_master_test.mbt；commit 短号见文档表头 |
| 类别 | 指标 | 实测 | 证据位置 |
| --- | --- | ---: | --- |
| 判定率 | 无初始盒接受（膨胀前 → 膨胀后） | 0/240 → 240/240 | inflation_verification_test.mbt / audit_master_test.mbt |
| 失败模式 | 明显档 Rejected 捕获 | 70/70 | failure_mode_test.mbt |
| 失败模式 | 近真档误杀 | 0/70 | failure_mode_test.mbt |
| 失败模式 | 中间档台账 / 违例 | 4/4 / 0 | failure_mode_test.mbt |
| 证书 | 前置下界否决 Refutation 复核 | 70/70 | failure_mode_test.mbt |
| 证书 | Newton 矛盾 Contradiction 复核 | 42/42 | contradiction_certificate_test.mbt + certificate_coverage_test.mbt |
| 证书 | 接受 Acceptance 复核 | 74/74；缺失 0 | failure_mode_test.mbt |
| 证书缺口 | κ 严格下界拒绝无证 / 点名 | 0/66；缺证 66/66 | failure_mode_test.mbt |
| 证书缺口 | κ 严格上界接受无证 / 点名 | 0/30；点名 30/30 | certificate_coverage_test.mbt |
| 伪造审计 | 接受证书字段/端点/阈值/候选篡改 | 500 例；放行 0 | certificate_test.mbt |
| 伪造审计 | 后端标签 + 膨胀元数据篡改 | 140 例；放行 0 | failure_mode_test.mbt |
| 伪造审计 | 矛盾证书盒/K/逆矩阵篡改 | 120 例；放行 0 | contradiction_certificate_test.mbt |
| 形式化 | radius | 8 goals proved | proofs/affine/src/radius |
| 形式化 | add_abs | 1 goals proved | proofs/affine/src/add_abs |
| 形式化 | add_box | 2 goals proved | proofs/affine/src/add_box |
| 形式化 | mul_abs | 2 goals proved | proofs/affine/src/mul_abs |
| 形式化 | mul_box | 2 goals proved | proofs/affine/src/mul_box |
| 形式化 | mul_direct_2sym | 2 goals proved | proofs/affine/src/mul_direct_2sym |
| 形式化 | 合计 | 17 goals proved | proofs/affine |
| 形式化 | 负对照 | 4 条 cannot prove（timeout 级） | proofs/affine/src/neg_* |
| 形式化 | lim_shared_2sym 归档 | 0/2 proved（timeout 级）；1 符号收缩重试 2/2 proved | proofs/affine/src/lim_shared_* |
| 成本 | 近真档膨胀次数（平均 / 中位） | 34.37143 / 32 | failure_mode_test.mbt |
| 松紧 | 近真档 bound/true 中位数 | 1.0021473 | failure_mode_test.mbt |
| 松紧 | 链式仿射/朴素宽度比中位数 | 0.6578946566686602 | affine_chain_test.mbt |
| 松紧 | 见证语料仿射/朴素宽度比中位数 | 0.9999964665788648 | affine_krawczyk_test.mbt |

| 中间档接受台账 | 模式 | seed | true_error | certified_upper | threshold |
| --- | --- | ---: | ---: | ---: | ---: |
| 台账 | transpose-confusion | 4 | 0.0000021489104 | 0.0000021507738 | 0.0001 |
| 台账 | transpose-confusion | 9 | 0.000002461602 | 0.0000024627668 | 0.0001 |
| 台账 | quantized-pipeline | 5 | 0.0000024648616 | 0.0000024660264 | 0.0001 |
| 台账 | quantized-pipeline | 8 | 0.0000044720946 | 0.0000044741914 | 0.0001 |
```
