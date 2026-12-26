# 数值可信度审计报告

- Date: 2026-12-15
- Toolchain: 0.1.20261207（moon/moonrun 同版本）
- 数据来源：`audit/snapshots/snapshot-2026-12-15.txt`（137 行，末尾 `Total tests: 1, passed: 1, failed: 0.`）
- 生成器：`src/verification/audit_master_test.mbt`（幂等：连续两次运行逐行一致）

> 本文件是机器审计表的人工抄录版。每个数字都能在下表「快照行」列标出的位置原样找到；抄不到的条目已删除，不做补写。

## 1. 口径声明

| 术语 | 定义 |
| --- | --- |
| `Rejected` | 区间残差下界证书重放成功，且误差下界 `d̲ > 容差` |
| `Accepted` | 候选端点包围证书重放成功，且包围上界 `U_enclosure(x̂) ≤ 容差` |
| `NotVerifiable` | `Rejected` 与 `Accepted` 两个终态都不成立 |
| 关键不变量 | `Rejected`/`Accepted` 必须携带 `Proven(Proof)`；`NotVerifiable` 永不携带证书 |
| `d̲` | 区间残差下界，支撑 `‖x̂−x*‖∞ ≥ d̲` |
| `U_enclosure(x̂)` | 候选端点包围上界，语义为 `‖x̂−x*‖∞ ≤ U_enclosure` |
| `γ_n` | `n·u/(1−n·u)`，`u` 为 Float32 单位舍入误差 `2⁻²⁴` |
| `next_up` / `next_down` | 向 ±∞ 方向的相邻可表示浮点数；溢出或 NaN 一律失败关闭 |
| 默认后端 | `Affine`；结果仍受 naive sound hull 回退与 naive 重放权威约束，两者不一致时以 naive 为准 |
| κ 严格下界 | 拒绝侧不签发终态证书（只进 advice）；接受侧仅以 KappaLowerCertificate 附证（AcceptanceCertificate.kappa_lower） |
| 阴性对照分级 | 赋值级（给出具体反例赋值）／timeout 级（Z3/Why3 只报 cannot prove 或 timeout） |

## 2. 口径变更

### 2026-12-10 → 2026-12-12

`default_krawczyk_backend` 由 `Naive` 改为 `Affine`。上一版文档中「仿射为 advisory-only、不进入判决链」的表述随之作废：仿射现在默认参与判决，但仍受两条硬约束——(a) 只有在 `hull_safe` 通过（仿射包围不越出 naive sound hull）时才采用；(b) 证书重放固定为 naive，仿射判定与 naive 重放不一致时以 naive 为准。因此「默认仿射」不等于「仿射说了算」。

同时，`hull_safe` 作为独立证明包纳入形式化验证（见 §4），使「仿射不得裁真」由测试断言上升为可证明命题。

### 2026-12-12 → 2026-12-15

审计新增接受侧 κ 下界附证行（`KappaLowerCertificate`，30/30 重放一致、缺失 0）与仿射带证对账行（形态 B，`AcceptanceCertificate.affine_image`，复核器只做 `hull_safe` 的 O(n) 对账：签发 27/27；附证 27/27；缺失 0；重放 27/27；naive 一致 27/27；收紧 27/27；拒绝 0；负对照 9/9 拒）；旧「κ 严格下界（advisory-only，拒绝路径=0）」标题更新为「κ 严格下界（拒绝侧无证书；接受侧仅附证）」。新快照第 44、45 行各插入一行，其后行号整体后移，本版共 137 行，已按 `audit/snapshots/snapshot-2026-12-15.txt` 同步全部锚点。

## 3. 机器生成审计表

### 板块 1 判定率与失败模式

| 指标 | 实测 | 快照行 |
| --- | --- | ---: |
| 无初始盒接受（膨胀前 → 膨胀后） | 0/240 → 240/240 | 35 |
| 明显档 Rejected 捕获 | 70/70（7 种失败模式 × 10 seed） | 36 |
| 近真档误杀 | 0/70 | 37 |
| 中间档台账 / 违例 | 50/50 / 0 | 38 |

