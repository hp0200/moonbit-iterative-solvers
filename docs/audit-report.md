# Numerical Credibility Audit

- Generator: `src/verification/audit_master_test.mbt`
- Generator commit: `e97cab0`
- Capture command: `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`
- Date: 2026-12-10
- Toolchain: MoonBit `0.10.19+bee578715`（CI 同款）

本文件是机器生成审计表的人工粘贴版。除本节、表头与末尾“复现附录”外，正文
```markdown 代码块逐字来自生成器标准输出；所有数字都是测试运行时计数器变量，
没有手填常量。生成器连续两次运行的每一行相等（测试
`audit table rows carry replay commands and are idempotent` 断言
`AUDIT-TABLE idempotent_rows=100` 并逐行比较）。

## 口径声明

本节定义表内术语。第三方不需要读实现，只需按本节和“复现附录”的命令重跑。

### 三态判定谓词

设 `tol` 为调用方容差。对候选 `x̂`：

- `Rejected`：区间残差下界证书重放成功且 `d̲ > tol`。
- `Accepted`（适配层写作 `NoContradictionFound`）：候选端点包围证书重放成功且
  `U_enclosure(x̂) ≤ tol`。
- `NotVerifiable`：上述两个终态都不成立；包括证书不可用、输入无效、advisory-only
  路径、κ 下界链证书尚未实现或 κ 上界证据未通过 naive 重放的路径。

在 `judge` 类型层，`Rejected` 与 `Accepted` 都只能是 `Proven(Proof)`；
`NotVerifiable` 永不携带证书。没有“无证书的终态”。

### 证书与界

- `tol` / `threshold` / `epsilon`：判定容差。失败模式 7 模式 × 3 带用 `1e-4`；
  无初始盒膨胀 240 例用 `1e-5`；`judge` 不变量 480 例的近真/远候选用 `1e-5`，
  恶意供盒 240 例用 `1e-2`；中间档台账显式列 `0.0001`。
- `d̲`（区间残差下界）：`d̲ = next_down(r_lower / norm_upper_inf(A))`。
  `r_lower = next_down(max_i lower_bound(|b_i - (A x̂)_i|))`，其中每个分量残差由
  `interval.mbt` 的区间乘加折叠得到；`0 ∈ [l,u]` 时该分量下界为 0，否则为
  `min(|l|,|u|)`。`norm_upper_inf(A)` 是行绝对值和上界，累加全程 `next_up`。
  它支撑证书链
  `‖x̂−x*‖∞ ≥ ‖b−A x̂‖∞/‖A‖∞ ≥ r_lower/norm_upper ≥ d̲`。
- `U_enclosure(x̂)`（候选端点包围上界）：
  `U_enclosure(x̂) = next_up(rad(B) + d(x̂,B))`，`B` 为认证盒；
  `rad(B)` 是盒半径，`d(x̂,B) = max_j max(0, x̂_j−upper_j, lower_j−x̂_j)`
  逐分量向外舍入后取最大。语义是 `‖x̂−x*‖∞ ≤ U_enclosure(x̂)`。
- `γ_n`：`γ_n = n·u/(1−n·u)`，`u = 2^-24`（Float32 单位舍入误差），`n` 由求和
  项数推导。残差吸收显式乘 `next_up(1+γ_n)`；它不是手调常数。
- `next_up` / `next_down`：相邻可表示 Float，分别向 `+∞` / `−∞` 取一步。向外舍入
  的上下界分别用它们收口。溢出、NaN、空区间、非有限端点一律失败关闭为
  `Err(InvalidInterval)` 或 `NotVerifiable`，不得静默吞掉。
- `advisory-only`：只作附注，不产生终态、不签发候选级证书。affine 后端、κ 严格
  下界、调用方盒矛盾均为 advisory-only。**κ 上界已带证 / κ 下界仍 advisory-only**：
  κ 上界以 `KBoundEnclosure` 证据嵌入既有 naive 接受证书并交叉核验；证明链固定 naive 重放。
- `naive sound hull`：当仿射乘积结果未包含于 naive 区间乘积时，回退到 naive 区间
  乘积。它是已证超集，只能放宽，不能向内裁掉真值。旧的交集内缩 clip 已禁用。
- `fallback_active`：按运算次数计数的回退激活数；每次 product/power 运算命中
  `naive sound hull` 回退加 1，不是样本数。`1779 = product 795 + power 984`。
- `raw_width_misses`：链式语料中，回退前原始仿射宽度严格大于 naive 宽度的链数；
  `6/200` 表示 200 条链中 6 条。回退后最终包围仍 sound；这是 advisory/紧致度
  指标，不是 soundness 失败。
- `max_relative_excess`：在 `raw_width_misses` 上最大的
  `(raw_affine_width − naive_width)/naive_width`；`4.382689724109682e-7`。
- `median_ratio`：逐例仿射宽度/朴素宽度的中位数；链式 `0.7103449858466834`，
  见证 `0.999996643360193`。`<1` 表示中位更紧；`>1` 的个别例由
  `raw_width_misses` 单独报告。
- `unrounded_undercounts`：独立 WP-3 1000 例语料中
  `Float::from_double(exact_residual) < exact_residual` 的例数；`513`。它证明
  “直接转 Float 会低估”，所以必须显式乘 `(1+γ_n)` 再 `next_up`。
  `undercounts=0` 是加上余量后的 B6 结果；`margin_violations=0` 是
  `absorbed ≥ exact×(1+γ_n)` 的违例数。
- `explicit_margin_cases`：余量因子 `>1` 的检查例数。B6 在 1000 例请求中跳过
  855 个 fallback hull，检查 145 例；独立 WP-3 语料检查 1000 例。
- `unproven_terminal`：终态 `Proven` 但证书复核失败的例数；必须为 0。
- `misaligned_paths`：终态证书声明与结论语义不一致的例数；必须为 0。
- `恶意供盒`：调用方提供的 `initial_box` 包含候选但不含真解。盒矛盾只作 advice，
  不构成候选拒绝；`误杀=0` 表示没有近真候选因盒被 `Rejected`。
- 证书类型：拒绝=`RefutationCertificate`；接受=`EnclosureCertificate`（可嵌入 `KBoundEnclosure` 证据）；
  盒矛盾=`BoxExclusionWitness`（非候选拒证）。`NotVerifiable`/advice 路径
  `certificate=None`，并在 reason 中点名路径。

### 阴性对照与“命中”

- `赋值级`：负对照给出具体输入赋值、被攻击不变量为假的实际数值、修复路径为真的
  实际数值；第三方可重放。WP-4 四类为 `4/4`；P2 的 7 条 proof 负对照
  （`bad_radius`、`bad_add_radius`、`bad_add_box`、`bad_mul_box`、
  `bad_hull_radius`、`bad_residual_margin`、`bad_clip_shrink`）已升级为
  赋值级 `7/7`。
- `timeout 级`：Z3/Why3 只报 `cannot prove` / `timeout`，不给出具体反例赋值；
  保留为形式化 probe 证据，不作为赋值级负对照。
- `命中` / `outside=true`：采样真值严格落在包围外，即
  `truth < lower || truth > upper`。`outside=false` 表示所有采样真值都在包围内。
  B5 冻结夹具的 `outside=false` 表示历史反例已被当前实现包围；夹具永久保留，
  不删除。

### 数字口径

本表数字为 2026-12-10 的一次确定性运行输出，生成命令与种子随附。连续两次运行
表逐行一致（`AUDIT-TABLE idempotent_rows=100`）。若表与测试输出冲突，以测试输出
为准并改表，不改测试期望。

## 机器生成表

```markdown
# Machine-generated numerical credibility audit
| 审计基线 | snapshot | 2026-12-10 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'` | src/verification/audit_master_test.mbt |
| 类别 | 指标 | 实测 | 生成命令/种子 | 证据位置 |
| --- | --- | ---: | --- | --- |
| 判定率 | 无初始盒接受（膨胀前 → 膨胀后） | 0/240 → 240/240 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`；seed=20261208 | inflation_verification_test.mbt / audit_master_test.mbt |
| 失败模式 | 明显档 Rejected 捕获 | 70/70 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`；seeds 0..9 per mode/band | failure_mode_test.mbt |
| 失败模式 | 近真档误杀 | 0/70 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`；seeds 0..9 per mode/band | failure_mode_test.mbt |
| 失败模式 | 中间档台账 / 违例 | 50/50 / 0 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`；seeds 0..9 per mode/band | failure_mode_test.mbt |
| 证书 | 前置下界否决 Refutation 复核 | 70/70 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`；seeds 0..9 per mode/band | failure_mode_test.mbt |
| 附注 | Newton 盒排除 witness 复核（非候选拒证） | 42/42 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`；固定构造审计（无 RNG 种子） | contradiction_certificate_test.mbt + certificate_coverage_test.mbt |
| 证书 | 接受 Acceptance 复核 | 120/120；缺失 0 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`；seeds 0..9 per mode/band | failure_mode_test.mbt |
| 附注 | κ 严格下界（advisory-only，拒绝路径=0） | 终态 0/30；advice 30/30；certificate=None 30/30 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`；固定构造审计（无 RNG 种子） | certificate_coverage_test.mbt / audit_master_test.mbt |
| 证书 | κ 上界带证接受（KBoundEnclosure） | 接受证书 30/30；κ-bound 30/30；naive 一致 30/30；以 naive 为准降级 0 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`；固定构造审计（无 RNG 种子） | certificate_coverage_test.mbt / audit_master_test.mbt |
| κ 边界穷举 | κ̄=0/有限/±inf/nan；Neumann 不收敛；逆算子奇异；溢出 | checked=8；violations=0 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'` 或 `moon test src/verification/kappa_boundary_test.mbt --no-parallelize --filter 'WP-I kappa boundary*'` | kappa_boundary_test.mbt |
| κ 负对照 | 反例级赋值给出 | 4/4（乘积溢出/贴边、Neumann 不收敛、逆算子奇异、κ 下界误用） | `moon test src/verification/kappa_boundary_test.mbt --no-parallelize --filter 'WP-I kappa negative*'` | kappa_boundary_test.mbt |
| 语料族 | κ 奇异/不收敛 | samples=240；invalid=160；invalid_certificates=0；unsafe_accepts=0 | `moon test src/verification/corpus_registry_test.mbt --no-parallelize --filter 'RA corpus registry*'`；seed=2026121002；nightly=`moon test src/verification/corpus_registry_test.mbt --include-skipped --no-parallelize --filter 'Nightly*'` | corpus_registry_test.mbt / .github/workflows/nightly.yml |
| 语料族 | κ 奇异/不收敛首例赋值 | seed=2026121002 index=0 mode=1 A=[[1,0];[0,1]] b=[1,2] x_hat=[1.0001,2] inverse=[[0,0];[0,0]] invalid=true | `moon test src/verification/corpus_registry_test.mbt --no-parallelize --filter 'RA corpus registry*'`；seed=2026121002 | corpus_registry_test.mbt |
| 无证终态 | unproven_terminal | 0/480 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`；judgment 480 例固定语料（无 RNG 种子） | judgment_test.mbt |
| 证书-结论错位 | misaligned_paths | 0/480 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`；judgment 480 例固定语料（无 RNG 种子） | judgment_test.mbt |
| 恶意供盒 × 近真候选 | malicious_box | 240 / 误杀 0 | `moon test src/verification/corpus_registry_test.mbt --no-parallelize --filter 'RA corpus registry*'`；seed=2026121001 | corpus_registry_test.mbt / judgment_test.mbt |
| 语料族 | 调用方对抗 | cases=240；false_kills=0；replayable_assignments=240 | `moon test src/verification/corpus_registry_test.mbt --no-parallelize --filter 'RA corpus registry*'`；seed=2026121001；nightly=`moon test src/verification/corpus_registry_test.mbt --include-skipped --no-parallelize --filter 'Nightly*'` | corpus_registry_test.mbt / .github/workflows/nightly.yml |
| 语料族 | 相关符号 | product 10000000/0；power 100000/0；fallback_active 795+984=1779 | `moon test src/verification/corpus_registry_test.mbt --no-parallelize --filter 'RA corpus registry*'`；product seed=2026120905；power seed=2026121001；nightly=`moon test src/verification/corpus_registry_test.mbt --include-skipped --no-parallelize --filter 'Nightly*'` | corpus_registry_test.mbt / .github/workflows/nightly.yml |
| 语料族 | 调用方对抗首例赋值 | seed=2026121001 index=0 shift=0.001 hole=0 gap=0.75 width=2 A=[[1,0],[0,3]] b=[0.5,6] x_hat=[0.501,2.001] box=[[0.50075,0.50225],[1.998,2.002]] | `moon test src/verification/corpus_registry_test.mbt --no-parallelize --filter 'RA corpus registry*'`；seed=2026121001 | corpus_registry_test.mbt |
| 语料族 | 相关符号回退见证 | fallback_applied=true left_center=-1.9917582 left_coeffs=[-1.9608669] right_center=2.4172008 right_coeffs=[2.1324787] epsilon=-1 truth=-0.00879543527744886 interval=[-17.983189,-0.008792876] envelope_deviation=0 | `moon test src/verification/corpus_registry_test.mbt --no-parallelize --filter 'RA corpus registry*'`；product seed=2026120905 | corpus_registry_test.mbt |
| 伪造审计 | 接受证书字段/端点/阈值/候选篡改 | 500 例；放行 0 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`；固定伪造语料（无 RNG 种子） | certificate_test.mbt |
| 伪造审计 | 后端标签 + 膨胀元数据篡改 | 140 例；放行 0 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`；seeds 0..9 per mode/band | failure_mode_test.mbt |
| 伪造审计 | 矛盾证书盒/K/逆矩阵篡改 | 120 例；放行 0 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`；固定构造审计（无 RNG 种子） | contradiction_certificate_test.mbt |
| 仿射有效性 | product / power 命中 | product 10000000/0；power 100000/0；structures 1000/200 | `moon test src/verification/affine_adversarial_test.mbt --no-parallelize --filter 'AA *'`；product seed=2026120905；power seed=2026121001 | affine_adversarial_test.mbt / corpus_registry_test.mbt |
| clip 退化 | safe_hull_fallback；fallback_active；链宽回退 | safe_hull_fallback=true；fallback_active=1779（product 795 + power 984）；raw_width_misses=6/200；max_relative_excess=4.382689724109682e-7；median_ratio=0.7103449858466834 | `moon test src/verification/corpus_registry_test.mbt --no-parallelize --filter 'RA corpus registry*'`；product seed=2026120905；power seed=2026121001；chain=`moon test src/verification/affine_chain_test.mbt --no-parallelize --filter 'affine chains*'` | affine.mbt / corpus_registry_test.mbt / affine_chain_test.mbt |
| 残差余量 | undercounts；margin_violations；explicit_margin_cases；unrounded_undercounts；explicit | undercounts=0；margin_violations=0；explicit_margin_cases=145；unrounded_undercounts=513；explicit=true；checked=145；skipped_fallback_hulls=855；independent_checked=1000 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`；B6 seed=2026120907；WP-3 seed=2026121101 | rejection_regression_test.mbt / affine_residual_margin_test.mbt |
| 负对照 | 反例级赋值给出 | 4/4；clip 负对照 7/7（赋值级） | `moon test src/verification/negative_controls_test.mbt --no-parallelize --filter 'NC*'`；seed=2026120907 | negative_controls_test.mbt |
| 区间核边界 | 负/零/inf/nan/溢出 穷举 | checked=23；violations=0 | `moon test src/verification/interval_test.mbt --no-parallelize --filter 'interval boundary probe*'` | interval_test.mbt / affine_test.mbt |
| B5 旧命中回归 | frozen_outside=false | outside=false；permanent_fixture=true；seed=2026128713 sample=14695 | `moon test src/verification/rejection_regression_test.mbt --no-parallelize --filter 'B5*'`；seed=2026128713 | rejection_regression_test.mbt |
| 仿射 advisory | 链式宽度回退 | raw_width_misses=6/200；max_relative_excess=4.382689724109682e-7；median_ratio=0.7103449858466834 | `moon test src/verification/affine_chain_test.mbt --no-parallelize --filter 'affine chains*'`；seed=20261210 | affine_chain_test.mbt |
| 形式化 | radius | 8 goals proved | cd proofs/affine && moon prove src/radius --why3-config why3.conf（probe 命令；不进生产 CI） | proofs/affine/src/radius |
| 形式化 | add_abs | 1 goals proved | cd proofs/affine && moon prove src/add_abs --why3-config why3.conf（probe 命令；不进生产 CI） | proofs/affine/src/add_abs |
| 形式化 | add_box | 2 goals proved | cd proofs/affine && moon prove src/add_box --why3-config why3.conf（probe 命令；不进生产 CI） | proofs/affine/src/add_box |
| 形式化 | mul_abs | 2 goals proved | cd proofs/affine && moon prove src/mul_abs --why3-config why3.conf（probe 命令；不进生产 CI） | proofs/affine/src/mul_abs |
| 形式化 | mul_box | 2 goals proved | cd proofs/affine && moon prove src/mul_box --why3-config why3.conf（probe 命令；不进生产 CI） | proofs/affine/src/mul_box |
| 形式化 | mul_direct_2sym | 2 goals proved | cd proofs/affine && moon prove src/mul_direct_2sym --why3-config why3.conf（probe 命令；不进生产 CI） | proofs/affine/src/mul_direct_2sym |
| 形式化 | hull_safe | 2 goals proved | cd proofs/affine && moon prove src/hull_safe --why3-config why3.conf（probe 命令；不进生产 CI） | proofs/affine/src/hull_safe |
| 形式化 | residual_margin | 2 goals proved | cd proofs/affine && moon prove src/residual_margin --why3-config why3.conf（probe 命令；不进生产 CI） | proofs/affine/src/residual_margin |
| 形式化 | 合计 | 21 goals proved | cd proofs/affine && 逐包执行 8 条 moon prove src/<package> --why3-config why3.conf（probe 命令；不进生产 CI；合计=上方各包 goals 之和） | proofs/affine |
| 形式化 | 负对照 | 7 条 cannot prove（timeout 级）；赋值级重放 7/7 | cd proofs/affine && 逐包执行 moon prove src/neg_* --why3-config why3.conf（probe 命令；不进生产 CI）；赋值级重放=`moon test src/verification/negative_controls_test.mbt --no-parallelize --filter 'NC*'` | proofs/affine/src/neg_* / negative_controls_test.mbt |
| 形式化 | lim_shared_2sym 归档 | 0/2 proved（timeout 级）；1 符号收缩重试 2/2 proved | cd proofs/affine && moon prove src/lim_shared_2sym --why3-config why3.conf；moon prove src/lim_shared_1sym --why3-config why3.conf（probe 命令；不进生产 CI） | proofs/affine/src/lim_shared_* |
| 成本 | 近真档膨胀次数（平均 / 中位） | 34.37143 / 32 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`；seeds 0..9 per mode/band | failure_mode_test.mbt |
| 松紧 | 近真档 bound/true 中位数 | 1.0034926 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`；seeds 0..9 per mode/band | failure_mode_test.mbt |
| 松紧 | 链式仿射/朴素宽度比中位数 | 0.7103449858466834 | `moon test src/verification/affine_chain_test.mbt --no-parallelize --filter 'affine chains*'`；seed=20261210 | affine_chain_test.mbt |
| 松紧 | 见证语料仿射/朴素宽度比中位数 | 0.999996643360193 | `moon test src/verification/affine_krawczyk_test.mbt --no-parallelize --filter 'affine krawczyk*'`；10 个固定夹具（无 RNG 种子） | affine_krawczyk_test.mbt |
| 中间档台账 | band3_ledger | 50/50 | `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'`；seeds 0..9 per mode/band | failure_mode_test.mbt |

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

