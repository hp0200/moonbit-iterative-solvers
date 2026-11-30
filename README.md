# 数值诊断、验证与采信引擎

**面向 AI Agent 的零依赖数值可信性判定层**

> 仓库标识 `moonbit-iterative-solvers` 为初版遗留命名，
> 当前职责已收敛为诊断、验证与采信判定层，命名保留以维持已发布包
> 与提交历史的连续性。

`hp0200/moonbit-iterative-solvers` · 版本 `0.0.2` · Apache-2.0

## 动机

AI Agent 正在大量生成数值代码，并把求解器、矩阵运算和误差判断组合进自动化流程。
这些代码中的失败往往是静默的：结果可能返回 `NaN`，迭代可能不收敛，矩阵与向量的维度
可能不一致，但调用仍然继续执行。

调用方因此难以判断一个结果是可信解、未收敛的中间值，还是已经失效的数值。仅返回一个
数组或一个布尔值，无法说明失败发生在哪里，也无法告诉 Agent 下一步应该检查什么。

本库为此提供三件事：第一，把数值失败转换为结构化、可按错误码分派的诊断；第二，不依赖
求解器内部状态，独立重算残差；第三，在残差达标后估计条件数，并给出三态采信结论。
共轭梯度求解器在这里承担参考实现的角色，用于跑通诊断、验证与采信闭环，而不是作为性能
竞争项。

残差小不等于解准确。条件数把残差与相对误差联系起来；当矩阵病态时，一个很小的残差仍
可能对应很大的解误差。三态采信判定把这种区别显式化，而不是把“残差通过”直接当成
“结果可采信”。

## 功能概览

| 模块 | 能力 |
| --- | --- |
| `src/diagnostics` | `SolverDiagnostic`，包含稳定错误码、解释、`agent_hint` 与上下文 |
| `src/verification` | `verify_solution` 残差验证；`estimate_condition_number` 条件数估计；`verify_solution_with_credibility` 三态采信判定 |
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

### 从残差到采信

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

`verify_solution` 只检查残差，不判断可采性；需要采信结论请使用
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

`ConditionEstimate` 包含：

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `kappa` | `Float` | `lambda_max / lambda_min` 的估计值 |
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

### 三态采信判定

`verify_solution_with_credibility(matrix, b, x, tolerance?, condition_threshold?)` 严格按
以下顺序判定：

1. 先重算残差 `r = b - Ax`。若相对残差超过容差，返回 `Rejected`。
2. 残差达标后调用 `estimate_condition_number_with_threshold`。
3. 条件数估计未收敛或不可估时返回 `NotVerifiableFromResidual`。
4. `kappa_hat > 1 / eps_mach` 时返回 `Rejected`，因为矩阵已接近单精度表示下的奇异边界。
5. 多起点结果 `spread > 10` 时返回 `NotVerifiableFromResidual`。
6. 计算乐观误差上界 `bound = kappa_hat * relative_residual`。
7. `bound >= 1` 时返回 `Rejected`，扰动理论不再提供有效保证。
8. `bound < tau` 时返回 `Credible`，但 `reason` 必须声明这是基于条件数下界的乐观估计；
   现有 API 中的 `condition_threshold` 作为阈值 `tau`。默认值 `1.0e6` 使 `bound < 1`
   成为主要约束；需要更严格的误差接受线时，应显式传入小于 1 的阈值。
9. `tau <= bound < 1` 时返回 `NotVerifiableFromResidual`。

| 结论 | 含义 | 适用前提 |
| --- | --- | --- |
| `Credible` | 乐观可采信 | 残差达标、估计收敛且离散度合格，且乐观误差上界低于阈值 |
| `Rejected` | 拒绝 | 残差超容差、估计条件数超过机器精度倒数，或误差上界不小于 1 |
| `NotVerifiableFromResidual` | 不可据残差判定 | 估计不收敛/不可估、重启结果过于离散，或误差上界落在阈值与 1 之间 |

`CredibilityReport` 包含 `verdict`、`residual_norm`、`relative_residual`、
`condition_estimate`、`error_upper_bound` 与 `reason`。`error_upper_bound` 只在
`Credible` 时为 `Some(Double)`；其余结论为 `None`。由于 `kappa_hat` 是下界估计，
该上界仍是乐观值，不应被解释为严格误差证明。

### 效力边界

残差通过只在条件数估计收敛、重启离散度合格且乐观上界低于阈值时支撑一阶界
`相对误差 ≲ kappa_hat * 相对残差`。该上界不是逐元素误差证明，也不覆盖模型误差或输入
本身的误差。病态矩阵不会仅因条件数较大就被一律接受或拒绝：上界达到 1 时拒绝，上界落在
阈值与 1 之间时不可判定，低于阈值时最多给出带警告的乐观采信。

### 适用条件与已知局限

- 自适应移位策略：每个确定性起点先用 `sigma = 0` 做第一阶段粗略估计，得到
  `lambda_min^(0)` 后，第二阶段以该估计值为基准保留 20% 谱间隔，实际移位为
  `sigma_1 = 0.8 * lambda_min^(0)`，再执行 200 次预算内的反幂迭代。保留间隔是为了避免
  `A - sigma_1 I` 精确落在奇异点，同时仍让移位保持在 `lambda_min` 附近。