按档位汇总（`failure-mode-band`）：`band=obvious` total=70、rejected=70；`band=near` total=70、accepted=70、avg_inflation=34.37143、bound_ratio_median=1.0034926；`band=middle` total=70、accepted=50、notver=20、avg_inflation=99.6（快照行 22–24，成本与松紧行 78–79）。

### 板块 2 证书完整性

| 指标 | 实测 | 快照行 |
| --- | --- | ---: |
| 拒绝证书（Refutation）复核 | 70/70 | 39 |
| 接受证书（Acceptance）复核 | 120/120；缺失 0 | 41 |
| Newton 盒排除 witness 复核 | 42/42 | 40 |
| κ 上界带证接受（KBoundEnclosure） | 接受证书 30/30；κ-bound 30/30；naive 一致 30/30；以 naive 为准降级 0 | 43 |
| κ 下界附证（KappaLowerCertificate） | 接受证书 kappa_lower 30/30；重放一致 30/30；缺失 0 | 44 |
| 仿射带证对账（hull_safe） | 签发 27/27；附证 27/27；缺失 0；重放 27/27；naive 一致 27/27；收紧 27/27；拒绝 0；负对照 9/9 拒 | 45 |
| κ 严格下界（拒绝侧无证书；接受侧仅附证） | 终态 0/30；advice 30/30；`certificate=None` 30/30 | 42 |

### 板块 3 核心不变量（铁律）

| 指标 | 实测 | 快照行 |
| --- | --- | ---: |
| `unproven_terminal` | 0/480（必须为 0） | 50 |
| `misaligned_paths` | 0/480（必须为 0） | 51 |
| 恶意供盒 × 近真候选 | 240 例，误杀 0 | 52 |
| 调用方对抗语料 | 240 例，`false_kills=0`，`replayable_assignments=240` | 53 |

`unproven_terminal` 与 `misaligned_paths` 的分母是 judgment 的 480 例固定语料（无 RNG 种子）。任一项不为 0 即表示「判决即证明」契约被破坏。

### 板块 4 伪造与篡改审计

| 篡改对象 | 例数 | 放行 | 快照行 |
| --- | ---: | ---: | ---: |
| 接受证书字段 / 端点 / 阈值 / 候选 | 500 | 0 | 57 |
| 后端标签 + 膨胀元数据 | 140 | 0 | 58 |
| 矛盾证书盒 / K / 逆矩阵 | 120 | 0 | 59 |
| 合计 | 760 | 0 | 57–59 求和 |

### 板块 5 仿射后端与数值稳健性

| 指标 | 实测 | 快照行 |
| --- | --- | ---: |
| 仿射 product 命中 | 10000000/0 | 60 |
| 仿射 power 命中 | 100000/0 | 60 |
| 结构样本数 | structures 1000/200 | 60 |
| `fallback_active` | 1779（product 795 + power 984） | 54、61 |
| `safe_hull_fallback` | true | 61 |
| `raw_width_misses` | 6/200 | 61、66 |
| `max_relative_excess` | 4.382689724109682e-7 | 61、66 |
| `median_ratio`（链式仿射/朴素宽度比） | 0.7103449858466834 | 66、80 |
| 残差余量（`B6 seed=2026120907`） | `undercounts=0`；`margin_violations=0`；`explicit_margin_cases=145`；`unrounded_undercounts=513`；`explicit=true`；`checked=145`；`skipped_fallback_hulls=855`；`independent_checked=1000` | 62 |
| WP-3 残差余量配套负对照（`seed=2026121101`） | 证据位置：`rejection_regression_test.mbt` / `affine_residual_margin_test.mbt`；与残差余量共享第 62 行锚点 | 62 |
| 区间核边界穷举 | checked=23；violations=0 | 64 |
| B5 旧命中回归 | `outside=false`；`permanent_fixture=true`；seed=2026128713 sample=14695 | 65 |
| 见证语料仿射/朴素宽度比中位数 | 0.999996643360193 | 81 |

