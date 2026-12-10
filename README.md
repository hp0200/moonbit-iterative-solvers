# 数值诊断、验证与矛盾检测引擎

**面向 AI Agent 的零依赖数值诊断与矛盾检测层**

## 三条机器可查性质

以下三句是本库对外申报的承重性质。每个数字都在紧邻处绑定
`docs/audit-report.md` 的行号、可重放的 PowerShell 命令和种子；命令以
`$LASTEXITCODE == 0` 为通过条件，不以终端观感为准。

### 1. 判决即证明

任何终态要么是 `Proof`、要么是 `NotVerifiable`，系统里不存在“无证判决”。证据：
`unproven_terminal=0 / misaligned_paths=0（cases=480）`。

**自证**：

```powershell
moon test src/verification/judgment_test.mbt --no-parallelize --filter "judge terminal*"
if ($LASTEXITCODE -ne 0) { throw "judgment anchors failed" }
```

期望关键字：`unproven_terminal=0`、`misaligned_paths=0`。审计锚点：
`docs/audit-report.md:122`（`unproven_terminal` 0/480）与
`docs/audit-report.md:123`（`misaligned_paths` 0/480）。固定语料，无 RNG 种子。

### 2. 包围有效性

仿射 advisory 与 naive sound hull 在 `10,500,000` 样本、`Aᵏ` 连乘、共享符号复用下
`0` 命中（真值域永不被漏包）；clip 内缩已隔离。证据：`product 10,000,000/0`、
`power 100,000/0`、`fallback_active=1779`、`B5 frozen_outside=false`。

**自证**：

```powershell
moon test src/verification/affine_adversarial_test.mbt --no-parallelize --filter "AA *"
if ($LASTEXITCODE -ne 0) { throw "AA corpus failed" }
moon test src/verification/rejection_regression_test.mbt --no-parallelize --filter "B5*"
if ($LASTEXITCODE -ne 0) { throw "B5 regression failed" }
```

期望关键字：`AA product samples=10000000 hits=0`、`AA power samples=100000 hits=0`、
`B5 frozen counterexample ... outside=false`、`B5 totals samples=10500000 hits=0`。
审计锚点：`docs/audit-report.md:126`（相关符号语料）、
`docs/audit-report.md:132`（仿射 product/power）、
`docs/audit-report.md:133`（`fallback_active=1779`）、
`docs/audit-report.md:137`（B5 `outside=false`）。种子：product `2026120905`、
power `2026121001`、B5 冻结夹具 `2026128713`。`10,500,000` 是该 B5 命令输出的总计；
product 与 power 是独立审计行。

### 3. 残差有显式余量

残差上界链显式乘 `(1+ε)`，`ε` 由 `γ_n` 向上舍入推导（非手调），
`undercounts=0`、`margin_violations=0`、`explicit=true`。证据：`B6 checked=145`、
`WP-3 checked=1000`、`unrounded_undercounts=513`（证明余量确有作用）、
`margin_violations=0`。

**自证**：

```powershell
moon test src/verification/rejection_regression_test.mbt --no-parallelize --filter "B6*"
if ($LASTEXITCODE -ne 0) { throw "B6 residual margin failed" }
moon test src/verification/affine_residual_margin_test.mbt --no-parallelize
if ($LASTEXITCODE -ne 0) { throw "WP-3 residual corpus failed" }
```

期望关键字：`B6 checked=145`、`undercounts=0`、`margin_violations=0`、
`explicit_margin_cases=145`、`ARM corpus checked=1000 unrounded_undercounts=513`。
审计锚点：`docs/audit-report.md:134`（`undercounts=0`、`margin_violations=0`、
`explicit_margin_cases=145`、`unrounded_undercounts=513`、`explicit=true`、
`independent_checked=1000`）。种子：B6 `2026120907`、WP-3 `2026121101`。

### 边界

- 形式化行是 `moon prove` transcript 镜像，需要 Z3 5.5.0，不进生产 CI；它证明的是整数
  骨架，不是生产 Float/IEEE-754 实现。
- **κ 上界已带证 / κ 下界仍 advisory-only**：κ 上界以 `KBoundEnclosure` 证据嵌入既有接受
  证书，并须通过 naive 接受重放；κ 下界维持 `certificate=None` + advice，拒绝路径恒为 0。
