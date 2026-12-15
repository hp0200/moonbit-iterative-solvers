# 申报书第五节可重放底稿

本仓库内没有申报书正文，因此本文件作为第五节的回填底稿：每一封驳回都按
“驳回要点 → 机器事实 → 审计表锚点 → PowerShell 复现命令与种子 → 剩余边界”排列。
所有命令都在仓库根目录执行；所有数字都绑定 `docs/audit-report.md` 的机器生成行。

## 驳回一：仿射不健全 / 可能漏报

- **驳回要点（案卷转述）**：仿射包围存在反例，不能把“更紧”当成 sound；必须先解释
  B5 旧命中（冻结夹具 `2026128713`），再谈是否启用。
- **机器事实**：旧 clip 交集内缩已隔离；仿射包围只在 `hull_safe` 通过时参与终态判决，
  naive sound hull 只允许放宽、不允许裁掉真值。共享符号、`Aᵏ` 连乘和随机结构语料合计
  `10,500,000` 样本，`0 命中`；`product 10,000,000/0`、`power 100,000/0`、
  `fallback_active=1779`，`B5 frozen_outside=false`。旧命中夹具永久保留，当前实现已将其包围。
- **审计表**：`docs/audit-report.md` §3「机器生成审计表」板块 5「仿射后端与数值稳健性」——
  `仿射 product 命中` / `仿射 power 命中` / `结构样本数` 行（相关符号语料族与 0 命中）、
  `fallback_active` / `safe_hull_fallback` / `raw_width_misses` 行（`fallback_active=1779` 与 clip 退化）、
  `B5 旧命中回归` 行（B5 `outside=false` 与永久夹具）。
- **复现命令 / 种子**：product `2026120905`、power `2026121001`、B5 冻结夹具
  `2026128713`。

```powershell
moon test src/verification/affine_adversarial_test.mbt --no-parallelize --filter "AA *"
if ($LASTEXITCODE -ne 0) { throw "AA corpus failed" }
moon test src/verification/rejection_regression_test.mbt --no-parallelize --filter "B5*"
if ($LASTEXITCODE -ne 0) { throw "B5 regression failed" }
```

期望关键字：`AA product samples=10000000 hits=0`、`AA power samples=100000 hits=0`、
`B5 frozen counterexample ... outside=false`、`B5 totals samples=10500000 hits=0`。
两条命令都必须以 `$LASTEXITCODE == 0` 结束。
- **剩余边界**：仿射默认参与判决，但只在 `hull_safe`（有限、有序、不越出 naive 组件）通过时
  采用；证书重放固定 naive，两者不一致时以 naive 为准（证书标 `Fallback`）。这里回答的是
  “不漏报”，不是“仿射已经成为证明后端”。B5 旧命中只由冻结夹具与上述零命中语料解释，
  旧 clip 不得恢复。

## 驳回二：残差没有显式余量

- **驳回要点（案卷转述）**：二次残差吸收没有可见的 `(1+ε)` 安全带，Float 求和可能低估；
  只报 0 violations 不足以证明余量存在。
- **机器事实**：残差上界链显式乘 `(1+ε)`，`ε` 由 `γ_n` 向上舍入推导，不是手调常数。
  B6 给出 `B6 checked=145`、`undercounts=0`、`margin_violations=0`、`explicit=true`；
  独立 WP-3 语料给出 `checked=1000`，并记录 `unrounded_undercounts=513`，证明直接转
  Float 确实会低估、余量确实被使用。
- **审计表**：`docs/audit-report.md` §3「机器生成审计表」板块 5「仿射后端与数值稳健性」
  `残差余量（B6 seed=2026120907）` 与 `WP-3 残差余量配套负对照（seed=2026121101）` 行
  （`undercounts=0`、`margin_violations=0`、`explicit_margin_cases=145`、
  `unrounded_undercounts=513`、`explicit=true`、`independent_checked=1000`）。