### 板块 6 中间档台账（50 条）

threshold 恒为 `0.0001`；`certified_upper` 一律不小于 `true_error`，且均不超过 threshold。

| 模式 | seed | true_error | certified_upper | threshold |
| --- | ---: | ---: | ---: | ---: |
| sign-flip | 0 | 0.00004 | 0.000040000803 | 0.0001 |
| sign-flip | 1 | 0.00004 | 0.00004000094 | 0.0001 |
| sign-flip | 2 | 0.00004 | 0.000040000763 | 0.0001 |
| sign-flip | 3 | 0.00004 | 0.00004000077 | 0.0001 |
| sign-flip | 4 | 0.00004 | 0.00004000123 | 0.0001 |
| sign-flip | 5 | 0.00004 | 0.000040000847 | 0.0001 |
| sign-flip | 6 | 0.00004 | 0.000040001065 | 0.0001 |
| sign-flip | 7 | 0.00004 | 0.00004000068 | 0.0001 |
| sign-flip | 8 | 0.00004 | 0.000040000905 | 0.0001 |
| sign-flip | 9 | 0.00004 | 0.00004000095 | 0.0001 |
| transpose-confusion | 0 | 0.000026082736 | 0.000026084139 | 0.0001 |
| transpose-confusion | 1 | 0.000009849318 | 0.000009850951 | 0.0001 |
| transpose-confusion | 2 | 0.000013790675 | 0.000013792308 | 0.0001 |
| transpose-confusion | 3 | 0.000007931725 | 0.000007933241 | 0.0001 |
| transpose-confusion | 4 | 0.0000021489104 | 0.0000021507738 | 0.0001 |
| transpose-confusion | 5 | 0.000026006834 | 0.000026008236 | 0.0001 |
| transpose-confusion | 6 | 0.000009547803 | 0.000009549668 | 0.0001 |
| transpose-confusion | 7 | 0.000014190911 | 0.000014192195 | 0.0001 |
| transpose-confusion | 8 | 0.000008284696 | 0.000008286329 | 0.0001 |
| transpose-confusion | 9 | 0.000002461602 | 0.0000024627668 | 0.0001 |
| significant-digit-truncation | 0 | 0.000045799883 | 0.00004580129 | 0.0001 |
| significant-digit-truncation | 1 | 0.000045799883 | 0.000045801524 | 0.0001 |
| significant-digit-truncation | 2 | 0.000045799883 | 0.00004580129 | 0.0001 |
| significant-digit-truncation | 3 | 0.000045799883 | 0.00004580129 | 0.0001 |
| significant-digit-truncation | 4 | 0.000045799883 | 0.00004580199 | 0.0001 |
| significant-digit-truncation | 5 | 0.000045799883 | 0.000045801524 | 0.0001 |
| significant-digit-truncation | 6 | 0.000045799883 | 0.000045801524 | 0.0001 |
| significant-digit-truncation | 7 | 0.000045799883 | 0.00004580129 | 0.0001 |
| significant-digit-truncation | 8 | 0.000045799883 | 0.00004580129 | 0.0001 |
| significant-digit-truncation | 9 | 0.000045799883 | 0.000045801757 | 0.0001 |
| fake-convergence | 0 | 0.000010000076 | 0.000010001476 | 0.0001 |
| fake-convergence | 1 | 0.000010000076 | 0.000010001476 | 0.0001 |
| fake-convergence | 2 | 0.000010000076 | 0.000010001243 | 0.0001 |
| fake-convergence | 3 | 0.000010000076 | 0.0000100019415 | 0.0001 |
| fake-convergence | 4 | 0.000010000076 | 0.000010001476 | 0.0001 |
| fake-convergence | 5 | 0.000010000076 | 0.000010001709 | 0.0001 |
| fake-convergence | 6 | 0.000010000076 | 0.000010001709 | 0.0001 |
| fake-convergence | 7 | 0.000010000076 | 0.000010001709 | 0.0001 |
| fake-convergence | 8 | 0.000010000076 | 0.000010001243 | 0.0001 |
| fake-convergence | 9 | 0.000010000076 | 0.000010001709 | 0.0001 |
| quantized-pipeline | 0 | 0.000005852664 | 0.000005854295 | 0.0001 |
| quantized-pipeline | 1 | 0.0000042307656 | 0.0000042326296 | 0.0001 |
| quantized-pipeline | 2 | 0.000003710622 | 0.0000037124853 | 0.0001 |
| quantized-pipeline | 3 | 0.000005021924 | 0.0000050235553 | 0.0001 |
| quantized-pipeline | 4 | 0.000006381655 | 0.000006383519 | 0.0001 |
| quantized-pipeline | 5 | 0.0000024648616 | 0.0000024660264 | 0.0001 |
| quantized-pipeline | 6 | 0.0000065878266 | 0.0000065893414 | 0.0001 |
| quantized-pipeline | 7 | 0.000004896079 | 0.0000048974775 | 0.0001 |
| quantized-pipeline | 8 | 0.0000044720946 | 0.0000044741914 | 0.0001 |
| quantized-pipeline | 9 | 0.0000064492924 | 0.0000064513893 | 0.0001 |

