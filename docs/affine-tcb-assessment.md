# 仿射后端 TCB 增长评估

- 评估对象：把仿射 Krawczyk 后端从「签发侧优化」提升为最小复核器可重放的「带证后端」
- 依据：Issue #14（先出 TCB 增长评估，再决定是否动工）
- 方法：源码区间计数 + 人工核对调用关系。**未运行任何测试**，文中行数为源码行（含注释与空行），不是逻辑行；所有行号可在当前工作区对应文件内直接核验。
- 结论摘要：**不建议**把仿射算术并入最小复核器。若只为审计留痕，可接受「hull_safe 对账字段」这一种（约 +30–48 行，不参与任何判定分支）。全量仿射重放要把 1,059 行仿射算术拉进 TCB（319 → 约 1,441–1,478 行，约 4.5×），且其正确性目前只有语料证据。

## 一、当前复核器基线

### 1.1 入口与行数

复核器只有一个公开入口 `verify_certificate`，它是 15 行的三路分派器，本身不含数值逻辑；真正的数值信任落在按证书类型分派的校验函数上。

| 函数 | 位置 | 行数 | 职责 |
| --- | --- | ---: | --- |
| `verify_certificate` | `src/verification/certificate.mbt:950–964` | 15 | 按 `CredibilityCertificate` 分支三路分派 |
| `verify_acceptance_certificate` | `src/verification/certificate.mbt:747–831` | 85 | 重算候选端点包围并做一次 **naive** Krawczyk 重放 |
| `verify_refutation_certificate` | `src/verification/certificate.mbt:834–882` | 49 | 重算区间残差下界 `d_lower` 与 `r_lower` |
| `verify_contradiction_certificate` | `src/verification/certificate.mbt:885–934` | 50 | 重算盒像，判定盒排除 |
| `verify_kappa_bound_certificate` | `src/verification/certificate.mbt:664–744` | 81 | 重放 κ 上界链（Neumann 严格条件数上界 + 区间残差） |
| `verify_kappa_lower_certificate` | `src/verification/kappa_lower.mbt:134–172` | 39 | 重放 κ 下界证据（接受侧附证） |
| **合计** |  | **319** | 复核器侧 TCB 的源码量级 |

> 与 `docs/kappa-lower-bound-tcb.md` 记录的 288 行基线相比：五个复核函数的行数因后续重构略有变化（acceptance 78→85、refutation 50→49、contradiction 62→50、κ 上界 83→81），另新增 κ 下界重放 39 行。

**复核器当前不包含仿射。** `verify_acceptance_certificate` 从头到尾只走朴素区间算子：

```text
certificate.mbt:792–817
  real_matrix_as_intervals → point_interval_vector
  → try_krawczyk_operator(…)            // naive，非 try_krawczyk_operator_affine
  → vector_is_strictly_inside(image, certificate.box)
  → intersect_interval_vectors(certificate.box, image)
  → certificate_box_bits_equal(intersection, certificate.certified_box)
```

`certificate.backend` 在复核器里只在 `acceptance_summary(certificate.backend, …)`（`certificate.mbt:782–791`）进摘要字符串做一致性比对，**不参与任何算术或判定**；`AffineForm`、`try_krawczyk_operator_affine`、`affine_hull_safe`、`hull_safe` 均不在 `certificate.mbt` 的调用链中。

### 1.2 依赖的核心底层函数

| 层 | 函数 / 类型 | 位置 | 是否在 TCB |
| --- | --- | --- | --- |
| 区间 | `Interval` / `Interval::new` / `Interval::sub` / `Interval::mul` | `interval.mbt` | 是 |
| 区间 | `IntervalVector` / `interval_matvec` / `intersect_interval_vectors` | `interval.mbt`、`krawczyk.mbt` | 是 |
| 舍入 | `next_up` / `next_down` | `interval.mbt:37–72` | 是 |
| Krawczyk | `try_krawczyk_operator`（naive） | `krawczyk.mbt:239–292` | 是 |
| Krawczyk | `vector_is_strictly_inside` | `krawczyk.mbt:886–900` | 是 |
| 条件数 | `compute_kappa_upper`（Neumann 级数上界，`‖I−AR‖∞ ≥ 1` 返回 `None`） | `condition.mbt:855` | 是 |
| 界 | `strict_residual_bound` | `condition.mbt:972` | 是 |
| 界 | `strict_error_upper_bound_details` | `condition.mbt:1057` | 是 |
| 证书工具 | `certificate_float_bits_equal`、`certificate_box_bits_equal`、`certificate_inputs_match` | `certificate.mbt:570–648` | 是 |
| 输入校验 | `matrix_shape_is_valid`、`matrix_is_finite`、`all_finite`、`is_finite` | `interval.mbt` / `condition.mbt` | 是 |