- 仿射后端是 advisory-only；证明链永远以 naive 重放为准，二者不一致时以 naive 为准。
- 调用方盒矛盾只产生 `BoxExclusionWitness` 附注，不产生候选级拒绝。
- 模型与实现的对应关系仍是后续工作；本节的机器性质不把形式化骨架等同于生产实现。
- P5 κ 审计锚点：`docs/audit-report.md:116`、`docs/audit-report.md:117`、
  `docs/audit-report.md:118`、`docs/audit-report.md:119`、`docs/audit-report.md:120`、
  `docs/audit-report.md:121`；其余判决/语料锚点：`docs/audit-report.md:122`、
  `docs/audit-report.md:123`、`docs/audit-report.md:124`、`docs/audit-report.md:126`、
  `docs/audit-report.md:132`、`docs/audit-report.md:133`、`docs/audit-report.md:134`、
  `docs/audit-report.md:137`、`docs/audit-report.md:147`。复现命令见各性质自证块与
  `moon test src/verification/kappa_bound_test.mbt src/verification/kappa_lower_advisory_test.mbt src/verification/kappa_boundary_test.mbt --no-parallelize`。

> 仓库标识 `moonbit-iterative-solvers` 为初版遗留命名，
> 当前职责已收敛为诊断、验证与矛盾检测层，命名保留以维持已发布包
> 与提交历史的连续性。

`hp0200/moonbit-iterative-solvers` · 版本 `0.0.3` · Apache-2.0

## 动机

AI Agent 正在大量生成数值代码，并把求解器、矩阵运算和误差判断组合进自动化流程。
这些代码中的失败往往是静默的：结果可能返回 `NaN`，迭代可能不收敛，矩阵与向量的维度
可能不一致，但调用仍然继续执行。

调用方因此难以判断一个结果是未发现矛盾、未收敛的中间值，还是已经失效的数值。仅返回一个
数组或一个布尔值，无法说明失败发生在哪里，也无法告诉 Agent 下一步应该检查什么。

本库为此提供三件事：第一，把数值失败转换为结构化、可按错误码分派的诊断；第二，不依赖
求解器内部状态，独立重算残差；第三，在残差达标后估计条件数，并给出三态矛盾判定结论。
共轭梯度求解器在这里承担参考实现的角色，用于跑通诊断、验证与矛盾检测闭环，而不是作为性能
竞争项。

残差小不等于解准确。条件数把残差与相对误差联系起来；当矩阵病态时，一个很小的残差仍
可能对应很大的解误差。三态矛盾判定把这种区别显式化，而不是把“残差通过”直接当成
“结果未发现矛盾”。

## 功能概览

| 模块 | 能力 |
| --- | --- |
| `src/diagnostics` | `SolverDiagnostic`，包含稳定错误码、解释、`agent_hint` 与上下文 |
| `src/verification` | `verify_solution` 残差验证；`estimate_condition_number` 条件数估计；`verify_solution_with_credibility` 三态矛盾判定 |
| `src/solvers` | `solve`，零依赖的稠密参考共轭梯度实现 |

### 结构化诊断

`SolverDiagnostic` 是公开枚举，其 `Report` 载荷包含：

| 字段 | 类型 | 用途 |
| --- | --- | --- |
| `error_code` | `String` | 稳定、可按值分派的错误码，例如 `SINGULAR_PIVOT`、`MAX_ITER_EXCEEDED` |
| `message` | `String` | 面向人类读者的失败解释 |
| `agent_hint` | `String` | 面向 AI Agent 的修复建议 |
| `context` | `Map[String, String]` | 矩阵规模、迭代次数、主元等附加证据 |

错误码围绕四类数值失效组织：

- 维度不一致：`DIMENSION_MISMATCH`、`NON_SQUARE_MATRIX`、`RAGGED_MATRIX`；
- 奇异主元：`SINGULAR_PIVOT`、`BREAKDOWN`；
- 迭代超限：`MAX_ITER_EXCEEDED`；
- 退化输入：`EMPTY_SYSTEM`、`NON_FINITE_INPUT`、`NON_FINITE_RESIDUAL`、`INVALID_TOLERANCE`、`INVALID_MAX_ITERATIONS`。

诊断模块自身不执行矩阵运算，也不判断解是否正确；它只定义失败如何被表达和传递。

### 从残差到矛盾检测

`verify_solution` 只接收 `matrix`、`b` 与 `x`，重新计算：

```text
r = b - Ax
```

它不读取求解器的残差、迭代次数或工作向量。`VerificationReport` 包含：

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `residual_norm` | `Float` | `||b - Ax||` |
| `relative_error` | `Float` | `||b - Ax|| / ||b||`；当 `b` 为零向量时使用绝对残差 |
| `is_valid` | `Bool` | 是否通过默认验证容差 |

默认验证容差为 `1.0e-5`。非方阵、行长不一致、维度不匹配或非有限输入会产生无效报告；
需要具体失败原因时，可调用 `verify_solution_with_diagnostic`。