## 4. 形式化验证

8 个证明包，21 条 goal 全部 `proved`：

| 包 | goals | 快照行 |
| --- | ---: | ---: |
| `src/radius` | 8 | 67 |
| `src/add_abs` | 1 | 68 |
| `src/add_box` | 2 | 69 |
| `src/mul_abs` | 2 | 70 |
| `src/mul_box` | 2 | 71 |
| `src/mul_direct_2sym` | 2 | 72 |
| `src/hull_safe` | 2 | 73 |
| `src/residual_margin` | 2 | 74 |
| 合计 | 21 | 75 |

- 负对照：7 条全部 `cannot prove`，属 **timeout 级**；赋值级重放 7/7（快照行 76）。
- `lim_shared_2sym` 超时归档：0/2 proved（timeout 级）；一符号收缩重试 `lim_shared_1sym` 2/2 proved（快照行 77）。
- 形式化对象是无舍入、有界维度的整数骨架；生产 Float/IEEE-754 实现（含 `next_up`/`next_down` 舍入路径）不在证明范围内，由采样语料与审计计数覆盖，模型与实现的对应关系列为后续工作。

## 5. 已知边界

1. 溢出、NaN、空区间一律失败关闭，不静默传播。
2. 默认后端为 `Affine`，但结果仍受 naive sound hull 回退与 naive 重放权威约束；两者不一致时以 naive 为准。
3. κ 严格下界：拒绝侧不签发终态证书（`certificate=None` 30/30，只进 advice）；接受侧仅以 KappaLowerCertificate 附证（30/30 重放一致，缺失 0），不触发 Rejected。
4. 形式化对象是整数骨架，与 Float 实现的对应关系为后续工作。
5. Z3 负对照只到 timeout 级（`cannot prove`），不构成「命题为假」的构造性证据；构造性证据由赋值级重放（7/7）承担。

## 6. 复现附录 A–G

锚点原文均引自 `audit/snapshots/snapshot-2026-12-15.txt` 对应行的「生成命令/种子」列。

**A. 审计主表 / 失败模式 / 中间档台账**

```powershell
moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'
```

种子：无初始盒语料 `seed=20261208`；失败模式 `seeds 0..9 per mode/band`；固定构造审计无 RNG 种子。

**B. 语料族（κ 奇异、调用方对抗、恶意供盒、相关符号）**

```powershell
moon test src/verification/corpus_registry_test.mbt --no-parallelize --filter 'RA corpus registry*'
moon test src/verification/kappa_lower_test.mbt --no-parallelize
moon test src/verification/kappa_lower_advisory_test.mbt --no-parallelize
```