- **复现命令 / 种子**：B6 `2026120907`、WP-3 `2026121101`。

```powershell
moon test src/verification/rejection_regression_test.mbt --no-parallelize --filter "B6*"
if ($LASTEXITCODE -ne 0) { throw "B6 residual margin failed" }
moon test src/verification/affine_residual_margin_test.mbt --no-parallelize
if ($LASTEXITCODE -ne 0) { throw "WP-3 residual corpus failed" }
```

期望关键字：`B6 checked=145`、`undercounts=0`、`margin_violations=0`、
`explicit_margin_cases=145`、`ARM corpus checked=1000 unrounded_undercounts=513`。
两条命令都必须以 `$LASTEXITCODE == 0` 结束。
- **剩余边界**：显式余量覆盖生产 Float 残差吸收路径；形式化 proof 包只证明整数骨架，
  不自动证明 IEEE-754 实现。`γ_n` 的向上舍入推导仍是生产侧证据，模型与实现的对应关系
  留后续工作。

## 驳回三：存在无证判决

- **驳回要点（案卷转述）**：旧接口可以让盒矛盾、κ 诊断或窄盒间接产生终态，调用方无法
  区分“已证明”与“只是没发现矛盾”。
- **机器事实**：`judge` 的类型只有 `Proven(Proof)` 与 `NotVerifiable(advice)`；`Proof`
  只有候选级 `RefutationCertificate` 与 `EnclosureCertificate`。480 例固定不变量语料给出
  `unproven_terminal=0`、`misaligned_paths=0`、`cases=480`；恶意供盒 240 例误杀 0。
  调用方盒矛盾降级为 `BoxExclusionWitness` 附注；**κ 上界带证；κ 下界只附证、不触发拒绝**：
  κ 上界以 `KBoundEnclosure` 证据嵌入既有接受证书并经 naive 重放；κ 下界以
  `KappaLowerCertificate` 接入 `AcceptanceCertificate.kappa_lower`，只附证据、不触发
  `Rejected`，拒绝侧零改动，拒绝路径恒为 0。
- **审计表**：`docs/audit-report.md` §3「机器生成审计表」板块 2「证书完整性」（κ 严格下界
  行、κ 上界带证接受 `KBoundEnclosure` 行）、板块 3「核心不变量（铁律）」
  （`unproven_terminal` 0/480、`misaligned_paths` 0/480、恶意供盒 240 例、误杀 0）；
  κ 边界、κ 负对照与 κ 语料见 §6「复现附录 A–G」B（语料族）与 F（负对照与边界）。
- **复现命令 / 种子**：judgment 480 例固定语料，无 RNG 种子；κ 子族固定种子 `2026121002`。

```powershell
moon test src/verification/judgment_test.mbt --no-parallelize --filter "judge terminal*"
if ($LASTEXITCODE -ne 0) { throw "judgment anchors failed" }
moon test src/verification/kappa_bound_test.mbt src/verification/kappa_lower_advisory_test.mbt src/verification/kappa_boundary_test.mbt --no-parallelize
if ($LASTEXITCODE -ne 0) { throw "kappa evidence failed" }
```

期望关键字：`judgment-invariants|cases=480|...|unproven_terminal=0|misaligned_paths=0`、
`WP-G kappa_upper`、`WP-I boundary checked=8 violations=0`、`NC-KAPPA counterexample-level replayable=4/4`。
两条命令都必须以 `$LASTEXITCODE == 0` 结束。
- **剩余边界**：κ 上界带证；κ 下界以 `KappaLowerCertificate` 接入
  `AcceptanceCertificate.kappa_lower`，只附证据、不触发 `Rejected`，拒绝侧零改动；
  `BoxExclusionWitness` 只是盒排除见证，不支撑对候选的拒绝。这里回答的是“不存在无证终态”，
  不是“所有诊断路径都已证书化”。