**不在 TCB**（签发侧或审计用）：`affine.mbt` 全部、`krawczyk.mbt:328–848` 仿射段、`credibility.mbt` 的 `hull_safe` / `affine_hull_safe` / `resolve_krawczyk_backend`、`condition.mbt` 的条件数估计（`estimate_condition_number`）。

### 1.3 信任假设（必须成立，否则整条链失效）

1. **向外舍入**：`next_up` / `next_down` 在所有区间端点运算上都正确，溢出/NaN 一律失败关闭。
2. **算子固定**：Krawczyk 公式与区间牛顿的迭代策略不随调用方输入改变；证书只存数据，不存行为。
3. **κ 上界保守**：`compute_kappa_upper` 返回严格上界；`‖I−AR‖∞ ≥ 1` 或输入非法时返回 `None`。
4. **按位比对**：证书字段用 `certificate_float_bits_equal` 比较，不用 `==` 的近似语义。
5. **无求解器状态**：校验器只吃 `(matrix, rhs, candidate)`，不读任何迭代中间量或缓存。
6. **单一拒绝权威**：拒绝只由区间残差 `RefutationCertificate` 作出。
7. **后端标签只作审计**：`AcceptanceCertificate.backend`（`Affine` / `Naive` / `Fallback`）不决定任何判定；复核器始终按 naive 重放。

## 二、仿射现状（全部在 TCB 之外）

### 2.1 当前行为与调用关系

| 构件 | 位置 | 行数 | 作用 |
| --- | --- | ---: | --- |
| `default_krawczyk_backend = Affine` | `krawczyk.mbt:31` | — | 默认请求仿射后端 |
| `hull_safe(affine, naive)` | `credibility.mbt:891–912` | 22 | 逐组件：仿射像有限、有序、且落在 naive 组件内（`affine.lower >= naive.lower && affine.upper <= naive.upper`） |
| `affine_hull_safe(...)` | `credibility.mbt:919–943` | 25 | 用同一个 box 调 `try_krawczyk_operator`（naive）与 `try_krawczyk_operator_affine`，再 `hull_safe` |
| `resolve_krawczyk_backend(requested, hull_ok)` | `credibility.mbt:953–966` | 14 | `Affine` 且 `hull_ok` → `(Affine, Affine)`；否则 `(Naive, Fallback)`；`Naive` → `(Naive, Naive)` |
| `verify_solution_with_credibility` 的调用点 | `credibility.mbt:1292–1303`、`1427–1429` | — | 前者按 `affine_hull_safe` 决定；自膨胀路径固定 `hull_ok=false` → `Fallback` |
| `issue_acceptance_certificate` | `credibility.mbt:969–1031` | 63 | 内部用 `interval_newton_with_proof(..., Naive)` 把 `box` / `certified_box` 规范化为 naive 结果（见 `certificate.mbt:63–71` 注释） |

所以现状是：**仿射只在签发侧影响「选哪条路找到 box」；证书本身由 naive 规范化，复核器也只用 naive 重放。**「仿射判定与 naive 重放不一致时以 naive 为准并标 `Fallback`」是当前已经成立的行为（`resolve_krawczyk_backend`），不是待实现项。

### 2.2 仿射相关源码体量