种子：对抗/恶意供盒/相关符号 `seed=2026121001`；κ 奇异/不收敛 `seed=2026121002`；κ 下界与 WP-H 为固定构造（无 RNG 种子）。

**C. 仿射有效性（product / power 命中）**

```powershell
moon test src/verification/affine_adversarial_test.mbt --no-parallelize --filter 'AA *'
moon test src/verification/affine_certificate_backend_test.mbt --no-parallelize
```

种子：product `seed=2026120905`；仿射带证对账为固定构造 27 例，无 RNG 种子。

**D. 链式宽度回退**

```powershell
moon test src/verification/affine_chain_test.mbt --no-parallelize --filter 'affine chains*'
```

种子：`seed=20261210`。

**E. 仿射 Krawczyk 见证语料**

```powershell
moon test src/verification/affine_krawczyk_test.mbt --no-parallelize --filter 'affine krawczyk*'
```

种子：10 个固定夹具，无 RNG 种子。

**F. 负对照与边界**

```powershell
moon test src/verification/negative_controls_test.mbt --no-parallelize --filter 'NC*'
moon test src/verification/kappa_boundary_test.mbt --no-parallelize --filter 'WP-I kappa negative*'
moon test src/verification/interval_test.mbt --no-parallelize --filter 'interval boundary probe*'
moon test src/verification/rejection_regression_test.mbt --no-parallelize --filter 'B5*'
```

种子：负对照 `seed=2026120907`；B5 `seed=2026128713 sample=14695`；κ 边界与区间核边界无 RNG 种子。

**G. 形式化（Linux CI `formal-verify` 归档）**

```powershell
cd proofs/affine
moon prove src/radius --why3-config why3.conf
```

形式化包由 `.github/workflows/ci.yml` 的 `formal-verify` 在 Linux CI 上按白名单逐包执行并归档
`proofs/affine/_build/verif/**/*.proof.json`（artifact `formal-verify-proof-reports`）；当前白名单含
`radius`、`add_abs`、`add_box`、`hull_safe`、`lim_shared_1sym`、`mul_abs`、`mul_box`、
`mul_direct_2sym`、`residual_margin`、`next_up_bridge`、`float_hull_bridge`；负对照为
`src/neg_*`（不进白名单）。本地 Windows `moon prove` 的 `mkdir \\?\` Bug 见
`docs/formal-verification-probe.md`，结果以 Linux CI 归档为准。

## 附：定稿前需复核项（已全部闭环，2026-12-15）

1. **已逐项复核**：快照行 43、行 62、行 67–75 共 **21 个字段**与快照原文逐字段比对，全部一致。行 62 尾部 `checked=145`、`skipped_fallback_hulls=855`、`independent_checked=1000` 已补入板块 5。仿射带证对账行（快照行 45）的 8 个计数（签发、附证、缺失、重放、naive 一致、收紧、拒绝、负对照）亦已逐项核对与快照原文一致。
2. **第 62 行已补全**：完整字段取自 `Get-Content audit\snapshots\snapshot-2026-12-15.txt | Select-Object -Index 61`，8 个 key=value 全齐，无截断。
3. **第 32 行标签已修**：生成器改为单一常量 `audit_baseline_date = "2026-12-15"`（`src/verification/audit_master_test.mbt`），快照重生成后第 32 行为 `snapshot | 2026-12-15`；与 `snapshot-2026-12-12.txt` 相比仅四处差异（第 32 行日期、第 42 行标题、第 44 行新增 κ 下界附证行、第 45 行新增仿射带证对账行）。
4. **两个指标确认不存在**：`Select-String -Pattern 'coverage\|accept'` 与 `-Pattern 'affine-exclusive'` 对快照均零命中；单词 `coverage` 有 4 处命中（行 40/42/43/44），均位于「证据位置」列的 `certificate_coverage_test.mbt` 文件名中，非指标键。申报书未引用这两指标，故不补。
5. **幂等性已实测**：连续两跑 `audit_master_test`，`Compare-Object` 零输出，137 行逐行一致。