## P2 移交量落账

P2 移交的 clip 退化（`fallback_active`、`raw_width_misses`、
`max_relative_excess`、`median_ratio`）、残差余量（`undercounts`、
`margin_violations`、`explicit_margin_cases`、`unrounded_undercounts`）与
B5 旧命中（`frozen_outside`）全部由上表对应行承载；本文件不另设手填数字副本。
核对方法：重跑下表的生成命令，逐行比较。

## 复现附录

以下命令与种子用于一次性复核。所有命令都在仓库根目录执行，除非显式写了 `cd`。
MoonBit 版本为 `0.10.19+bee578715`；先运行 `moon update`。

### A. 审计总表

```bash
moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'
```

确定性断言：连续两次运行的行逐行相等；测试输出
`AUDIT-TABLE idempotent_rows=100`。

### B. 语料三族（固定种子 CI 锚点）

```bash
moon test src/verification/corpus_registry_test.mbt --no-parallelize --filter 'RA corpus registry*'
```

种子：

- `caller-adversarial`：`2026121001`，240 例。
- `related-symbols` product：`2026120905`，1000 structures × 10000 samples。
- `related-symbols` power：`2026121001`，200 structures × 100 samples × 最多 5 次幂。
- `kappa-singular`：`2026121002`，240 例；其中 160 例为 `||I-A R|| >= 1`。

