# Numerical Credibility Audit

- Generator: `src/verification/audit_master_test.mbt`
- Capture command: `moon test src/verification/audit_master_test.mbt --no-parallelize`
- Audit generator commit: `b27b9e5`
- Date: 2026-12-10

Every number below is emitted by the test's runtime corpus counters. The block is
pasted verbatim from the generator's Markdown table output; the only hand-written
content is this header. The formal-proof rows are manifest lengths mirroring the
`moon prove` transcript in `docs/formal-verification-probe.md` because proving is
deliberately not part of production CI.

Reconciliation: the brief cited `34.4` for the near-band inflation cost. The
runtime mean is `34.37143` (the 34.4 figure); the runtime median of the
per-case counts is `32`. Both are printed without adjustment.

```markdown
# Machine-generated numerical credibility audit
| 审计基线 | 采集日期 | 证据 |
| --- | --- | --- |
| snapshot | 2026-12-10 | src/verification/audit_master_test.mbt；commit 短号见文档表头 |
| 类别 | 指标 | 实测 | 证据位置 |
| --- | --- | ---: | --- |
| 判定率 | 无初始盒接受（膨胀前 → 膨胀后） | 0/240 → 240/240 | inflation_verification_test.mbt / audit_master_test.mbt |
| 失败模式 | 明显档 Rejected 捕获 | 70/70 | failure_mode_test.mbt |
| 失败模式 | 近真档误杀 | 0/70 | failure_mode_test.mbt |
| 失败模式 | 中间档台账 / 违例 | 50/50 / 0 | failure_mode_test.mbt |
| 证书 | 前置下界否决 Refutation 复核 | 70/70 | failure_mode_test.mbt |
| 附注 | Newton 盒排除 witness 复核（非候选拒证） | 42/42 | contradiction_certificate_test.mbt + certificate_coverage_test.mbt |
| 证书 | 接受 Acceptance 复核 | 120/120；缺失 0 | failure_mode_test.mbt |
| 附注 | κ 严格下界（仅附注） | 终态 0/30；advice 30/30 | certificate_coverage_test.mbt / audit_master_test.mbt |
| 证书 | κ 上界附注后由膨胀接受 / 终态 κ 接受 | 30/30；终态 κ 0/30 | certificate_coverage_test.mbt |
| 判定类型门 | 无证终态 / 声明错位 | 0 / 0 | judgment_test.mbt |
| 供盒对抗 | 恶意盒 × 近真候选 / 误杀 | 240 / 0 | judgment_test.mbt |
| 伪造审计 | 接受证书字段/端点/阈值/候选篡改 | 500 例；放行 0 | certificate_test.mbt |
| 伪造审计 | 后端标签 + 膨胀元数据篡改 | 140 例；放行 0 | failure_mode_test.mbt |
| 伪造审计 | 矛盾证书盒/K/逆矩阵篡改 | 120 例；放行 0 | contradiction_certificate_test.mbt |
| 仿射有效性 | 共享符号乘积 + 幂连乘反例搜索 | product 10000000/0；power 100000/0；fallback_active 795+984；frozen_outside=false | affine_adversarial_test.mbt / rejection_regression_test.mbt |
| clip | 交集内缩已禁用，回退为 naive sound hull | safe_hull_fallback=true；fallback_active=1779；Z3 hull_safe 见形式化节；负对照 7 条 timeout 级 | affine.mbt / proofs/affine/src/hull_safe |
| 残差余量 | B6 undercounts / (1+epsilon) 已落地 | checked=145；undercounts=0；margin_violations=0；explicit_margin_cases=145；explicit=true | rejection_regression_test.mbt / affine_residual_margin_test.mbt |
| 负对照 | 反例级赋值给出 | 4/4 | negative_controls_test.mbt |
| 区间核边界 | 负/零/inf/nan/溢出 穷举 | checked=23；violations=0 | interval_test.mbt / affine_test.mbt |
| 仿射 advisory | 链式宽度回退 | raw_width_misses=6/200；max_relative_excess=4.382689724109682e-7；median_ratio=0.7103449858466834 | affine_chain_test.mbt |
| 形式化 | radius | 8 goals proved | proofs/affine/src/radius |
| 形式化 | add_abs | 1 goals proved | proofs/affine/src/add_abs |
| 形式化 | add_box | 2 goals proved | proofs/affine/src/add_box |
| 形式化 | mul_abs | 2 goals proved | proofs/affine/src/mul_abs |
| 形式化 | mul_box | 2 goals proved | proofs/affine/src/mul_box |
| 形式化 | mul_direct_2sym | 2 goals proved | proofs/affine/src/mul_direct_2sym |
| 形式化 | hull_safe | 2 goals proved | proofs/affine/src/hull_safe |
| 形式化 | residual_margin | 2 goals proved | proofs/affine/src/residual_margin |
| 形式化 | 合计 | 21 goals proved | proofs/affine |
| 形式化 | 负对照 | 7 条 cannot prove（timeout 级） | proofs/affine/src/neg_* |
| 形式化 | lim_shared_2sym 归档 | 0/2 proved（timeout 级）；1 符号收缩重试 2/2 proved | proofs/affine/src/lim_shared_* |
| 成本 | 近真档膨胀次数（平均 / 中位） | 34.37143 / 32 | failure_mode_test.mbt |
| 松紧 | 近真档 bound/true 中位数 | 1.0034926 | failure_mode_test.mbt |
| 松紧 | 链式仿射/朴素宽度比中位数 | 0.7103449858466834 | affine_chain_test.mbt |
| 松紧 | 见证语料仿射/朴素宽度比中位数 | 0.999996643360193 | affine_krawczyk_test.mbt |

| 中间档接受台账 | 模式 | seed | true_error | certified_upper | threshold |
| --- | --- | ---: | ---: | ---: | ---: |
| 台账 | sign-flip | 0 | 0.00004 | 0.000040000803 | 0.0001 |
| 台账 | sign-flip | 1 | 0.00004 | 0.00004000094 | 0.0001 |
| 台账 | sign-flip | 2 | 0.00004 | 0.000040000763 | 0.0001 |
| 台账 | sign-flip | 3 | 0.00004 | 0.00004000077 | 0.0001 |
| 台账 | sign-flip | 4 | 0.00004 | 0.00004000123 | 0.0001 |
| 台账 | sign-flip | 5 | 0.00004 | 0.000040000847 | 0.0001 |
| 台账 | sign-flip | 6 | 0.00004 | 0.000040001065 | 0.0001 |
| 台账 | sign-flip | 7 | 0.00004 | 0.00004000068 | 0.0001 |
| 台账 | sign-flip | 8 | 0.00004 | 0.000040000905 | 0.0001 |
| 台账 | sign-flip | 9 | 0.00004 | 0.00004000095 | 0.0001 |
| 台账 | transpose-confusion | 0 | 0.000026082736 | 0.000026084139 | 0.0001 |
| 台账 | transpose-confusion | 1 | 0.000009849318 | 0.000009850951 | 0.0001 |
| 台账 | transpose-confusion | 2 | 0.000013790675 | 0.000013792308 | 0.0001 |
| 台账 | transpose-confusion | 3 | 0.000007931725 | 0.000007933241 | 0.0001 |
| 台账 | transpose-confusion | 4 | 0.0000021489104 | 0.0000021507738 | 0.0001 |
| 台账 | transpose-confusion | 5 | 0.000026006834 | 0.000026008236 | 0.0001 |
| 台账 | transpose-confusion | 6 | 0.000009547803 | 0.000009549668 | 0.0001 |
| 台账 | transpose-confusion | 7 | 0.000014190911 | 0.000014192195 | 0.0001 |
| 台账 | transpose-confusion | 8 | 0.000008284696 | 0.000008286329 | 0.0001 |
| 台账 | transpose-confusion | 9 | 0.000002461602 | 0.0000024627668 | 0.0001 |
| 台账 | significant-digit-truncation | 0 | 0.000045799883 | 0.00004580129 | 0.0001 |
| 台账 | significant-digit-truncation | 1 | 0.000045799883 | 0.000045801524 | 0.0001 |
| 台账 | significant-digit-truncation | 2 | 0.000045799883 | 0.00004580129 | 0.0001 |
| 台账 | significant-digit-truncation | 3 | 0.000045799883 | 0.00004580129 | 0.0001 |
| 台账 | significant-digit-truncation | 4 | 0.000045799883 | 0.00004580199 | 0.0001 |
| 台账 | significant-digit-truncation | 5 | 0.000045799883 | 0.000045801524 | 0.0001 |
| 台账 | significant-digit-truncation | 6 | 0.000045799883 | 0.000045801524 | 0.0001 |
| 台账 | significant-digit-truncation | 7 | 0.000045799883 | 0.00004580129 | 0.0001 |
| 台账 | significant-digit-truncation | 8 | 0.000045799883 | 0.00004580129 | 0.0001 |
| 台账 | significant-digit-truncation | 9 | 0.000045799883 | 0.000045801757 | 0.0001 |
| 台账 | fake-convergence | 0 | 0.000010000076 | 0.000010001476 | 0.0001 |
| 台账 | fake-convergence | 1 | 0.000010000076 | 0.000010001476 | 0.0001 |
| 台账 | fake-convergence | 2 | 0.000010000076 | 0.000010001243 | 0.0001 |
| 台账 | fake-convergence | 3 | 0.000010000076 | 0.0000100019415 | 0.0001 |
| 台账 | fake-convergence | 4 | 0.000010000076 | 0.000010001476 | 0.0001 |
| 台账 | fake-convergence | 5 | 0.000010000076 | 0.000010001709 | 0.0001 |
| 台账 | fake-convergence | 6 | 0.000010000076 | 0.000010001709 | 0.0001 |
| 台账 | fake-convergence | 7 | 0.000010000076 | 0.000010001709 | 0.0001 |
| 台账 | fake-convergence | 8 | 0.000010000076 | 0.000010001243 | 0.0001 |
| 台账 | fake-convergence | 9 | 0.000010000076 | 0.000010001709 | 0.0001 |
| 台账 | quantized-pipeline | 0 | 0.000005852664 | 0.000005854295 | 0.0001 |
| 台账 | quantized-pipeline | 1 | 0.0000042307656 | 0.0000042326296 | 0.0001 |
| 台账 | quantized-pipeline | 2 | 0.000003710622 | 0.0000037124853 | 0.0001 |
| 台账 | quantized-pipeline | 3 | 0.000005021924 | 0.0000050235553 | 0.0001 |
| 台账 | quantized-pipeline | 4 | 0.000006381655 | 0.000006383519 | 0.0001 |
| 台账 | quantized-pipeline | 5 | 0.0000024648616 | 0.0000024660264 | 0.0001 |
| 台账 | quantized-pipeline | 6 | 0.0000065878266 | 0.0000065893414 | 0.0001 |
| 台账 | quantized-pipeline | 7 | 0.000004896079 | 0.0000048974775 | 0.0001 |
| 台账 | quantized-pipeline | 8 | 0.0000044720946 | 0.0000044741914 | 0.0001 |
| 台账 | quantized-pipeline | 9 | 0.0000064492924 | 0.0000064513893 | 0.0001 |
```
