# ADR-0010：判决即证明

## Status

Accepted, 2026-12-10.

## Context

2026-12-10 的 P1 翻转解决了一个结构性问题：旧适配层仍允许调用方从
`NoContradictionFound`、`Rejected` 与 `NotVerifiableFromResidual` 三个名字中取得结论，
其中前两个名字可能在没有候选级证书时被构造。这个问题不是文案问题，而是可信边界问题：
调用方可以把一个没有证明的数值观察当成终态。

已有的候选误差下界、认证盒、Newton 矛盾与 κ 诊断仍然有用，但它们各自证明的对象不同。
候选下界证书证明候选误差超过容差；接受证书证明候选到认证盒端点的上界不超过容差；
调用方盒的 Krawczyk 矛盾只证明“该盒内无解”，不证明候选误差超限；κ 严格下界仍是
advisory-only，κ 严格上界作为 `KBoundEnclosure` 证据嵌入可重放接受证书。把这些结果混在
同一个无类型结论里，正是旧问题的来源。

P1 的承重墙因而是类型层：`judge` 返回 `Judgment`，而 `Judgment` 只有
`Proven(Proof)` 与 `NotVerifiable(JudgmentAdvice)` 两种构造；`Proof` 只有
`Refutation(RefutationCertificate)` 与 `Enclosure(EnclosureCertificate)` 两种构造。
没有第三种终态通道，也没有“先下结论、后补证书”的入口。

## Decision

### 判决入口

`judge(A, b, x̂, tol)` 只返回以下两种形状之一：

- `Judgment::Proven(Proof)`：终态结论由候选绑定的证明对象承载。
- `Judgment::NotVerifiable(JudgmentAdvice)`：没有可签发的候选级证明，只有附注。

### 拒绝的唯一来源

拒绝只来自 `Refutation(RefutationCertificate)`。该证书固定声明候选误差下界
`d_lower > tol`，签发前由固定 naive 重放复核；复核成功后才是 `Proven(Refutation(...))`。
如果没有可用证书、证书重放失败、区间残差不可用或输入失败，只能落入
`NotVerifiable(JudgmentAdvice)`。

### 接受的唯一来源

接受只来自 `Enclosure(EnclosureCertificate)`。该证书固定声明认证包围包含真解，并且候选
到包围端点的误差上界不超过容差；签发前由固定 naive 重放复核。认证盒很窄、初始盒包含
候选、调用方盒内的 Krawczyk 矛盾都不是接受条件。

### 盒级结论与 κ 的定位

调用方提供的盒内 Krawczyk 矛盾只作为 `BoxExclusionWitness` 附注，文案必须说明它只证明
“您提供的盒内无解”，不构成对候选的判定。κ 严格下界一律是 `NotVerifiable` 加 advice，
不得产生 `Proven`；κ 严格上界不形成第三终态通道，只把 `KBoundEnclosure` 证据嵌入既有
接受证书，并须通过 naive 重放。仿射后端只作为 advisory-only 的更紧包围与审计对象；
证明链固定 naive 重放。

### 构造性约束

任何路径都不得构造无证明终态。实现可以计算更多诊断、更紧的包围或更多附注，但这些量
只能改变 advice 的说明，不能绕过 `Proof` 的两种构造。证书发不出来的结论，系统里不允许
存在。

## Consequences

### 得到的性质

- 终态结论可以被第三方复核，而不是要求第三方信任判定引擎的内部状态。
- 拒绝与接受都绑定候选 `x̂`，不再把“盒内无解”或“盒很窄”偷换成候选结论。
- `NotVerifiable` 成为诚实的失败关闭出口；它没有证书，也没有候选级判决。

### 放弃的东西

- κ 严格下界保持 `certificate=None` + advice，拒绝路径恒为 0；κ 严格上界已带
  `KBoundEnclosure` 证据，但只是嵌入既有接受证书，独立 κ 下界链证书仍留待后续阶段，
  因为把 Neumann 下界链并入复核器会显著扩大可信计算基。
- 仿射后端不进入判决链，只保留 advisory-only 与 A/B 审计收益；证明链永远以 naive
  重放为准。
- 调用方盒矛盾不产生候选级拒绝；它只是可复核的盒排除见证。
- 形式化 proof 包只覆盖无舍入、有界维度的整数骨架，不覆盖生产 Float/IEEE-754 实现；
  `moon prove` 产物是 transcript 镜像，需要 Z3 5.5.0，不进生产 CI。模型与实现的对应
  关系仍是后续工作。

### 代价

判定引擎比“返回一个布尔值”更大，证书和复核器也必须一起维护。接受率与覆盖率以真实
可签发证书为准；不能为了数字好看恢复未证明通道。审计表出现变差的行时必须如实记录，
而不是放宽阈值或改判定语义。

## Validation

本节只引用可以被一条 PowerShell 命令重放的证据。所有审计行号指向
`docs/audit-report.md` 当前的机器生成表；命令均以 `$LASTEXITCODE` 判定退出码。

### 性质一：判决即证明

终态只有 `Proof` 或 `NotVerifiable`；审计计数为
`unproven_terminal=0 / misaligned_paths=0（cases=480）`。

- 审计锚点：`docs/audit-report.md:122`（`unproven_terminal`，0/480）与
  `docs/audit-report.md:123`（`misaligned_paths`，0/480）。
- 复现命令（固定语料，无 RNG 种子）：