锚点原文：

```text
CORPUS caller seed=2026121001 cases=240 false_kills=0 assignments=240
CORPUS related product=10000000/0 power=100000/0 fallback=1779
CORPUS kappa seed=2026121002 samples=240 invalid=160 invalid_certificates=0 unsafe_accepts=0 assignments=240
```

Nightly 全量入口（不在生产 CI 内定时执行）：

```bash
moon test src/verification/corpus_registry_test.mbt --include-skipped --no-parallelize --filter 'Nightly*'
```

### C. 失败模式、证书与不变量

```bash
moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'
moon test src/verification/judgment_test.mbt --no-parallelize --filter 'judge terminal*'
```

失败模式 7 模式 × 3 带的种子为每个模式/带 `0..9`；`judge` 不变量 480 例使用固定
语料，无 RNG 种子。锚点原文：

```text
judgment-invariants|cases=480|refutations=120|enclosures=120|advices=240|unproven_terminal=0|misaligned_paths=0|malicious_box_cases=240|malicious_box_false_kills=0
```

### D. 仿射、clip、残差

```bash
moon test src/verification/affine_adversarial_test.mbt --no-parallelize --filter 'AA *'
moon test src/verification/affine_chain_test.mbt --no-parallelize --filter 'affine chains*'
moon test src/verification/affine_krawczyk_test.mbt --no-parallelize --filter 'affine krawczyk*'
moon test src/verification/rejection_regression_test.mbt --no-parallelize --filter 'B5*'
moon test src/verification/rejection_regression_test.mbt --no-parallelize --filter 'B6*'
moon test src/verification/affine_residual_margin_test.mbt --no-parallelize
moon test src/verification/negative_controls_test.mbt --no-parallelize --filter 'NC*'
moon test src/verification/interval_test.mbt --no-parallelize --filter 'interval boundary probe*'
```

