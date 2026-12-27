# 数值诊断、验证与证伪层

[![MoonBit CI](https://github.com/hp0200/moonbit-iterative-solvers/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/hp0200/moonbit-iterative-solvers/actions/workflows/ci.yml)
[![mooncakes](https://img.shields.io/badge/mooncakes-v0.0.4-green)](https://mooncakes.io/docs/#/hp0200/moonbit-iterative-solvers)

**面向 AI Agent 的零依赖 MoonBit 数值诊断与证伪层**：不证明解是对的，只判定一个数值结果能不能信。

`hp0200/moonbit-iterative-solvers` · v0.0.4 · Apache-2.0 · 零依赖 · MoonBit · CI 全绿

> 仓库标识 `moonbit-iterative-solvers` 是初版遗留命名；当前职责已收敛为诊断、验证与证伪层，
> 命名保留以维持已发布包名与提交历史的连续性。

## 三条承重性质

每条都由机器生成、可重放。数字取自
`audit/snapshots/snapshot-2026-12-15.txt`（137 行，幂等），正文见
`docs/audit-report.md` §3「机器生成审计表」。

| 性质 | 关键指标 | 审计锚点 |
| --- | --- | --- |
| **判决即证明** | `unproven_terminal = 0/480`、`misaligned_paths = 0/480` | 板块 3「核心不变量」 |
| **包围有效性** | product `10000000/0`、power `100000/0`、`fallback_active = 1779`、B5 `outside = false` | 板块 5「仿射后端与数值稳健性」 |
| **残差显式余量** | `undercounts = 0`、`margin_violations = 0`、`explicit_margin_cases = 145`、`unrounded_undercounts = 513` | 板块 5「仿射后端与数值稳健性」 |

一句话版本：

1. **判决即证明**——终态只有 `Proven(Proof)`（候选级 `RefutationCertificate` 或
   `EnclosureCertificate`）与 `NotVerifiable(advice)`；`NotVerifiable` 永不携带证书。
2. **包围有效性**——naive sound hull 是基线；仿射只在 `hull_safe` 通过（有限、有序、
   不越出 naive 组件）时才参与终态判决，证书重放固定 naive，不一致以 naive 为准。
3. **残差显式余量**——残差上界链显式乘 `(1+ε)`，`ε` 由 `γ_n` 向上舍入推导，不是手调常数。

重放（覆盖三块审计表）：

```bash
moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'
```

各板块的生成命令、种子与期望关键字写在 `docs/audit-report.md` §6「复现附录 A–G」。

## 为什么需要它

AI Agent 正在大量生成数值代码，并把求解器、矩阵运算和误差判断组合进自动化流程。
这些代码的失败往往是静默的：`NaN` 被继续参与运算，迭代不收敛却返回中间值，维度不一致
仍被当作可执行。仅返回一个数组或一个布尔值，无法说明失败发生在哪里，也无法告诉 Agent
下一步该查什么。

本库提供的是**证伪层**：把数值失败变成结构化诊断，独立重算残差，再把“残差能否支撑结论”
做成三态分派。残差小不等于解准确（病态矩阵上极小残差可对应很大解误差），所以本库不把
“残差通过”当成“结果可信”，而是要求候选级证书。

## 核心概念：三态谓词与证书流转

判定对象始终是候选 `x̂`，不是调用方提供的初始盒：

```text
Certified(x̂)  <=>  U(x̂) <= ε      // 候选级包围上界证书
Rejected(x̂)   <=>  L(x̂) >  ε      // 候选级误差下界证书
NotVerifiable <=>  其余            // 永不携带证书
```

```moonbit
pub(all) enum Judgment {
  Proven(Proof)                // Proof = Refutation(RefutationCertificate)
                               //       | Enclosure(EnclosureCertificate)
  NotVerifiable(JudgmentAdvice) // 只有 advice，没有证书
}
```

```text
判定引擎 ──签发──► AcceptanceCertificate / RefutationCertificate ──verify_certificate──► Proven(Proof)
   │
   ├─ 调用方盒矛盾 ──► BoxExclusionWitness  （advice，只说明“该盒内无解”）
   └─ 其余          ──► NotVerifiable(advice)（κ 诊断、输入失败、膨胀失败）
```

- `AcceptanceCertificate` 携带候选端点误差上界，并可嵌入 `KBoundEnclosureCertificate`
  （κ 上界证据）与 `KappaLowerCertificate`（κ 下界证据）；两者都只附证，不改变判决。
- `AcceptanceCertificate` 还可携带可选字段 `affine_image : IntervalVector?`（仿射带证对账字段）；
  复核器只做 O(n) `hull_safe(affine, naive_image)` 对账，不一致失败关闭，签发失败不翻 verdict，拒绝侧零改动。
- `RefutationCertificate` 由区间残差下界 `d_lower > threshold` 签发。
- 复核器 `verify_certificate` 只重算区间乘加、固定 naive Krawczyk 重放与比较，
  不运行膨胀、后端选择或回退策略。

谓词的精确定义、证书覆盖矩阵与类型层无证终态禁令见
`docs/verification-contract.md` §「三态谓词」与 §「证书覆盖矩阵」。

## 模块与架构

```text
src/diagnostics/    SolverDiagnostic、稳定错误码、agent_hint、context
src/verification/   verify_solution、estimate_condition_number、judge、verify_certificate
src/solvers/        稠密参考共轭梯度 solve（固定容差、固定预算）
proofs/affine/      独立证明模块（.mbtp 整数骨架与位模式桥接），不被生产模块依赖
```

依赖方向固定：

```text
src/verification ──▶ src/diagnostics
src/solvers      ──▶ src/diagnostics
```

`diagnostics` 不依赖任何包；根目录 `moon.mod` 不含 `import`、`deps` 或 `bin-deps`，根模块
不使用 `moon.work`（`examples/moon.work` 仅用于自带示例工作区的本地联调）。
`proofs/affine` 有独立的 `moon.mod`，只用于形式化证明。

### 结构化诊断

`SolverDiagnostic` 是公开枚举，`Report` 载荷包含 `error_code`、`message`、`agent_hint`
与 `Map[String, String]` 的 `context`。错误码围绕四类数值失效组织：维度
（`DIMENSION_MISMATCH`、`NON_SQUARE_MATRIX`、`RAGGED_MATRIX`）、奇异主元
（`SINGULAR_PIVOT`、`BREAKDOWN`）、迭代超限（`MAX_ITER_EXCEEDED`）、退化输入
（`EMPTY_SYSTEM`、`NON_FINITE_INPUT`、`NON_FINITE_RESIDUAL`、`INVALID_TOLERANCE`、
`INVALID_MAX_ITERATIONS`）。诊断模块自身不执行矩阵运算。

### 独立验证与条件数

`verify_solution(matrix, b, x)` 只接收三元组，独立重算 `r = b - Ax`，不读取求解器的
残差、迭代次数或工作向量；默认容差 `1.0e-5`。`estimate_condition_number` 用幂迭代与
两阶段自适应移位反幂迭代给出 `kappa_lower` 估计与诊断字段——它是诊断值，不参与判定。

## 安装

本库发布在 mooncakes.io。在已有 MoonBit 项目的根目录执行：

```bash
moon add hp0200/moonbit-iterative-solvers@0.0.4
```

也可在 `moon.mod` 中直接声明依赖：

```text
import {
  "hp0200/moonbit-iterative-solvers@0.0.4",
}
```

## 快速开始（签名示意，非最终代码）

```moonbit
import {
  "hp0200/moonbit-iterative-solvers/diagnostics" @diagnostics,
  "hp0200/moonbit-iterative-solvers/solvers" @solvers,
  "hp0200/moonbit-iterative-solvers/verification" @verification,
}
```

求解失败时读诊断：

```moonbit
match @solvers.solve([[0.0, 0.0], [0.0, 0.0]], [1.0, 2.0]) {
  Ok(_) => println("unexpected success")
  Err(diagnostic) => {
    println(@diagnostics.SolverDiagnostic::error_code(diagnostic))   // SINGULAR_PIVOT
    println(@diagnostics.SolverDiagnostic::agent_hint(diagnostic))
  }
}
```

独立验证残差：

```moonbit
let report = @verification.verify_solution([[4.0, 1.0], [1.0, 3.0]], [6.0, 7.0], [1.0, 2.0])
println(report.is_valid)             // true
println(report.residual_norm)
```

三态判决与证书重放：

```moonbit
let matrix = [[4.0, 1.0], [1.0, 3.0]]
let b = [6.0, 7.0]
let x = [1.0, 2.0]
let report = @verification.verify_solution_with_credibility(matrix, b, x)
println(@verification.CredibilityVerdict::label(report.verdict))
match report.certificate {
  Some(cert) => println(@verification.verify_certificate(cert, matrix, b, x))
  None => println(report.reason)
}
```

## 运行示例

仓库自带最小可运行示例 `examples/main`，演示公开 API 的端到端流程：
求解 → 独立残差验证 → 条件数估计 → 三态可信度判决。

```bash
cd examples
moon run main
```

示例会打印两个线性系统的实际输出，包括 `residual_norm`、`is_valid`、`kappa` 与 `verdict`（三态结论）等字段；数字均由本地运行产生，不依赖外部服务。

## 当前状态与 CI

CI 位于 `.github/workflows/ci.yml`，三个 job：

- `check (wasm-gc / js / native)`：`moon check` 与 `moon test` 三目标矩阵；
- `format`：`moon fmt --check`；
- `formal-verify (ubuntu-latest)`：下载官方 Z3 发行包（优先 `z3-5.5.0`，glibc 过旧回退
  `z3-5.4.1`），在 `proofs/affine` 生成 `why3.ci.conf`，按白名单逐包 `moon prove`（超时
  120 秒），循环不因单包失败提前退出，最后汇总；`proofs/affine/_build/verif/**/*.proof.json`
  作为 Actions artifact 归档。

夜间任务 `.github/workflows/nightly.yml` 跑扩充语料。测试计数以 CI 与
`docs/audit-report.md` 为准；审计快照在 `audit/snapshots/snapshot-2026-12-15.txt`（137 行），
生成器为 `src/verification/audit_master_test.mbt`，两跑逐行一致（`idempotent_rows=102`）。

审计表第 45 行记录仿射带证对账（`hull_safe`）：签发 27/27、附证 27/27、缺失 0、重放 27/27、
naive 一致 27/27、收紧 27/27、拒绝 0、负对照 9/9 拒。

形式化侧：`proofs/affine/src` 现为 19 个包目录——12 个非负包 + 7 个 `neg_*` 负对照。审计
快照 §4 记录 8 个包 **21 条 goal** 全部 `proved`（另有 `lim_shared_1sym` 2/2）；
`next_up_bridge`（7 条 lemma，位模式桥接）仍在 `formal-verify` 白名单；2026-12-15 新增
`float_hull_bridge`（4 条 lemma：低位/高位端点外扩不内缩、残差余量整数缩放单调），
已纳入 `formal-verify` 白名单。

## 已知边界与如实声明

| 主题 | 现状 |
| --- | --- |
| κ 上界 | `KBoundEnclosureCertificate` 嵌入 `AcceptanceCertificate`，须与 naive 接受重放一致（30/30，以 naive 为准降级 0） |
| κ 下界 | `KappaLowerCertificate` 接入 `AcceptanceCertificate.kappa_lower`；接受侧闭合，只附证据，拒绝侧零改动，不产生终态 |
| 仿射后端 | 默认 `KrawczykBackend::Affine`，仅在 `hull_safe` 通过时参与终态判决；证书重放固定 naive，不一致时以 naive 为准并记 `Fallback`。形态 B 已落地 `affine_image` 带证对账：27/27 一致且收紧，9/9 反例负对照拒绝，拒绝侧零改动 |
| 调用方盒矛盾 | 只产生 `BoxExclusionWitness` advice，不产生候选级拒绝 |
| 形式化范围 | 无舍入、有界维度的整数骨架（`Int32` + `FixedArray[Int32]`）；生产 `Float`/IEEE-754 实现不在证明范围内 |
| Float 位模式桥接（`next_up_bridge` / `float_hull_bridge`） | 把 binary32 位模式读成 `Int32` 并给出保序键与端点外扩不变式；不建模 IEEE-754 指数/尾数分解、次正规数舍入、NaN 传播 |
| Windows 本地 | `moon prove` 会因 Why3 `mkdir \\?\` 工具链 Bug 崩溃，形式化只在 Linux CI 跑 |
| 负对照 | 7 条 `neg_*` 为 timeout 级 `cannot prove`；构造性反例由赋值级重放（7/7）承担 |
| 非 SPD | 非对称矩阵主动判为不可判定 |
| 溢出/NaN | 溢出、NaN、空区间一律失败关闭，不静默传播 |
| `lim_shared_2sym` | 两符号相关噪声命题 timeout 归档（0/2）；一符号收缩 `lim_shared_1sym` 2/2 proved |

## 文档索引

- `docs/adr/0007-zero-dependency-diagnostic-engine.md`——零依赖诊断引擎（取代 ADR-1 至 ADR-6）
- `docs/adr/0008-proof-package-boundary.md`——证明包边界
- `docs/adr/0009-dual-certificate-verdict-engine.md`——双证书判决引擎
- `docs/adr/0010-judgment-is-proof.md`——判决即证明
- `docs/verification-contract.md`——三态谓词、证书覆盖矩阵、复核器信任边界
- `docs/audit-report.md`——机器生成审计表与人读抄录
- `docs/claim-closure.md`——申报书第五节可重放底稿
- `docs/numerical-failure-modes.md`——七种失败模式语料与实测
- `docs/formal-verification-probe.md`——`moon prove` 能力边界与证明包记录
- `docs/kappa-lower-bound-tcb.md`——κ 下界链的信任边界
- `audit/README.md`——审计快照与回归基线规范

## 贡献与许可证

提交前运行：

```bash
moon fmt --check
moon check --target all
moon test
```

改动数值错误语义时，同时补对应诊断测试与验证测试。变更记录以 git 历史与 GitHub Releases
为准。

Apache-2.0，见仓库根目录 `LICENSE`。