```powershell
moon test src/verification/judgment_test.mbt --no-parallelize --filter "judge terminal*"
if ($LASTEXITCODE -ne 0) { throw "judgment anchors failed" }
```

期望输出包含 `unproven_terminal=0` 与 `misaligned_paths=0`。期望退出码：
`$LASTEXITCODE == 0`。

### 性质二：包围有效性

仿射 advisory 与 naive sound hull 在共享符号、`Aᵏ` 连乘和随机结构语料下零漏包；
`product 10,000,000/0`、`power 100,000/0`、`fallback_active=1779`，且
`B5 frozen_outside=false`。B5 回归命令输出的总样本数为 `10,500,000`。

- 审计锚点：`docs/audit-report.md:126`（语料族相关符号）、
  `docs/audit-report.md:132`（仿射有效性）、`docs/audit-report.md:133`（clip 退化与
  `fallback_active=1779`）、`docs/audit-report.md:137`（B5 旧命中回归与
  `outside=false`）。
- 复现命令一（AA product/power；种子 `2026120905`、`2026121001`）：

```powershell
moon test src/verification/affine_adversarial_test.mbt --no-parallelize --filter "AA *"
if ($LASTEXITCODE -ne 0) { throw "AA corpus failed" }
```

期望关键字：`AA product samples=10000000 hits=0` 与 `AA power samples=100000 hits=0`。

- 复现命令二（B5 冻结夹具；种子 `2026128713`）：

```powershell
moon test src/verification/rejection_regression_test.mbt --no-parallelize --filter "B5*"
if ($LASTEXITCODE -ne 0) { throw "B5 regression failed" }
```

期望关键字：`B5 frozen counterexample ... outside=false` 与 `B5 totals samples=10500000 hits=0`。期望退出码：两条命令均为 `$LASTEXITCODE == 0`。

### 性质三：残差有显式余量

残差上界链显式乘 `(1+ε)`，`ε` 由 `γ_n` 向上舍入推导而不是手调。B6 的结果为
`B6 checked=145`、`undercounts=0`、`margin_violations=0`、`explicit=true`；独立
WP-3 语料给出 `independent_checked=1000` 与 `unrounded_undercounts=513`，说明直接
转 Float 确实会低估，余量确实在起作用。

- 审计锚点：`docs/audit-report.md:134`。该行同时承载 `undercounts=0`、
  `margin_violations=0`、`explicit_margin_cases=145`、`unrounded_undercounts=513`、
  `explicit=true` 与 `independent_checked=1000`。
- 复现命令一（B6；种子 `2026120907`）：

```powershell
moon test src/verification/rejection_regression_test.mbt --no-parallelize --filter "B6*"
if ($LASTEXITCODE -ne 0) { throw "B6 residual margin failed" }
```

期望关键字：`B6 checked=145`、`undercounts=0`、`margin_violations=0`、
`explicit_margin_cases=145`。

- 复现命令二（WP-3；种子 `2026121101`）：

```powershell
moon test src/verification/affine_residual_margin_test.mbt --no-parallelize
if ($LASTEXITCODE -ne 0) { throw "WP-3 residual corpus failed" }
```

期望关键字：`ARM corpus checked=1000 unrounded_undercounts=513 margin_violations=0`。
期望退出码：两条命令均为 `$LASTEXITCODE == 0`。

### κ-bound 验收证据

P5 的 κ 上界证据以 `KBoundEnclosure` 嵌入既有接受证书；κ 下界的拒绝路径恒为 0。
审计锚点：`docs/audit-report.md:116`、`docs/audit-report.md:117`、
`docs/audit-report.md:118`、`docs/audit-report.md:119`、`docs/audit-report.md:120`、
`docs/audit-report.md:121`；判决与语料行：`docs/audit-report.md:124`、
`docs/audit-report.md:147`。固定审计种子 `2026121002`。

```powershell
moon test src/verification/kappa_bound_test.mbt src/verification/kappa_lower_advisory_test.mbt src/verification/kappa_boundary_test.mbt --no-parallelize
if ($LASTEXITCODE -ne 0) { throw "kappa boundary corpus failed" }
```

期望关键字：`WP-G kappa_upper`、`WP-H verdict=NotVerifiableFromResidual`、
`WP-I boundary checked=8 violations=0`、`NC-KAPPA counterexample-level replayable=4/4`。
退出码：`$LASTEXITCODE == 0`。

### 边界

- 形式化 proof 包是 `moon prove` transcript 镜像，不是生产 Float 模型；需要 Z3 5.5.0，
  不进生产 CI。
- **κ 上界已带证 / κ 下界仍 advisory-only**。κ 上界以 `KBoundEnclosure` 证据嵌入既有
  接受证书并通过 naive 接受重放；κ 下界保持 `certificate=None` + advice，类型上不可达 `Rejected`。
- 仿射后端是 advisory-only；与 naive 不一致时以 naive 重放为准。
- 调用方盒矛盾只产生 `BoxExclusionWitness` 附注，不产生候选级拒绝证书。
- 模型与实现的对应关系是后续工作，不由整数骨架的 proof goal 自动推出；逐包计数见
  `docs/audit-report.md:147`。

Validation 的每次复现都必须以 `$LASTEXITCODE == 0` 结束；若审计表数字发生变化，以测试
输出为准修改本 ADR，不以文本反向修改测试或阈值。

Superseded in part by ADR-0011