| 位置 | 行数 | 内容 |
| --- | ---: | --- |
| `src/verification/affine.mbt` | 538 | `AffineForm`（`center` + 系数池）；`af_round_outward`（51–72，22 行）；`af_round_up_nonnegative`（75–89，15 行）；`affine_residual_safety_factor`（111–127，17 行）；`af_sound_mul_hull`（263–325，63 行）；`AffineForm::mul`（352–435，84 行）；`AffineForm::div`（456–537，82 行）等 |
| `src/verification/krawczyk.mbt:328–848` | 521 | 仿射辅助（`affine_constant_form` … `try_krawczyk_operator_affine`），其中 `try_krawczyk_operator_affine_inner`（663–829）167 行 |
| `src/verification/credibility.mbt:891–966` | 61 | `hull_safe` + `affine_hull_safe` + `resolve_krawczyk_backend` |
| `proofs/affine/src/hull_safe/hull_safe.mbtp` | 19 | 2 goals proved（见 2.3） |

### 2.3 已有形式化证据覆盖了什么、没覆盖什么

`proofs/affine/src/hull_safe/hull_safe.mbtp` 的 lemma `sound_hull_covers(lower, upper, center, radius, x : Int32)`：

```text
proof_require: lower <= center, center <= upper, 0 <= radius,
               center - lower <= radius, upper - center <= radius,
               lower <= x, x <= upper
proof_ensure:  center - radius <= x <= center + radius
```

2 goals proved（`docs/audit-report.md` §4 的 `src/hull_safe` 行）。它证明的是**纯整数骨架**上「[lower, upper] ⊆ [center−radius, center+radius] 则其间每点被该包络覆盖」这一代数事实。

它**不**建模：`Float` 舍入、仿射系数与共享符号池、`af_sound_mul_hull` 的宽化、`try_krawczyk_operator_affine` 的投影。`next_up_bridge` 的 7 条 lemma 只把 binary32 位模式读成 `Int32` 给保序键，也不建模 IEEE-754 指数/尾数分解、次正规数舍入、NaN 传播（见 `docs/formal-verification-probe.md`）。

因此仿射算子的**浮点**正确性目前没有形式化证据，只有语料审计：仿射 product `10000000/0`、power `100000/0`、`fallback_active=1779`、B5 `outside=false`（`docs/audit-report.md` §3 板块 5）。

## 三、把仿射并入证明链需要新增什么

### 3.1 两种可选的接入形态

**形态 A：全量仿射重放（真正的「带证后端」）**

复核器要在 `verify_acceptance_certificate` 里独立重算仿射 Krawczyk 像：

- 把 `try_krawczyk_operator_affine`（含 `_inner` 与全部仿射辅助）与 `AffineForm` 全套算术拉进 TCB（`affine.mbt` 538 行 + `krawczyk.mbt:328–848` 的 521 行 = **1,059 行**）；
- `AcceptanceCertificate` 增加仿射像字段（如 `affine_image : IntervalVector?`），复核器按位比对；
- `verify_acceptance_certificate` 增加按 `backend` 分支的重放路径，`acceptance_summary` 摘要随字段扩展。

**形态 B：hull_safe 对账字段（审计用，非判定依据）**

不重算仿射算子，只把它已经算过的仿射像存进证书，复核器用**已经算出的 naive 像**做 O(n) 对账：

- 新增可空字段 `affine_image : IntervalVector?`（或 `hull_safe_witness`）；
- 复核器只做：`certificate_box_is_valid(affine_image)` + 组件级 `affine ⊆ naive`（逐个 `<=` 比较），复用已有 naive 像，不引入仿射算术；
- **不作为接受/拒绝条件**：`affine ⊆ naive` 只说明「仿射没越界」，不能说明「仿射像是 `K(X)` 的上界」（那要重算仿射算子）；因此不能支撑终态。

### 3.2 证书字段、标签与降级

现有 `AcceptanceCertificate`（`certificate.mbt:72–85`）已有 `backend : CertificateBackend`（`Affine` / `Naive` / `Fallback`，定义于 `certificate.mbt:4–8`），并进 `acceptance_summary`（`certificate.mbt:314–338`）。两种形态下都必须保留：

- `resolve_krawczyk_backend` 的两条规则：`Affine` 且 `hull_safe` 通过才用 `Affine`；否则 `(Naive, Fallback)`（`credibility.mbt:953–966`）；
- 自膨胀路径强制 `hull_ok=false` → `Fallback`（`credibility.mbt:1422–1429`）；
- `hull_safe` 判定是签发侧门槛，且失败即回退 naive，不存在"部分采用"。