验证过程不依赖求解器内部状态，因此验证方与求解方可以来自不同实现。只要双方遵守相同的
`A`、`b`、`x` 数据结构，验证器就可以独立检查结果。

`verify_solution` 只检查残差，不判断是否发现矛盾；需要三态矛盾判定结论请使用
`verify_solution_with_credibility`。

### 条件数估计

残差小不等于解准确。对近似解 `x_hat`，一阶相对误差界可以写成：

```text
||x - x_hat|| / ||x||  ≲  kappa(A) * ||b - A x_hat|| / ||b||
```

条件数 `kappa(A)` 是残差与解误差之间的桥梁。`estimate_condition_number(matrix)` 用
幂迭代估计对称正定矩阵的 `lambda_max`；`lambda_min` 则由固定 3 个确定性起点执行两阶段
反幂迭代。第一阶段使用零移位 `sigma_0 = 0` 和最多少量迭代得到粗略估计；第二阶段以该
估计值为基准保留 20% 谱间隔，形成实际非奇异移位 `sigma_1`，再用完整预算精化。最终取
3 个第二阶段结果的最小值，并用 Rayleigh 商与残差 `||Av - lambda v|| / ||v||` 记录诊断
信息。内部稠密线性求解使用双精度和部分主元；没有外部依赖。

幂迭代 / 自适应移位反幂迭代给出的是 `kappa_lower`。它是对条件数本身的下界估计；
`kappa_lower × 相对残差` 不保证是真实误差的单侧上界或下界。**本路径不提供误差界保证**，
仅作为诊断字段，不参与三态判定。

`ConditionEstimate` 包含：

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `kappa` | `Float` | `lambda_max / lambda_min` 的条件数下界估计值 |
| `is_well_conditioned` | `Bool` | 是否在默认阈值 `1.0e6` 内 |
| `estimable` | `Bool` | 是否成功估计 |
| `lambda_max` | `Float` | 最大特征值估计 |
| `lambda_min` | `Float` | 最小特征值估计 |
| `iterations` | `Int` | 最大特征值、两个反幂阶段和全部重启的实际总迭代次数 |
| `converged` | `Bool` | 最小特征值路径是否在预算内于全部起点收敛 |
| `sigma_used` | `Double` | 产生最终 `lambda_min` 的第二阶段实际移位 `sigma_1` |
| `residual` | `Double` | 最终特征对残差 `||Av - lambda v|| / ||v||` |
| `spread` | `Double` | 多起点 `lambda_min` 估计的 `max/min` 离散度 |

输入为空、非方阵、行长不一致、含 NaN/Inf、或非对称时，返回 `estimable = false`，不会
panic。第一阶段最多 50 次迭代，第二阶段最多 200 次；任一阶段、任一重启未收敛，或移位
线性系统过于病态时，返回 `estimable = false` 且 `converged = false`。默认良态阈值
`default_condition_threshold = 1.0e6` 是策略参数，不是定理；可用
`estimate_condition_number_with_threshold` 或 `condition_threshold` 参数调整。

### 三态矛盾判定

`verify_solution_with_credibility(matrix, b, x, inverse_approx?, initial_box?, tolerance?)`

判定对象始终是候选 `x_hat`，不是调用方提供的初始盒。三态谓词按
`docs/verification-contract.md` §「三态谓词」精确定义：

```text
Certified(x_hat)       <=> U(x_hat) <= epsilon
Rejected(x_hat)        <=> L(x_hat) > epsilon
NotVerifiable(x_hat)   <=> not Certified(x_hat) and not Rejected(x_hat)
```

`U` 是候选特定的严格误差上界证书，`L` 是候选特定的严格误差下界证书。边界固定：
`U = epsilon` 接受；`L = epsilon` 不拒绝；两条证书同时成立时失败关闭。初始盒包含
候选、认证框很窄，都不是接受条件；初始盒包含候选只是 Newton 迭代入口的前置条件。

随后严格按以下顺序判定。`judge` 的终态只有 `Proven(Proof)` 与 `NotVerifiable(advice)`；
`Proof` 仅允许候选级 `RefutationCertificate` 与 `EnclosureCertificate`：

1. 输入校验后，先计算与 κ、初始盒均无关的候选误差下界
   `d_lower = next_down(r_lower / ||A||_inf_upper)`。其中 `r_lower` 来自逐行
   `[b_i,b_i] - sum_j [a_ij,a_ij][x_j,x_j]` 的向外舍入区间残差，而不是浮点近似。
   `d_lower` 大于阈值时签发 `RefutationCertificate`，返回 `Proven(Refutation)`；区间残差
   溢出、无效或含 NaN 时保守跳过，不得 panic。
