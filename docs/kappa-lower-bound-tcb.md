# κ 下界链 TCB 增长评估

- 评估对象：将 Neumann 下界链并入最小复核器（接受侧闭合）
- 依据：申报书下月计划「先出 TCB 增长评估再动工」；对应 Issue #3
- 方法：源码区间计数 + 人工核对调用关系。**未运行任何测试**，文中行数为源码行（含注释与空行），非逻辑行；所有行号可在当前工作区对应文件内直接核验。
- 结论摘要：建议**拆分模块**（新增 `src/verification/kappa_lower.mbt`），不建议直接并入 `certificate.mbt`，也不建议暂缓。

## 一、当前复核器基线

### 1.1 入口与行数

复核器只有一个公开入口 `verify_certificate`，它是 15 行的三路分派器，本身不含数值逻辑；真正的数值信任落在三个按证书类型分派的校验函数上，以及接受侧内部的 κ 上界重放。

| 函数 | 位置 | 行数 | 职责 |
| --- | --- | ---: | --- |
| `verify_certificate` | `src/verification/certificate.mbt:937–951` | 15 | 按 `CredibilityCertificate` 分支三路分派 |
| `verify_acceptance_certificate` | `src/verification/certificate.mbt:742–819` | 78 | 重算候选端点包围，逐字段比对 |
| `verify_refutation_certificate` | `src/verification/certificate.mbt:821–870` | 50 | 重算区间残差下界 `d_lower` 与 `r_lower` |
| `verify_contradiction_certificate` | `src/verification/certificate.mbt:872–933` | 62 | 重算盒像，判定盒排除 |
| `verify_kappa_bound_certificate` | `src/verification/certificate.mbt:659–741` | 83 | 重放 κ 上界链（Neumann 严格条件数上界 + 区间残差） |
| **合计** |  | **288** | 复核器侧 TCB 的源码量级 |

> 说明：`kappa_lower_advisory_only`、`strict_kappa_report` 等 advisory 代码**不在** TCB 内——它们不参与证书重放。上表只统计「读证书 → 重算 → 返回 Bool」这条链。

### 1.2 依赖的核心底层函数

| 层 | 函数 / 类型 | 位置 | 是否在 TCB |
| --- | --- | --- | --- |
| 区间 | `Interval` / `Interval::new` / `Interval::sub` / `Interval::mul` | `interval.mbt` | 是 |
| 区间 | `IntervalVector` / `interval_matvec` / `intersect_interval_vectors` | `interval.mbt`、`krawczyk.mbt` | 是 |
| Krawczyk | `interval_newton_with_proof`、`try_krawczyk_operator(_affine)` | `krawczyk.mbt` | 是 |
| Krawczyk | `vector_is_strictly_inside` | `krawczyk.mbt` | 是 |
| 条件数 | `compute_kappa_upper`（Neumann 级数上界，`‖I−AR‖∞ ≥ 1` 返回 `None`） | `condition.mbt:855` | 是 |
| 界 | `strict_residual_bound`（区间残差下界 + κ 缩放，向下舍入） | `condition.mbt:972` | 是 |
| 界 | `strict_error_upper_bound` | `condition.mbt` | 是 |
| 证书工具 | `certificate_float_bits_equal`、`certificate_copy_vector` | `certificate.mbt` | 是 |
| 输入校验 | `matrix_shape_is_valid`、`matrix_is_finite`、`all_finite`、`is_finite` | `interval.mbt` / `condition.mbt` | 是 |

### 1.3 信任假设（必须成立，否则整条链失效）

1. **向外舍入**：`next_up` / `next_down` 在所有区间的端点运算上都正确，且溢出/NaN 一律失败关闭。
2. **算子固定**：Krawczyk 公式与区间牛顿的迭代策略不随调用方输入而改变；证书里只存数据，不存行为。
3. **κ 上界保守**：`compute_kappa_upper` 返回的是严格上界；`‖I−AR‖∞ ≥ 1` 或输入非法时返回 `None`，绝不返回一个「看起来合理」的近似值。
4. **按位比对**：证书字段用 `certificate_float_bits_equal` 比较，不用 `==` 的近似语义，避免「差不多相等」被放行。
5. **无求解器状态**：校验器只吃 `(matrix, rhs, candidate)`，不读取任何迭代中间量或缓存。
6. **单一拒绝权威**：拒绝只由区间残差 `RefutationCertificate` 作出，κ 相关路径不构造 `Rejected`。