### 3.3 TCB 增量估算

| 构件 | 形态 A：全量仿射重放 | 形态 B：hull_safe 对账 |
| --- | ---: | ---: |
| 仿射算术进入 TCB | 1,059（`affine.mbt` 538 + `krawczyk.mbt:328–848` 521） | 0 |
| 新重放入口（`verify_affine_*` / `verify_hull_safe_*`） | 40–60 | 18–25 |
| 证书字段 + 摘要扩展 | 15–25 | 8–15 |
| `verify_acceptance_certificate` 分支 | 8–15 | 4–8 |
| **TCB 源码小计** | **1,122–1,159**（相对 319 行基线 +352%～+363%，约 4.5×） | **30–48**（+9%～+15%） |
| 测试（不入 TCB） | 200–350 | 60–100 |

**TCB 预算判断**：形态 A 的增量是基线量级的 3.5 倍，远超 `docs/kappa-lower-bound-tcb.md` 设的「超出 120 行回退评审」惯例；形态 B 在预算内。

### 3.4 浮点假设变化

| 形态 | 新增的浮点假设 |
| --- | --- |
| A | `af_round_outward` 对每个仿射运算都向外舍入；`affine_residual_safety_factor` 的 γ_n 上界覆盖所有累加项；共享符号池（`A` 用共享符号而非独立化）不低估残差；`concrete()` 投影得到的是仿射式的上界。**这四条目前只有语料证据，没有模型级证明。** |
| B | **无新增浮点假设**：只对存进来的 `IntervalVector` 做 `is_valid()` 与 `<=` 比较（与现有 `certificate_box_is_valid` 同型）。 |

## 四、风险与失败关闭策略

| 风险 | 等级 | 说明 | 缓解 |
| --- | --- | --- | --- |
| 未证明的反向浮点假设 | **高**（A） | 仿射算子 soundness 只靠语料（10,000,000 / 100,000 / 0 命中、B5 outside=false），无模型级证明 | 形态 A 不做；要做得先有模型级证明 |
| TCB 体量 ×4.5 | **高**（A） | +1,059 行仿射算术进最小复核器 | 拒绝全量形态 |
| 语义漂移：仿射独占接受 | 中 | 一旦仿射能独立支撑接受，「affine-exclusive」不再恒 0。当前 `certificate_coverage_test.mbt:262–314` 的 5 个 witness 的覆盖行（:451）显示 `affine-exclusive terminal=0` | 保持 naive 为唯一接受依据；形态 B 不产生终态 |
| 双后端不一致 | 中 | 仿射与 naive 不同源，天然可能分叉 | `hull_safe` 门槛 + `Fallback` 标签 + 审核只认 naive 重放（现状） |
| 证书结构膨胀 | 中 | `AcceptanceCertificate` 已有 14 个字段，再加载荷 | 形态 B 用可空字段，失败即 `None` |
| 标签被误读成判定 | 中 | 审计按 `backend` 分桶，易被读成「Affine 证书更可信」 | 注释与审计报告都写明：标签只作审计，不决定判定 |

**失败关闭策略**（若未来并入，必须全部成立）：

1. 复核器只信 naive：`try_krawczyk_operator` 返回 `Err` → 复核 `false`，不接受。
2. 仿射重放任何一步返回 `Err`/`None` → 一律回退 naive 重放，不存在「部分成功」。
3. `hull_safe` 为 false → 降级 `Naive` 并标 `Fallback`（`credibility.mbt:953–966`）；自膨胀路径固定降级（`1427–1429`）。
4. 任一端点出现 NaN/Inf 或 `lower > upper`（空区间）→ 失败关闭（`false` 或 `Err`），不静默传播。
5. 仿射与 naive 不一致 → 以 naive 为准；若两者都签发但字段位不同 → 拒收该证书。
6. 任何仿射路径不得产生 `Rejected`（与 κ 下界同级约束；拒绝权威仍是 `RefutationCertificate`）。

## 五、评估结论

**不建议（现阶段）把仿射算术并入最小复核器。** 如必须为仿射保留可审计痕迹，只接受形态 B（`hull_safe` 对账字段，审计用，+30–48 行，不进入任何决策分支）。