2. 若提供 `initial_box` 且候选位于框内，运行固定 naive Krawczyk：
   - `ProvenBounded(B)`：`U = max_j max(|x_j - B.lower_j|, |x_j - B.upper_j|)`；
     `U` 有限且不超过阈值时签发 `EnclosureCertificate`，返回 `Proven(Enclosure)`；
   - `ProvenContradiction`：只生成盒排除 `advice`，不产生候选判决；
   - 其它结果继续后续路径，不得仅凭认证框窄而接受。
3. Neumann 严格下界计算并记录为 `advice`，不产生终态；严格上界在候选已由端点包围接受时，
   以 `KBoundEnclosure` 证据嵌入同一接受证书，并必须与 naive 接受重放一致。
4. 未提供 `initial_box` 时，从候选自身启动自认证膨胀：`X0 = x ± δ0`，
   `δ0_j = 1e-10 * max(1, |x_j|)`。每轮计算 `K(X)`；`K(X) ⊂ int(X)` 且候选端点误差上界
   不超过阈值时签发 `EnclosureCertificate`。否则围绕 `mid(X)` 膨胀
   `r' = r(1 + 0.1) + δ0`，直到 `Rmax = 1e6` 或 `kmax = 512`。
5. 任何路径无法给出上述两种证明之一，返回 `NotVerifiable(advice)`；不得构造无证书终态。

默认判决链固定为 naive 重放 + 区间残差。affine 后端退出判决链，仅用于审计；B5 冻结
反例修复前不得恢复。

幂迭代得到的是条件数下界，不能单独支撑肯定或否定结论，因此不再参与判定。严格路径
必须区分误差下界与误差上界：同一个单侧标量不能同时用于安全接受和安全拒绝。

| 结论 | 含义 | 适用前提 |
| --- | --- | --- |
| `NoContradictionFound` | 接受（证明门） | 仅当候选级 `EnclosureCertificate` 复核成功；不构成正确性保证 |
| `Rejected` | 拒绝（证明门） | 仅当候选级 `RefutationCertificate` 复核成功 |
| `NotVerifiableFromResidual` | 不可据残差判定 | 无候选级证明；κ、盒矛盾、输入失败与后端附注均落在这里 |

`CredibilityReport` 包含 `verdict`、`residual_norm`、`relative_residual`、
`condition_estimate`、`error_upper_bound`、`reason`、`used_method`、`kappa_upper` 与
`interval_radius`、`certificate`，并在 Krawczyk 候选接受成功时提供
`candidate_distance_upper` 与 `candidate_error_upper`，以及 `advice` 附注字段。
`used_method` 记录诊断来源（`CandidateEnclosure`、`IntervalNewton`、
`StrictKappaUpper` 或 `None`），但只有候选级 `EnclosureCertificate` /
`RefutationCertificate` 能形成终态；`StrictKappaUpper` 的 κ 下界只出现在 advice，κ 上界
只作为 `KBoundEnclosure` 证据嵌入已接受的 `EnclosureCertificate`。`kappa_upper`
记录 Neumann 级数条件数上界；`interval_radius` 记录认证框半宽，
`candidate_distance_upper` 记录候选到最近盒面的诊断距离，`candidate_error_upper`
记录候选到较远盒端点的合成误差上界。`error_upper_bound` 是 Neumann 诊断值，即使出现在
advice 中也不构成终态证明。这些值不是逐元素误差证明。

#### 证书流转

终态判定签发自包含证书，复核器只重算区间乘加、固定 naive Krawczyk 重放和比较，不运行
膨胀、后端选择或回退策略：

```text
判定引擎 ──签发──► Acceptance / Refutation ──复核──► Proven(Proof)
   │                              │
   │                              └─ 伪造字段/端点/阈值/后端标签 ──► false
   ├─ 盒排除见证 ──► advice（只证明“您提供的盒内无解”，非终态）
   └─ NotVerifiable ──► advice（没有候选级结论）
```

覆盖矩阵见 `docs/verification-contract.md` §「证书覆盖矩阵」：

| 终态路径 | 证书类型 | 审计覆盖 |
| --- | --- | ---: |
| 前置免 κ 区间下界拒绝 | `Refutation` | 70 / 70 |
| 候选感知 / 自认证膨胀接受 | `EnclosureCertificate` | 120 / 120 |
| 调用方盒 Newton 矛盾 | 无终态；`BoxExclusionWitness` advice | 42 / 42 |
| κ 严格下界（第二道） | 无终态；`certificate=None` + advice 点名路径 | 终态 0；advice 30 / 30 |
| κ 严格上界（接受侧） | `KBoundEnclosure` 证据嵌入 `EnclosureCertificate`，经 naive 重放 | κ-bound 30 / 30；naive 一致 30 / 30；以 naive 为准降级 0 |
| 无证终态 / 声明错位 | — | 0 / 480；0 / 480 |
| 恶意供盒 × 近真候选 | 无终态 | 误杀 0 / 240 |