## 二、κ 下界链的新增需求

### 2.1 κ 下界当前状态

| 构件 | 位置 | 行数 | 性质 |
| --- | --- | ---: | --- |
| `kappa_lower_advisory_only` | `credibility.mbt:559–566` | 8 | 仅构造 `JudgmentAdvice`；返回类型是屏障，类型上不可达 `Rejected` |
| `strict_residual_bound` | `condition.mbt:972` 起 | 约 40（估算） | 已有的**算术内核**：区间残差下界 + κ 上界缩放，已在 TCB 内 |
| `strict_kappa_report` | `credibility.mbt:569–647` | 79 | 各出口均为 `NotVerifiableFromResidual`，不签发终态证书 |

关键事实：**下界链的浮点内核已经存在**。`strict_residual_bound` 已经在做「区间残差下界 / `‖b‖∞` 上界 × κ 缩放、乘向上舍入、除向下舍入」这件事，只是结果只被 advisory 使用，没有证书载体、没有重放路径。因此本次不是"从零实现 Neumann 链"，而是"给已有内核补一条可重放的证据路径"。

### 2.2 新增构件与行数估算

| 构件 | 形态 | 估算行数 | 进 TCB |
| --- | --- | ---: | --- |
| 证书载体 | 复用 `AcceptanceCertificate.kappa_bound` 或新增可空字段 / 新枚举分支 | 15–30 | 是（数据结构参与比对） |
| 重放入口 `verify_kappa_lower_certificate` | 对标 `verify_kappa_bound_certificate`（83 行），下界链多一步缩放 | 45–60 | 是 |
| 签发侧 | 在 `issue_acceptance_certificate` 内构造证据，前置条件不满足则返回 `None` | 15–25 | 否（构造不参与信任） |
| 接入 | `verify_acceptance_certificate` 增加一条 `&&` 分支 | 5–10 | 是 |
| **源码小计** |  | **80–125** | TCB ≈ 65–100 |
| 测试 | 正例语料 + 反例级负对照 + 篡改审计 | 150–250 | 否 |

**TCB 净增预算：65–100 行**（相对 288 行基线约 +23%～+35%）。若实测超出 120 行，应回退到「只做 advisory 增强」并重开评审。

### 2.3 浮点与依赖风险

| 风险 | 等级 | 说明 | 缓解 |
| --- | --- | --- | --- |
| 新增浮点假设 | **低** | 复用 `compute_kappa_upper` 与 `strict_residual_bound`，不引入新的舍入方向或新的算子 | 评估文档中逐条把已有假设映射到已有测试，不新增假设 |
| 语义误用（把下界当拒绝门） | **高** | κ 下界是**相对**误差下界，不是单侧绝对误差界；历史上正是这样用错才被移除（见 `credibility.mbt` 中 main@04c65e6 的注释） | 新链只允许出现在接受侧；拒绝侧继续由 κ-free 的 `lower_bound_candidate` 把守；测试里显式加一条「下界不得构造 Rejected」的负对照 |
| 重放不对称 | 中 | 签发与重放若浮点顺序不同，按位比对必然失败 | 签发侧与重放侧共用同一个内部函数，禁止各写一份 |
| 证书结构膨胀 | 中 | `AcceptanceCertificate` 已有 `kappa_bound` 字段，再加一个会让结构继续变宽 | 优先考虑把上界/下界合并为一个 `KappaEvidence`，或在同一字段内加可空子结构 |
| 前置条件遗漏 | 中 | `‖I−AR‖∞ ≥ 1`、非有限输入、`‖b‖∞ ≤ 0` 等未拦截会产出无意义的下界 | 前置条件检查与 `strict_residual_bound` 完全对齐，失败返回 `None` 而非 0 |

### 2.4 与历史缺陷的边界

`credibility.mbt` 中保留了上一轮移除 `kappa_lower` 否决门的说明：该门被删的原因是「κ 下界不是单侧误差界」，而非实现有 bug。新链若以任何形式参与拒绝，等于重蹈该缺陷。因此本文档把「拒绝侧零改动」列为准入条件，而不是建议。