种子：AA product `2026120905`、AA power `2026121001`、chain `20261210`、
B5 冻结夹具 `2026128713`、B6 `2026120907`、WP-3 `2026121101`。
锚点原文：

```text
AA product samples=10000000 hits=0 structures=1000 fallback_detected=795
AA power samples=100000 hits=0 structures=200 fallback_detected=984
chain width: chains=200 violations=0 raw_width_misses=6 max_relative_excess=4.382689724109682e-7 median_ratio=0.7103449858466834
B5 frozen counterexample seed=2026128713 sample=14695 epsilon=-1 left_center=-1.9917582 right_center=2.4172008 left_coeffs=[-1.9608669] right_coeffs=[2.1324787] truth=-0.00879543527744886 interval=[-17.983189,-0.008792876] outside=false
B6 checked=145 skipped_fallback_hulls=855 undercounts=0 undercount_ratio=0 margin_violations=0 explicit_margin_cases=145 no_numeric_margin=0
ARM corpus checked=1000 unrounded_undercounts=513 margin_violations=0
NC counterexample-level replayable=4/4
NC-PROOF counterexample-level replayable=7/7
IB boundary checked=23 violations=0
```

### E. 形式化（probe，非生产 CI）

形式化行是 `moon prove` transcript 的镜像，不进生产 CI；需要 Z3 5.5.0 和
`proofs/affine/why3.conf`。单包命令：