#### 失败模式库

失败模式评测使用固定种子、每模式每档 10 例；明显档必须 100% 捕获，近真档必须零误杀：

| 模式 | 错误形态 | 门禁表现 |
| --- | --- | --- |
| 量级漂移 | 解向量整体差 `10^k` | 明显档拒绝 |
| 单分量符号翻转 | 一个分量正负号错误 | 明显档拒绝 |
| 转置混淆 | 用 `Aᵀx=b` 的解冒充原系统解 | 明显档拒绝 |
| 右端项错位 | `b` 分量置换 | 明显档拒绝 |
| 有效数字截断 | 解只保留 `k` 位 | 明显档拒绝 |
| 迭代器假收敛 | `max_iter` 截断的中间解 | 明显档拒绝 |
| 量化管线 | 量化系统解冒充原系统解 | 明显档拒绝 |

当前结果：明显档 `70/70` 捕获，近真档 `0` 误杀，中间档 `0` 拒绝、`50` 例接受、
`20` 例不可验证；`50` 条接受台账全部携带可复核端点证书，违例 `0`。机器生成的完整数字见
`docs/audit-report.md`。

#### 已知边界

1. 区间残差在乘法溢出、无效区间或非有限值时不可用；前置否决门保守跳过，不回退到浮点
   近似残差，也不 panic。
2. 默认判决链是 naive 重放 + 区间残差；affine 后端整体退出判决链，只用于审计。B5 冻结
   反例修复前不得恢复。点/对角矩阵通常没有可回收的区间依赖，收益接近 1。
3. **κ 上界已带证 / κ 下界仍 advisory-only**。κ 上界签署 `KBoundEnclosure` 证据并嵌入既有
   接受证书，仍以 naive 接受重放为准；κ 下界保持 `certificate=None` + advice，拒绝路径
   恒为 0。独立 κ 下界链证书仍需把 Neumann 下界链并入复核器，留待后续阶段。
4. 形式化证明只覆盖无舍入、有界维度的整数骨架；生产 `Float`/IEEE-754 实现（含
   `next_up`/`next_down`）不在证明范围内。
5. 形式化负对照目前只到 timeout 级 `cannot prove`，不是 countermodel 级反例。
6. 共享噪声二维命题 `lim_shared_2sym` 仍是 timeout 级归档；单符号收缩
   `lim_shared_1sym` 可通过，但那是对有界维度限制的重试，不是对核心目标的弱化。

#### 快速上手（签名示意，非最终代码）

```moonbit
let report = @verification.verify_solution_with_credibility(matrix, b, x, tolerance=1.0e-6)
let certificate = report.certificate
let replayable = match certificate { Some(cert) => @verification.verify_certificate(cert, matrix, b, x); None => false }
```

## 适用条件与已知局限

### 本库能做什么
- 用 Gershgorin 圆盘定理给出 κ 的 O(n) **上界**（独立辅助接口）
- 用 Neumann 级数给出 κ 的**严格上界**；κ 上界证据嵌入已证接受包围，终态仍由 `EnclosureCertificate` 承载
- 用区间 Newton / Krawczyk 给出解框的严格包含；盒矛盾作为附注见证
- 无初始盒时从候选自身膨胀认证框，并用候选端点误差证书决定是否接受
- 当候选感知的 Krawczyk 包围证书不超过 τ 时，给出 `NoContradictionFound`
- 当免 κ 区间误差下界证书超过 τ 时，给出 `Rejected`

### 本库不能做什么
- **不能证明解是正确的**
- **不能保证误差上界紧**（Neumann 上界依赖近似逆质量，Gershgorin 上界可能更松）
- 不能处理非 SPD 矩阵（非对称下特征值比不等于奇异值比，主动判为不可判定）
- κ̂_lower 可能低估，**多起点估计一致也不能排除共同遗漏同一特征方向**

### 失效边界
- Neumann 上界要求 `||I - A R||_inf < 1`；收缩条件失败时返回不可验证
- 自认证膨胀在 `Rmax` 或 `kmax` 预算内无法严格包含时返回不可验证，不把扩张失败当作拒绝
- 区间 Newton 的入口需要包含候选解的初始框；无收缩或区间膨胀时返回不可验证。
  最终认证框不要求包含候选，接受由候选到认证框端点的误差证书决定