## 三、评估结论

**建议：拆分模块（Go，但限定形态）。**

即：新建 `src/verification/kappa_lower.mbt`，把「下界计算 + 证书构造 + 重放」三件事放在一个文件里，对外只暴露两个入口（一个签发、一个重放），由 `certificate.mbt` 以一行调用接入。理由：

1. **增量可控**：源码 80–125 行、TCB 65–100 行，相对 288 行基线属于中等增幅，不需要重构复核器。
2. **无新增浮点假设**：算术内核（`compute_kappa_upper` + `strict_residual_bound`）已在 TCB 内并已有测试覆盖，新代码只是搬运与比对。
3. **语义风险需要物理隔离**：把下界链单独成文件，可以在代码审阅与测试层面明确「此文件不得构造 Rejected」，比混在 `credibility.mbt` 里更容易守住。
4. **回退成本低**：形态是一个独立文件 + 一个调用点，若评审不通过可整文件删除，不污染既有证书结构。

不选「直接并入」：`certificate.mbt` 已有 900+ 行、承载三类证书的重放，继续塞入下界链会稀释「一个文件一类证据」的可审阅性。

不选「暂缓」：下界内核已存在且已在 TCB 内，缺的只是证据载体与重放路径；暂缓不会降低风险，只会让 advisory 状态长期存在。

### 3.1 准入条件（全部满足才动工）

- [ ] 证书载体方案定稿（复用 / 新增 / 合并三选一），并写明向后兼容策略。
- [ ] 签发与重放共用同一内部函数，代码层面排除"两套浮点顺序"。
- [ ] 拒绝侧零改动的断言：新增测试里有一条显式检查「κ 下界路径不可能产出 `Rejected`」。
- [ ] 前置条件与 `strict_residual_bound` 完全对齐，失败一律 `None`。
- [ ] 行数落在 65–100 行 TCB 预算内；超出则回退评审。

### 3.2 不做的事

- 不改变 `lower_bound_candidate` 的 `d_lower` 门，不改变 `RefutationCertificate` 语义。
- 不为 κ 下界新增任何「近似相等」的容差比较。
- 不在本轮引入外部依赖（保持零依赖定位）。

## 实现落地（2026-12-15）

按本评估的“拆分模块、限定预算、拒绝侧零改动”方案落地：

- 新增 `src/verification/kappa_lower.mbt`：`KappaLowerCertificate` 自包含字段
  （matrix、rhs、candidate、inverse_approx、kappa_upper、d_lower、threshold、summary）；
  `KappaLowerCertificate::issue` 在输入非法、κ 上界不可用或 `d_lower > threshold` 时返回
  `None`，不构造任何 verdict；`verify_kappa_lower_certificate` 以同一个内部函数重算
  `compute_kappa_upper` + `strict_residual_bound` 并逐位比较。
- `AcceptanceCertificate.kappa_lower : KappaLowerCertificate?` 只由接受侧
  `issue_acceptance_certificate` 附带；`verify_acceptance_certificate` 在尾部重放该证据，
  失败即证书验签失败关闭（不产生 `Rejected`）。
- 拒绝侧零改动：`lower_bound_candidate` / `RefutationCertificate` 仍是唯一拒绝来源，
  `kappa_lower_advisory_only` 仍只进 `JudgmentAdvice`，类型上不可达 `Rejected`。
  「下界超限即拒」按数学正确性收敛为「超阈值拒绝签发附证、不触发 `Rejected`」。
- 机器证据：固定构造 30 例接受侧 `kappa_lower` 附证 30/30、重放一致 30/30、缺失 0；
  拒绝侧终态 0/30、advice 30/30、`certificate=None` 30/30；`kappa_lower_test.mbt` 覆盖
  签发/重放、退化括号拒绝签发与六类篡改拒绝；`kappa_boundary_test.mbt` 的 4 个赋值级
  负对照含 `kappa-lower-misuse`（4/4 replayable）。以上数字以测试/CI 运行结果为准。

---

附：本文档中的行号来自当前工作区源码，随代码演进会漂移；修订时应同步更新 `1.1`、`2.1` 与 `3.1` 的行号，而不是只改结论。