理由：

1. **增量不可接受**：形态 A 要拉 1,059 行仿射算术进 TCB（319 → 约 1,441–1,478 行，约 4.5×），唯一换来的是「让仿射自己算出的包围也能签发证书」。
2. **没有证据支撑这份能力**：`proofs/affine/src/hull_safe` 的 2 个 proved goal 是整数骨架的 `sound_hull_covers`，`next_up_bridge` 的 7 条 lemma 只覆盖位模式序；两者都不证明「仿射像 ⊇ 真 `K(X)`」。
3. **现状没有可观测收益**：签发侧已经用 naive 规范化 `box` / `certified_box`（`certificate.mbt:63–71`），复核器也只用 naive；覆盖测试的 `affine-exclusive` 计数当前为 `terminal=0`。
4. **回退成本**：形态 B 是一个可空字段 + 一个 helper，可整块删除；形态 A 是把半个 `krawczyk.mbt` 与整个 `affine.mbt` 焊进复核器，回退困难。

### 5.1 不做的事

- 不把 `AffineForm`、`try_krawczyk_operator_affine` 等拉进 `certificate.mbt` / 复核调用链；
- 不改变 `default_krawczyk_backend`、`hull_safe` 门槛、`Fallback` 标签、证书重放固定 naive 的现状；
- 不为仿射引入任何新的浮点容差或近似比较；
- 不引入外部依赖（保持零依赖定位）。

### 5.2 若未来要做形态 A 的前置条件（全部满足才重开）

- [ ] 仿射算子 soundness 有模型级证明（Float 模型或 `#proof_external` 桥接），而非只有语料；
- [ ] 签发与重放共用同一内部函数，代码层面排除「两套浮点顺序」；
- [ ] 双后端一致率审计（affine 与 naive 各自签发时的分叉率）有可重放数字；
- [ ] TCB 预算重估（当前基线 319 行），并说明为何 1,000+ 行符合最小复核器定位；
- [ ] `hull_safe` 的整数证明升级为覆盖 Float 舍入的模型。

## 实现落地（2026-12-15）

按本评估的形态 B（`hull_safe` 对账字段，不把仿射算术并入最小复核器）实现并合并（Issue #14）：

- `AcceptanceCertificate.affine_image : IntervalVector?`（`src/verification/certificate.mbt`）；`acceptance_summary` 在存在时追加 `|affine=<box text>`，`new` / `issue` 接受可选 `affine_image`。
- 复核器 `verify_acceptance_certificate` 末尾只追加一次 O(n) 对账：`match certificate.affine_image { Some(value) => hull_safe(value, image); None => true }`，复用已算出的 naive 像，不引入任何仿射算术。
- 签发侧（`src/verification/credibility.mbt`）仅在 `CertificateBackend::Affine` 时重算仿射与 naive 像，只有 `hull_safe` 通过才写入 `affine_image`；签发侧失败不改变 verdict，不翻转任何判定。
- 拒绝侧零改动（`RefutationCertificate` 及拒绝路径不读取该字段）。

机器验证（`src/verification/affine_certificate_backend_test.mbt`，固定构造 27 例，无 RNG 种子）：

- 签发 27/27；附证 27/27；缺失 0；重放 27/27；
- naive 一致 27/27；收紧 27/27；拒绝 0；
- 9 例反例级负对照 `accepted=0`；
- 480 例回归不变量未变（`unproven_terminal=0`、`misaligned_paths=0`、恶意供盒误杀 0）。

审计主表已加入对应行（`docs/audit-report.md` §3 板块 2，快照行 45）。形态 A（把 1,059 行仿射算术并入复核器）仍明确不做，5.2 的前置条件仍全部未满足。

---

附：本文档中的行号来自当前工作区源码（`certificate.mbt` 990 行、`kappa_lower.mbt` 173 行、`credibility.mbt` 1539 行、`affine.mbt` 538 行、`krawczyk.mbt` 1013 行、`interval.mbt` 319 行），随代码演进会漂移；修订时应同步更新 `1.1`、`2.1` 与 `2.3` 的行号，而不是只改结论。