```bash
cd proofs/affine
moon prove src/radius --why3-config why3.conf
moon prove src/add_abs --why3-config why3.conf
moon prove src/add_box --why3-config why3.conf
moon prove src/mul_abs --why3-config why3.conf
moon prove src/mul_box --why3-config why3.conf
moon prove src/mul_direct_2sym --why3-config why3.conf
moon prove src/hull_safe --why3-config why3.conf
moon prove src/residual_margin --why3-config why3.conf
```

负对照（必须 cannot prove / timeout）与 `lim_shared_*` 归档命令：

```bash
cd proofs/affine
moon prove src/neg_radius --why3-config why3.conf
moon prove src/neg_add_radius --why3-config why3.conf
moon prove src/neg_add_box --why3-config why3.conf
moon prove src/neg_mul_box --why3-config why3.conf
moon prove src/neg_hull_radius --why3-config why3.conf
moon prove src/neg_residual_margin --why3-config why3.conf
moon prove src/neg_clip_shrink --why3-config why3.conf
moon prove src/lim_shared_2sym --why3-config why3.conf
moon prove src/lim_shared_1sym --why3-config why3.conf
```

负对照与 `lim_shared_*` 的原文、超时归档与模型边界见
`docs/formal-verification-probe.md`。证明对象是无舍入、有界维度整数骨架；
生产 Float/IEEE-754 实现（含 `next_up`/`next_down`）不在证明范围内，由本表的
采样、链式语料、负对照与审计计数覆盖。

### F. 已知边界

- 溢出、NaN、空区间、非有限端点一律失败关闭；不静默传播。
- affine 后端 advisory-only；与 naive 不一致时以 naive 重放为准。
- κ 严格下界仍为 `certificate=None` + advice，拒绝路径恒为 0；κ 严格上界现签发
  `KBoundEnclosure` 证据，但该证据嵌在既有接受证书内，并须通过 naive 接受重放；
  κ 下界的独立链证书仍是后续工作。
- 形式化证明对象是整数骨架，不是生产 Float 实现；模型与实现的对应关系仍是后续
  工作。
- Z3 负对照为 timeout 级；7 条 proof 负对照已另有赋值级重放，但 Z3 本身仍可能
  timeout。
- 共享噪声二维 `lim_shared_2sym` 仍超时归档；一符号收缩重试通过。

### G. 口径自检

```bash
rg -n 'd̲|γ_n|next_up|advisory-only|naive sound hull|fallback_active|unrounded_undercounts|赋值级|timeout 级|命中' docs/audit-report.md
rg -n '\| 类别 \| 指标 \| 实测 \| 生成命令/种子 \| 证据位置 \|' docs/audit-report.md
```

第一条命令要求每个术语至少命中一次；第二条要求 5 列表头命中一次。