- 区间残差证书在乘法溢出、无效区间或非有限值时不可用；此时前置否决门保守跳过。
  `residual_norm` 只是诊断展示，不是否决门使用的严格证书
- 谱密集矩阵（λ_{n−1}/λ_n ≈ 1）反幂迭代收敛慢，但该估计只用于诊断
- Gershgorin 上界要求严格对角占优（min(a_ii − R_i) > 0），否则 κ̂_G 判为
  无意义并返回 None
- 移位后矩阵条件数 > 1e8 判移位病态并置未收敛

### 定位
本库是**证伪层 / 矛盾检测层**，不是正确性证明工具。它回答"这个解有没有
明显问题、问题有多大"，不回答"这个解对不对"。

### 参考共轭梯度求解器

`solve` 是固定容差、固定迭代预算的稠密参考实现：

- 相对残差容差：`cg_tolerance = 1.0e-5`；
- 迭代预算：`cg_max_iterations = 1000`；
- 输入类型：`Array[Array[Float]]` 与 `Array[Float]`；
- 适用对象：对称正定系统；
- 迭代前检查维度、矩阵形状和非有限输入；
- 失败时返回 `SolverDiagnostic`，覆盖奇异主元、breakdown、残差失效与预算耗尽；
- 不 panic，不返回包含非有限分量的成功解。

现有测试包含 `2x1` 短列矩阵回归，确认该输入返回 `NON_SQUARE_MATRIX`，不会发生越界访问。

## 零依赖

仓库中不存在 `moon.mod.json`，也不存在 `moon.work`。完整的 `moon.mod` 为：

```text
name = "hp0200/moonbit-iterative-solvers"

version = "0.0.3"

license = "Apache-2.0"

description = "Zero-dependency numerical diagnostics and verification for AI agents in MoonBit."

readme = "README.md"

repository = "https://github.com/hp0200/moonbit-iterative-solvers"

source = "src"
```

该文件不包含 `import`、`deps` 或 `bin-deps`。库内依赖只有：

```text
src/verification ──▶ src/diagnostics
src/solvers      ──▶ src/diagnostics
```

`diagnostics` 不依赖任何包。使用者无需解析或配置额外包，即可在 Wasm 沙箱和 Agent 运行时
中加载本库。

## 快速开始

以下示例假设使用者在 `moon.pkg` 中声明了对应包别名：

```moonbit
import {
  "hp0200/moonbit-iterative-solvers/diagnostics" @diagnostics,
  "hp0200/moonbit-iterative-solvers/solvers" @solvers,
  "hp0200/moonbit-iterative-solvers/verification" @verification,
}
```

### 示例一：求解失败后读取诊断与修复建议

```moonbit
fn solve_and_handle_failure() -> Unit {
  let matrix : Array[Array[Float]] = [[0.0, 0.0], [0.0, 0.0]]
  let b : Array[Float] = [1.0, 2.0]

  match @solvers.solve(matrix, b) {
    Ok(_) => println("unexpected success")
    Err(diagnostic) => {
      let code = @diagnostics.SolverDiagnostic::error_code(diagnostic)
      let hint = @diagnostics.SolverDiagnostic::agent_hint(diagnostic)
      println("error_code = \{code}")
      println("agent_hint = \{hint}")
    }
  }
}
```

零矩阵会触发 `SINGULAR_PIVOT`。Agent 可以直接按 `error_code` 分支，也可以把
`agent_hint` 作为下一步检查或换用直接法的依据。

### 示例二：独立验证已有解

```moonbit
fn verify_existing_solution() -> Unit {
  let matrix : Array[Array[Float]] = [[4.0, 1.0], [1.0, 3.0]]
  let b : Array[Float] = [6.0, 7.0]
  let x : Array[Float] = [1.0, 2.0]

  let report = @verification.verify_solution(matrix, b, x)
  if report.is_valid {
    println("verified: residual_norm=\{report.residual_norm}")
    println("relative_error=\{report.relative_error}")
  } else {
    println("rejected")
  }
}
```

该示例中的 `x` 满足 `A x = b`，因此验证报告应为有效，残差范数为零。

### 示例三：拿到三态结论与误差上界