- 用 `kappa(A - sigma_1 I) ~= 1 / |lambda_min^(0) - sigma_1|` 近似检查移位线性系统；
  分母使用相对数值下限保护。若该条件数超过 `1.0e8`，标记 `converged = false`，避免把
  舍入误差放大后的结果当作可采信估计。
- 最终 `lambda_min` 取 3 个第二阶段结果的最小值，`spread` 为这些结果的 `max/min`；
  任一阶段或任一重启失败，整体 `converged` 都为 `false`。
- 本策略仍是小规模稠密矩阵的诊断估计，不是通用特征值求解器；内部线性求解使用双精度，
  但输入矩阵和最终特征值字段仍为 `Float`，因此极端尺度输入可能受表示精度限制。
- 条件数下界导致的乐观误差界问题仍存在；`Credible` 必须读取 `reason` 中的警告，不能
  把该上界当作严格误差证明。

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

version = "0.0.2"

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
  let x : Array[Float] = [1.000001, 2.000001]

  let report = @verification.verify_solution_with_credibility(matrix, b, x)
  let verdict = @verification.CredibilityVerdict::label(report.verdict)
  println("verdict = \{verdict}")
  println("kappa = \{report.condition_estimate.kappa}")
  match report.error_upper_bound {
    Some(bound) => println("error_upper_bound = \{bound}")
    None => println("error_upper_bound = unavailable")
  }
  println("reason = \{report.reason}")
}
```

该矩阵良态，残差也在容差内，因此结论为 `Credible`，并给出带有乐观估计声明的误差上界。
对病态但误差界仍很小的案例，函数也可能给出 `Credible`；调用方必须读取 `reason` 中的
乐观估计警告。若误差上界达到 1，则会返回 `Rejected`，而不是接受残差很小的结果。

## 架构

```text
src/diagnostics/   数值诊断、错误码与上下文
src/verification/  独立残差验证、条件数估计与三态采信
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
并把两者组合成三态采信结论。

它只依赖 `diagnostics`。验证方与求解方可以是不同实现，因为验证不读取求解器内部状态，
也不需要求解器提供迭代过程；调用方已有的求解器可以直接接入采信判定。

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
检测、三态采信、病态/非对称/退化边界。

## 设计决策

零依赖诊断引擎的决策记录在
`docs/adr/0007-zero-dependency-diagnostic-engine.md`。该决定取代 ADR-1 至 ADR-6；
后者描述早期稀疏求解器架构，仅作为历史记录保留。条件数估计与三态采信仍使用内置数组、
`Float`/`Double` 和循环，不引入矩阵后端或外部依赖。

## 设计边界

本库不实现新的数值算法。`solvers` 中的共轭梯度与 `verification` 中的幂迭代/反幂迭代
都是教科书算法的参考实现，不声称算法创新。

本库不追求求解性能，定位是求解之外的诊断、验证与采信层，不进行求解速度比较。

结构化错误返回是 MoonBit 语言已有的能力。本库的贡献在于数值失效领域的错误分类、
稳定的错误码契约、面向 Agent 的可执行修复建议，以及“残差能否支撑采信”的判定层。

本库不实现稀疏矩阵存储、格式转换、预条件、BiCGSTAB、GMRES、FFI 或 wasm/js 导出层。
它与 sparse-math、floating 等项目的职责不同，不替代这些项目，也不评价其能力。

## 与现有 CG / 错误处理库的分工

MoonBit 生态中已有提供共轭梯度、结构化错误和残差范数的库。本项目不重复造这些基础
能力，也不以性能或算法数量作为竞争项：

- 如果调用方已有 CG、GMRES 或其它求解器，仍可把 `(A, b, x)` 交给
  `verify_solution_with_credibility`，由本库独立重算残差、估计条件数并给出三态结论。
- `SolverDiagnostic` 只定义数值失效的公共表达；求解器自身仍负责产生错误。
- `solve` 是用于跑通闭环的参考实现，不是本库的主要价值。

本项目的增量在于“残差能否支撑采信结论”的判定层：上界可接受时给出带乐观声明的误差界，
估计不可靠或上界不够小时明确拒绝或降级为不可判定，而不是把残差通过当作最终结论。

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

- 新增 `estimate_condition_number` / `ConditionEstimate`，用幂迭代估计对称正定矩阵条件数。
- 扩展 `ConditionEstimate`，增加多起点收敛、移位、最终残差与离散度诊断字段。
- 新增 `verify_solution_with_credibility` / `CredibilityReport`，提供三态采信结论与误差上界。
- 重写采信判定优先级：未收敛与高离散度不采信，平凡误差上界拒绝，乐观上界需显式声明。
- 为最小特征值反幂迭代加入两阶段自适应移位，并对超过 `1.0e8` 的移位条件数标记未收敛。
- 保留 `verify_solution`、`VerificationReport` 与既有求解器 API 不变。

### 0.0.2

- 完成零依赖重构，移除外部依赖、旧求解器、预条件、workspace、wasm 占位、examples 与 `moon.work`。
- 源码收敛为 `diagnostics`、`verification`、`solvers` 三个模块。
- 提供结构化诊断、独立残差验证和稠密参考共轭梯度实现。
- CI 在 Linux runner 上将 native 纳入构建矩阵。

## 许可证

Apache-2.0，见仓库根目录 `LICENSE`。