```moonbit
fn assess_credibility() -> Unit {
  let matrix : Array[Array[Float]] = [[4.0, 1.0], [1.0, 3.0]]
  let b : Array[Float] = [6.0, 7.0]
  let x : Array[Float] = [1.0, 2.0]

  let report = @verification.verify_solution_with_credibility(matrix, b, x)
  let verdict = @verification.CredibilityVerdict::label(report.verdict)
  println("verdict = \{verdict}")
  println("used_method = \{report.used_method.label()}")
  match report.kappa_upper {
    Some(kappa) => println("kappa_upper = \{kappa}")
    None => println("kappa_upper = unavailable")
  }
  match report.error_upper_bound {
    Some(bound) => println("error_upper_bound = \{bound}")
    None => println("error_upper_bound = unavailable")
  }
  println("reason = \{report.reason}")
}
```

对精确解，候选端点误差上界不超过阈值，返回 `NoContradictionFound`，并记录
`used_method = CandidateEnclosure`。该结论仍不构成正确性保证；若区间残差下界证书超过
阈值，函数返回 `Rejected`。Neumann 结果不得单独形成终态：κ 上界只能作为已接受包围的 `KBoundEnclosure` 证据，κ 下界与幂迭代条件数估计只作为诊断附注。

## 架构

```text
src/diagnostics/   数值诊断、错误码与上下文
src/verification/  独立残差验证、条件数估计与三态矛盾判定
src/solvers/       稠密参考共轭梯度
docs/adr/          架构决策记录
```

依赖方向固定为：

```text
src/verification ──▶ src/diagnostics
src/solvers      ──▶ src/diagnostics
```

`diagnostics` 没有依赖；`verification` 只依赖 `diagnostics`；`solvers` 只依赖
`diagnostics`。这三层分离使诊断类型可以被验证器和求解器共享，而不引入矩阵后端。

## 模块说明

### `diagnostics`

职责是定义数值失败的公共表达：`SolverDiagnostic`、错误码、解释、`agent_hint` 和
`Map[String, String]` 上下文。

它无依赖，不执行矩阵乘法、残差计算或求解，也不依赖任何后端状态。

### `verification`

职责是对任意 `(A, b, x)` 三元组独立重算残差 `r = b - Ax`，估计对称正定矩阵的条件数，
并把两者组合成三态矛盾判定结论。

它只依赖 `diagnostics`。验证方与求解方可以是不同实现，因为验证不读取求解器内部状态，
也不需要求解器提供迭代过程；调用方已有的求解器可以直接接入矛盾检测判定。

它不修改输入，也不根据求解器自报的残差给出结论。条件数估计的最大特征值路径只做
矩阵-向量乘；自适应移位路径会在 `verification` 包内部执行带部分主元的双精度稠密线性
求解，但不引入外部矩阵后端。非对称、非方阵、非有限或退化输入返回 `estimable = false`。

### `solvers`

职责是提供一个可运行的参考共轭梯度实现，用于展示失败如何映射为诊断，以及结果如何交给
独立验证器检查。

它只依赖 `diagnostics`。实现面向稠密、对称正定系统，使用固定容差与固定迭代预算；不负责
稀疏存储、预条件、性能优化或其它算法。

## 后端支持

| 目标 | 状态 |
| --- | --- |
| `wasm-gc` | `moon test --target wasm-gc` 为 25/25 通过 |
| `js` | `moon test --target js` 为 25/25 通过 |
| `native` | CI 已在 Linux runner 上将 native 纳入构建矩阵；`moon check --target native` 通过 |

在 Windows 本机执行 native 测试时，需要安装 MSVC Build Tools 的 C++ 工作负载与 Windows SDK。
`moon` 会自动查找 `cl.exe` 或 `clang-cl.exe`，无需从 Developer Command Prompt 启动。

## 验证与测试

当前已验证的命令与结果：

| 命令 | 结果 |
| --- | --- |
| `moon fmt` | 干净 |
| `moon check --target all` | 通过 |
| `moon test --target wasm-gc` | 25 个测试通过，0 个失败 |
| `moon test --target js` | 25 个测试通过，0 个失败 |
| `moon check --target native` | 通过 |

CI 配置位于 `.github/workflows/ci.yml`，其中 native 已包含在 Linux runner 的构建矩阵中。

测试覆盖诊断字段与上下文、有效与无效验证、NaN 输入、维度与矩阵形状错误、共轭梯度
收敛后的独立验证、奇异主元、`2x1` 短列矩阵回归，以及条件数估计、自适应移位、移位病态
检测、三态矛盾判定、病态/非对称/退化边界。

## 设计决策

零依赖诊断引擎的决策记录在
`docs/adr/0007-zero-dependency-diagnostic-engine.md`。该决定取代 ADR-1 至 ADR-6；
后者描述早期稀疏求解器架构，仅作为历史记录保留。条件数估计与三态矛盾判定仍使用内置数组、
`Float`/`Double` 和循环，不引入矩阵后端或外部依赖。

## 设计边界

本库不实现新的数值算法。`solvers` 中的共轭梯度与 `verification` 中的幂迭代/反幂迭代
都是教科书算法的参考实现，不声称算法创新。

本库不追求求解性能，定位是求解之外的诊断、验证与矛盾检测层，不进行求解速度比较。

结构化错误返回是 MoonBit 语言已有的能力。本库的贡献在于数值失效领域的错误分类、
稳定的错误码契约、面向 Agent 的可执行修复建议，以及“残差能否支撑矛盾判定”的判定层。

本库不实现稀疏矩阵存储、格式转换、预条件、BiCGSTAB、GMRES、FFI 或 wasm/js 导出层。
它与 sparse-math、floating 等项目的职责不同，不替代这些项目，也不评价其能力。

## 与现有 CG / 错误处理库的分工

MoonBit 生态中已有提供共轭梯度、结构化错误和残差范数的库。本项目不重复造这些基础
能力，也不以性能或算法数量作为竞争项：

- 如果调用方已有 CG、GMRES 或其它求解器，仍可把 `(A, b, x)` 交给
  `verify_solution_with_credibility`，由本库独立重算残差、估计条件数并给出三态结论。
- `SolverDiagnostic` 只定义数值失效的公共表达；求解器自身仍负责产生错误。
- `solve` 是用于跑通闭环的参考实现，不是本库的主要价值。

本项目的增量在于“残差能否支撑矛盾判定结论”的判定层：只有候选级端点包围证书支撑
`NoContradictionFound`；只有候选级区间残差下界证书触发 `Rejected`。κ 上界证据、盒矛盾与仿射后端
都无法决定时，明确降级为附注与不可判定，而不是把残差通过当作最终结论。

## 贡献

修改本库时请保持零依赖、三模块结构和上述依赖方向。提交前建议运行：

```bash
moon fmt
moon fmt --check
moon check --target all
moon test --target wasm-gc
moon test --target js
```

在 Windows 本机执行 native 测试前，请确认 MSVC Build Tools 与 Windows SDK 已安装。更新
数值错误语义时，应同时补充对应的诊断测试和验证测试。

## 变更记录

### Unreleased

- 新增 `judge(A, b, x_hat, tol)` 证明门：终态只允许 `Proven(RefutationCertificate)` 或 `Proven(EnclosureCertificate)`；κ 上界以 `KBoundEnclosure` 证据嵌入接受证书，κ 下界、调用方盒矛盾与 affine 后端降级为 `NotVerifiable` + `advice`。
- 新增终态判定自包含证书与最小复核器 `verify_certificate`；接受证书以双盒见证做候选端点复核，拒绝证书重放区间残差下界，伪造输入不得通过。
- 新增 `estimate_condition_number` / `ConditionEstimate`，用幂迭代估计对称正定矩阵条件数。
- 扩展 `ConditionEstimate`，增加多起点收敛、移位、最终残差与离散度诊断字段。
- 新增 `verify_solution_with_credibility` / `CredibilityReport`，提供三态矛盾判定结论与严格验证方法字段。
- 新增候选感知的 Krawczyk 包围接受证书与 `CandidateEnclosure` 方法标签；认证框窄本身不再足以接受。
- 将前置免 κ 否决门的浮点残差升级为向外舍入的区间残差下界证书；证书不可用时保守跳过。
- 重写矛盾判定优先级：候选级 `EnclosureCertificate` / `RefutationCertificate` 决定终态；κ 与盒矛盾只作 advice。
- 为最小特征值反幂迭代加入两阶段自适应移位，并对超过 `1.0e8` 的移位条件数标记未收敛。
- 保留 `verify_solution`、`VerificationReport` 与既有求解器 API 不变。

### 0.0.2

- 完成零依赖重构，移除外部依赖、旧求解器、预条件、workspace、wasm 占位、examples 与 `moon.work`。
- 源码收敛为 `diagnostics`、`verification`、`solvers` 三个模块。
- 提供结构化诊断、独立残差验证和稠密参考共轭梯度实现。
- CI 在 Linux runner 上将 native 纳入构建矩阵。

## 许可证

Apache-2.0，见仓库根目录 `LICENSE`。

## Roadmap

以 Lanczos 三对角化替代幂迭代路径。由 Cauchy 交错定理，k 步 Lanczos
三对角矩阵 T_k 的特征值与 A 的特征值严格交错，λ_min(T_k) ≥ λ_min(A)
给出 λ_min 的**严格上界**，与幂迭代下界夹逼可得 κ 的双侧区间。
需配合完整重正交化以避免有限精度下的正交性丢失与鬼态。
