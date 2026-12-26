# `moon prove` 与契约验证能力边界侦察

日期：2026-12-08。范围：只做工具链与不变式可行性探测，不改生产逻辑。

## 结论摘要

- 本机 `moon 0.1.20261102 (ea07287 2026-11-02)` 提供 `moon prove`，可以把
  proof-enabled 包降级到 WhyML 并调用 SMT solver。
- 本机没有 `why3`、`z3`、`cvc5`、`alt-ergo` 的 PATH 命令。补齐官方 Z3 5.5.0
  可执行文件后，官方 binary-search 示例（依赖 `moonbit-community/verified@0.0.3`，
  放在仓库外临时模块）原样证明成功，4 goals 的自包含整数骨架也被真实证明；
  `moon prove` 的即时阻塞点是 SMT solver，而不是独立的 `why3` CLI（实测没有
  `why3` 命令也能完成证明）。
- 当前契约逻辑支持 `Bool`、整数族、`FixedArray`、量词、循环不变量、前置/后置条件与
  lemma；不支持 `Float`/`Double`，也不支持生产代码使用的 `Array[T]` 下标与长度。
- 因此：
  - a) `radius(concrete(AffineForm)) >= 0`：**不可表达**。生产类型是
    `AffineForm { center : Float, coeffs : Array[Float] }`，`Float` 与 `Array` 两层都在
    契约逻辑入口被拒绝。
  - b) `|center| + sum|coeffs|` 的 mul 归纳单调方向：**受限**。生产 Float 表述不可表达；
    用 `Int32 + FixedArray[Int32]` 写出的数学骨架被证明，但它不是生产 Float 实现的形式化
    证明，不能替代 IEEE 浮点舍入正确性。

## 工具链与命令

```text
$ moon version
moon 0.1.20261102 (ea07287 2026-11-02)

Feature flags enabled: rr_moon_mod, rr_moon_pkg
```

```text
$ moon prove --help
Prove the current package

Set `MOON_PROVE_PRELUDE_OVERRIDE` to a directory containing `moonbit_builtin_prelude.mlw` to replace the toolchain's proof prelude.

Usage: moon.exe prove [OPTIONS] [PATH]

Options:
      --why3-config <PATH>
          Use a user-supplied Why3 configuration file instead of the generated default
```

初次运行 `moon prove` 的求解器缺失原文：

```text
Error: failed to locate any SMT solver for `moon prove`: searched for `alt-ergo`, `cvc5`, `z3` in PATH. You can also set ALTERGOPATH, CVC5PATH, or Z3PATH. Install at least one of: Alt-Ergo, CVC5, Z3.
```

为完成侦察，本机临时下载并前置了官方 Z3 5.5.0：

```text
$ z3 --version
Z3 version 5.5.0 - 64 bit - build hashcode a73b5d76aeb833b3e5a7cc4be0d5d4a300994b6c
```

官方文档来源：`moonbitlang/moonbit-docs` 的 `next/language/verification.md`、
`moon explain --attribute '#proof_pure'`、`#proof_external`、`#proof_import`，以及
`moon explain --diagnostic missing_invariant/missing_reasoning`。

## 可表达的断言形态

包级开关：

```moonbit
proof_enabled = true
```

已验证的概念模型：

- `.mbt`：可执行函数、`where { ... }` 契约、`proof_assert`、循环
  `proof_invariant` / `proof_yield` / `proof_reasoning`、`proof_decrease`、
  `proof_axiomatized`。
- `.mbtp`：`predicate`、`lemma`、逻辑侧辅助函数。
- `#proof_pure`：无副作用程序函数同时供执行侧和证明侧使用；文档说明其暂不支持契约和
  递归/互递归。
- `#proof_external` / `#proof_import`：把抽象类型或逻辑符号映射到 Why3，属于可信边界。
- 支持 `Bool`、`Byte`、`Int`、`UInt`、`Int64`、`UInt64`；整数在证明模型中按数学整数
  处理。`FixedArray` 与 `ReadOnlyArray` 在证明 prelude 中有模型。
- `Float`、`Double` 不在证明 prelude 中，且比较/算术/浮点常量在 logic body 与
  contracted function body 都被拒绝。
- 生产代码使用的 `Array[T]` 也不在证明 prelude 中；`length()` 与下标访问均报
  `unsupported primitive operator`。整数骨架因此改用 `FixedArray[Int32]`。

## 最小示例

### 官方文档示例（原样跑通）

官方 verification 文档的 binary-search 示例位于 `moonbit-docs/next/sources/verification`，
包名 `moonbit-community/verification-doc`，依赖 `moonbit-community/verified@0.0.3`，
`src/moon.pkg` 另 import `moonbit-community/verified/libs/fset`。为遵守本仓库零依赖边界，
本轮把它完整复制到仓库外的临时模块（不修改本仓库的 `moon.mod`/`moon.pkg`），原样执行：

```text
$ moon check
Downloading moonbit-community/verified@0.0.3
Finished. moon: ran 4 tasks, now up to date

$ moon prove
moonbit-community/verification-doc
  Succeeded: 5 goals proved

Summary:
  1 of 1 packages proved
  5 goals proved
```

该示例覆盖量词、循环不变量、`proof_yield`、`#proof_pure` 与 `nobreak`，证明目标全部通过；
但它依赖外部 verified 包，因此只能作为工具链能力证据，不能直接接入本仓库零依赖 CI。

### 自包含最小示例（仓库零依赖边界内）

以下是不引入外部包、按官方文档结构搭建的自包含最小证明。临时模块 `probe/prove-min` 中：

```moonbit
// moon.pkg
proof_enabled = true
```

```moonbit
// probe.mbtp
predicate nonnegative(x : Int32) {
  0 <= x
}
```

```moonbit
// prove-min.mbt
pub fn clamp_zero(x : Int32) -> Int32 where {
  proof_ensure: result => nonnegative(result) && x <= result,
} {
  if x < 0 {
    0
  } else {
    x
  }
}
```

`moon check` 通过，`moon prove` 原文：

```text
probe/prove-min
  Succeeded: 1 goals proved

Summary:
  1 of 1 packages proved
  1 goals proved
```

## 尝试 a：`radius(concrete(AffineForm)) >= 0`

目标陈述不加前置条件：对任意 `AffineForm`，只要 `concrete` 成功，返回区间的半径应非负。
生产实现的 `center` 和 `coeffs` 是 `Float` / `Array[Float]`。先写最直接的 Float 切片：

```moonbit
pub fn concrete_radius_attempt(
  center : Float,
  coeffs : Array[Float],
) -> Float where {
  proof_ensure: result => 0.0 <= result,
} {
  let mut radius : Float = 0.0
  for i = 0; i < coeffs.length(); i = i + 1 {
    let coefficient = coeffs[i]
    radius = radius +
      (if coefficient < 0.0 { -coefficient } else { coefficient })
  }
  let lower = center - radius
  let upper = center + radius
  (upper - lower) / 2.0
}
```

结论：**不可表达**。原文：

```text
Error: [4207]
   ╭─[ .../probe_float_attempt/radius_attempt.mbt:5:27 ]
   │
 5 │   proof_ensure: result => 0.0 <= result,
   │                           ─┬─
   │                            ╰─── only Bool, Byte, Int, UInt, Int64, and UInt64 constants are supported in logic body
───╯
Error: [4207]
   ╭─[ .../probe_float_attempt/radius_attempt.mbt:5:27 ]
   │
 5 │   proof_ensure: result => 0.0 <= result,
   │                           ──────┬──────
   │                                 ╰──────── unsupported primitive operator in logic body
───╯
Error: [4014]
   ╭─[ .../probe_float_attempt/radius_attempt.mbt:5:34 ]
   │
 5 │   proof_ensure: result => 0.0 <= result,
   │                                  ───┬──
   │                                     ╰──── Expr Type Mismatch
        has type : Float
        wanted   : Double
───╯
Error: [4207]
   ╭─[ .../probe_float_attempt/radius_attempt.mbt:7:28 ]
   │
 7 │   let mut radius : Float = 0.0
   │                            ─┬─
   │                             ╰─── only Bool, Byte, Int, UInt, Int64, and UInt64 constants are supported in contracted function body
───╯
Error: [4207]
   ╭─[ .../probe_float_attempt/radius_attempt.mbt:9:23 ]
   │
 9 │     let coefficient = coeffs[i]
   │                       ────┬────
   │                           ╰────── unsupported primitive operator in contracted function body
───╯
```

`Array[Int32]` 也不是可用的逻辑容器；单独的 `Array` 探针得到：

```text
Error: [4207]
   ╭─[ .../probe_array/array_access.mbt:2:22 ]
   │
 2 │   proof_require: 0 < xs.length(),
   │                      ─────┬─────
   │                           ╰─────── unsupported primitive operator in logic body
───╯
Error: [4207]
   ╭─[ .../probe_array/array_access.mbt:3:37 ]
   │
 3 │   proof_ensure: result => result == xs[0],
   │                                     ──┬──
   │                                       ╰── unsupported primitive operator in logic body
───╯
```

为判断“数学内容本身是否困难”，另写 `Int32 + FixedArray[Int32]` 骨架：

```moonbit
pub fn radius_model(coeffs : FixedArray[Int32]) -> Int32 where {
  proof_ensure: result => 0 <= result,
} {
  let mut sum : Int32 = 0
  for i = 0; i < coeffs.length(); i = i + 1 {
    if coeffs[i] < 0 {
      sum = sum - coeffs[i]
    } else {
      sum = sum + coeffs[i]
    }
  } nobreak {
    sum
  } where {
    proof_invariant: 0 <= sum,
    proof_invariant: 0 <= i,
    proof_invariant: i <= coeffs.length(),
    proof_reasoning: (
      #| Each branch adds a nonnegative quantity to `sum`.
      #|
    ),
  }
}

pub fn concrete_radius_model(
  center : Int32,
  coeffs : FixedArray[Int32],
) -> Int32 where {
  proof_ensure: result => 0 <= result,
} {
  let radius = radius_model(coeffs)
  let lower = center - radius
  let upper = center + radius
  (upper - lower) / 2
}
```

该整数骨架与包内另一条单调性一起得到：

```text
probe/prove-min/probe_int
  Succeeded: 4 goals proved

Summary:
  1 of 1 packages proved
  4 goals proved
```

这证明的是整数/无舍入骨架，不是生产 `Float` 实现；不能把它写成“AffineForm 半径非负已形式化”。

## 尝试 b：mul 归纳中的范数单调方向

本次实际尝试的可表达切片是：若中心的绝对值与每个系数绝对值逐项支配，则

```text
|center_L| + sum|coeff_L| <= |center_R| + sum|coeff_R|
```

这是 mul 归纳可用的“向外放大不会缩小范数”方向，不是完整的 mul 包含不变式。完整目标
“输入盒含真值 ⇒ 输出 concrete 盒含真值”没有在本轮证明，也不把下面的骨架冒充完整证明。

直接 Float 切片：

```moonbit
pub fn mul_norm_monotone_attempt(
  left_center : Float,
  right_center : Float,
  left_coeff : Float,
  right_coeff : Float,
) -> Bool where {
  proof_require: 0.0 <= left_center,
  proof_require: left_center <= right_center,
  proof_require: 0.0 <= left_coeff,
  proof_require: left_coeff <= right_coeff,
  proof_ensure: result => result,
} {
  (left_center + left_coeff) <= (right_center + right_coeff)
}
```

结论同样为 **不可表达**。原文节选：

```text
Error: [4207]
   ╭─[ .../probe_float_attempt/norm_attempt.mbt:7:18 ]
   │
 7 │   proof_require: 0.0 <= left_center,
   │                  ─┬─
   │                   ╰─── only Bool, Byte, Int, UInt, Int64, and UInt64 constants are supported in logic body
───╯
Error: [4207]
   ╭─[ .../probe_float_attempt/norm_attempt.mbt:8:18 ]
   │
 8 │   proof_require: left_center <= right_center,
   │                  ─────────────┬─────────────
   │                               ╰─────────────── unsupported primitive operator in logic body
───╯
Error: [4207]
    ╭─[ .../probe_float_attempt/norm_attempt.mbt:13:3 ]
    │
 13 │   (left_center + left_coeff) <= (right_center + right_coeff)
    │   ─────────────────────────────┬────────────────────────────
    │                                ╰────────────────────────────── unsupported primitive operator in contracted function body
────╯
```

整数骨架使用 `FixedArray[Int32]`，并在循环中维护 `left_norm <= right_norm` 不变量；
逐项支配作为 `proof_require` 量词传入。该骨架与尝试 a 合计 4 goals 由 Z3 证明。

为排除“证明器一律通过”，另建故意错误的后置条件：

```moonbit
pub fn bad_contract(x : Int32) -> Int32 where {
  proof_ensure: result => result == x + 1,
} {
  x
}
```

原文：

```text
probe/prove-min/probe_negative
  Failed: 0 goals proved, 1 timeout
  Failed goals: 1
```

证明报告中的目标与解释：

```json
{"result":"proof_failure","summary":{"valid":0,"invalid":0,"timeout":1},"failures":[{"goal":"bad_contract'vc","explanation":"postcondition","headline":"cannot prove postcondition","result":"Timeout"}]}
```

故整数骨架的通过不是空证明；但它是整数模型，不是 Float 生产实现。

## 推进范围建议

1. **不要**把整数骨架或实数骨架写成“生产 Float 代码已验证”。当前生产核心是
   `Float`/`Array[Float]`，而契约层两者都不支持。
2. 若继续形式化，先把待证性质拆成独立的数学模型包：用 `Int32` 或 `FixedArray` 表示
   符号池与系数，证明不带舍入的代数骨架。该骨架可用于审查 mul 的数学方向，但不能
   覆盖 IEEE 浮点舍入。
3. 若必须覆盖浮点舍入，需要新增 proof prelude 或 `#proof_external`/`#proof_import`
   的 Why3 `real` 模型，并把 `next_up`/`next_down` 作为显式抽象函数或公理。这样仍会把
   舍入实现放进可信边界；不应声称完成了 IEEE-754 位级验证。
4. 生产包目前不能直接作为 proof 依赖使用：`AffineForm` 字段私有、使用 `Array[Float]`，
   且没有 `#proof_pure` 桥接。形式化应放在独立 proof 包中，以 `.mbtp` 谓词和
   `FixedArray` 模型表达，不修改生产逻辑。
5. 若未来继续推进，建议优先顺序：整数/实数骨架证明 mul 范数单调性 → 明确可信边界 →
   再评估是否需要浮点舍入模型。当前阶段不建议把 `moon prove` 接入生产 CI；先把工具链
   与 solver 版本固定到隔离环境，再决定是否值得承担维护成本。

## 追加：仿射包围整数骨架证明包（2026-12-08）

按上一节的建议，新增了隔离模块 `proofs/affine`。它不使用生产 `Float` 代码，也不被
根模块导入；`moon prove` 仍不进入生产 CI。工具链为：

```text
moon 0.1.20261102 (ea07287 2026-11-02)
moonc v0.10.19+bee578715
Z3 version 5.5.0 - 64 bit
```

证明模型固定为 `Int32` 系数与 `FixedArray[Int32]`，固定两个符号维度
（`a0 + a1*e1 + a2*e2`）。`Int32` 在 proof prelude 中按无界数学整数解释；机器整数溢出
不在模型内。`why3.conf` 使用 `split_vc` 后调用 Z3 5.5.0。自 2026-12-12 起，该配置由
`.github/workflows/ci.yml` 的 `formal-verify` job 在 Linux 上使用（见文末）。

### 正向 goal 与原文

逐包执行 `moon prove src/<package> --why3-config why3.conf`，原文摘要：

```text
hp0200/moonbit-iterative-solvers-proof/radius
  Succeeded: 8 goals proved

hp0200/moonbit-iterative-solvers-proof/add_abs
  Succeeded: 1 goals proved

hp0200/moonbit-iterative-solvers-proof/add_box
  Succeeded: 2 goals proved

hp0200/moonbit-iterative-solvers-proof/mul_abs
  Succeeded: 2 goals proved

hp0200/moonbit-iterative-solvers-proof/mul_box
  Succeeded: 2 goals proved

hp0200/moonbit-iterative-solvers-proof/mul_direct_2sym
  Succeeded: 2 goals proved
```

对应内容：

1. `radius`：`|center| + |c1| + |c2| >= 0`，数组形式要求 `FixedArray[Int32]` 的
   `length == 3`。
2. `add_abs`：`|a1+b1| + |a2+b2| <= (|a1|+|a2|) + (|b1|+|b2|)`。
3. `add_box`：区间/Minkowski 加法基线，输入 `x in ca±ra`、`y in cb±rb`，输出
   `x+y in (ca+cb)±(ra+rb)`。仿射系数半径不宽于该基线由 `add_abs` 单独证明。
4. `mul_abs`：显式八项残差 `Σ|a_i*b_j|` 在 `ha=|a0|`、`hb=|b0|`、
   `ra=|a1|+|a2|`、`rb=|b1|+|b2|` 下等于 `ha*rb + hb*ra + ra*rb`。
5. `mul_box`：在分解后的残差半径下，`x*y in a0*b0 ± r`。
6. `mul_direct_2sym`：不经过辅助引理的直接两符号乘积包围，后置条件显式写出八项
   `Σ|a_i*b_j|` 残差；它是本轮的核心目标。

### 负对照（必须 cannot prove）

每个负对照放在独立包中，避免错误后置被前一条 lemma 当成公理使用。原文摘要：

```text
hp0200/moonbit-iterative-solvers-proof/neg_radius
  Failed: 0 goals proved, 1 timeout
  Failed goals: 1

hp0200/moonbit-iterative-solvers-proof/neg_add_radius
  Failed: 0 goals proved, 1 timeout
  Failed goals: 1

hp0200/moonbit-iterative-solvers-proof/neg_add_box
  Failed: 0 goals proved, 1 timeout
  Failed goals: 1

hp0200/moonbit-iterative-solvers-proof/neg_mul_box
  Failed: 0 goals proved, 1 timeout
  Failed goals: 1
```

四个失败目标分别是 `bad_radius'vc`、`bad_add_radius'vc`、`bad_add_box'vc`、
`bad_mul_box'vc`，结果均为 `Timeout`（Why3 报告 `cannot prove postcondition`）。
这说明证明器没有把故意写错的后置条件一律判真。

### 有界维度限制归档

按任务要求尝试了更强的相关噪声两符号乘积命题：两个仿射形式共享 `e1/e2`，并试图把
二次残差从独立符号改为同符号展开。该命题在固定两符号维度下 **cannot prove**：

```text
hp0200/moonbit-iterative-solvers-proof/lim_shared_2sym
  Failed: 0 goals proved, 2 timeout
  Failed goals: 2
```

失败目标为 `mul_shared_2sym'vc` 的两条后置条件，`result: Timeout`。原因是该表述把
`e1^2`、`e1*e2`、`e2^2` 的二次项与绝对值同时交给当前 Z3 编码；在 30 秒预算内无法
完成。按允许的收缩重试，降到单符号后同一相关噪声命题可以通过：

```text
hp0200/moonbit-iterative-solvers-proof/lim_shared_1sym
  Succeeded: 2 goals proved
```

这不是对核心目标的弱化：核心目标 `mul_direct_2sym` 使用独立残差符号，已在两符号维度
证明；`lim_shared_2sym` 是一个额外的、更强的相关噪声版本，失败被如实保留。

### 边界声明

已证明对象为无舍入、有界维度整数骨架；生产 Float/IEEE-754 实现（含
next_up/next_down）不在证明范围内，由采样包含语料（500 例违例 0）、链式语料
（200 条违例 0）、伪造语料（放行 0）覆盖；模型与实现对应关系列为后续工作。

## 追加：迁移到 Linux CI（2026-12-12）

项目迁移到纯英文路径后，2026-12-08 的本地证明在 Windows 宿主上不再可复现。
`moon prove src/radius --why3-config why3.conf` 的原文：

```text
anomaly: Unix.Unix_error(Unix.EINVAL, "mkdir", "\\\\?")
hp0200/moonbit-iterative-solvers-proof/radius
  Failed: anomaly: Unix.Unix_error(Unix.EINVAL, "mkdir", "\\\\?")
```

失败点不在配置读取。`datadir`/`libdir` 已指向实际存在的
`C:/Users/hp/.moon/share/why3` 与 `C:/Users/hp/.moon/lib/why3`，把 `--why3-config`
换成绝对路径后报错逐字相同。对照 `_build/verif/`：17 个包目录都留有
`.why3harness/<md5>/why3session.xml`，只有 `float_probe` 没有。崩溃发生在 Why3 创建
session 目录这一步，位于配置被消费之后，因此 `why3.conf` 的 `datadir`、`libdir`、
`loadpath` 均无法影响它。

因 Windows 宿主工具链 Bug，形式化验证已在 Linux CI 环境实现归档：

- `.github/workflows/ci.yml` 新增 `formal-verify` job，运行在 `ubuntu-latest`。
- 该 job 下载官方 Z3 Linux x64 发行包（`z3-5.5.0-x64-glibc-2.43.zip`，glibc 过旧时回退
  `z3-5.4.1-x64-glibc-2.39.zip`）而不是 `apt-get install z3`，在 `proofs/affine` 下动态生成
  `why3.ci.conf`：`datadir` 取自 `find "$HOME/.moon" -name provers-detection-data.conf`，
  `libdir` 为 `$HOME/.moon/lib/why3`，`[partial_prover]` 的 `path` 取自 `command -v z3`、
  `version` 取自 `z3 --version`，策略 `c Z3,<ver> 120 16000`（超时 120 秒）；随后执行
  `moon prove src/radius --why3-config why3.ci.conf`。
- `proofs/affine/_build/verif/**/*.proof.json` 通过 `actions/upload-artifact@v4` 归档。

该 job 的包白名单、运行状态与归档结果见后续追加节；当前仓库的 Linux CI 以 Actions 日志为准。

## 追加：Float 路径的位模式桥接包 `next_up_bridge`（2026-12-12）

`.mbtp` 逻辑体不支持 `Float`，现有 23 goals 全是整数骨架。为把 `next_up`/`next_down`
的舍入不变式接到生产 `Float` 路径，新增独立包
`proofs/affine/src/next_up_bridge/`，做法是把 IEEE-754 binary32 的 32 位原始模式读成
有符号 `Int32`，在整数域上论证位步进：

- `order_key(bits)`：保序键。`bits >= 0` 时等于 `bits`；`bits < 0` 时等于
  `-bits - 2147483649`（把符号位为 1 的半区翻转并整体压到 0 以下，使 -0.0 的键为 -1）。
- `next_up_bits(bits)`：`bits == 0` 或 `bits == -2147483648`（-0.0）时返回 `1`（+min_subnormal）；
  其余 `bits < 0` 时 `bits - 1`（朝零方向），否则 `bits + 1`。
- `next_down_bits(bits)`：`bits == 0` 或 `bits == -2147483648` 时返回 `-2147483647`
  （`0x80000001` 的有符号 Int32，即 -min_subnormal）；其余 `bits < 0` 时 `bits + 1`，否则 `bits - 1`。

七条 lemma：

1. `order_key_positive_step`：`0 <= bits` 时 `order_key(bits + 1) == order_key(bits) + 1`。
2. `order_key_negative_step`：`bits < 0` 时 `order_key(bits - 1) == order_key(bits) + 1`。
3. `next_up_never_shrinks`：`order_key(bits) <= order_key(next_up_bits(bits))`（步进不内缩）。
4. `next_up_zero_boundary`：`x == 0` 时 `next_up_bits(x) == 1`（+0.0 的后继是位模式 1）；
   同时覆盖 `-0.0` 的 `next_up_bits(-2147483648) == 1` 与 `next_down_bits(0) ==
   next_down_bits(-2147483648) == -2147483647`。
5. `next_up_positive_stays_below_inf`：`0 <= bits < 2139095040` 时
   `next_up_bits(bits) <= 2139095040`（+inf 的位模式）。
6. `next_up_negative_stays_above_neg_inf`：`-2147483648 <= bits < -8388608`（有符号位模式
   的有限负值与 -0.0）时 `order_key(-8388608) <= order_key(next_up_bits(bits))`（不越过 -inf）。
7. `next_down_never_grows`：`0 <= bits` 时
   `order_key(next_down_bits(bits)) <= order_key(bits)`。

边界声明：本包只建模位模式的整数序，不建模指数/尾数分解、次正规数语义、NaN 传播，
也不建模 IEEE 舍入误差；`Int32` 在 proof prelude 中按无界数学整数解释，32 位溢出不在
模型内。`next_up_bits` / `next_down_bits` 的 zero/`-0.0` 分支按生产
`src/verification/interval.mbt:37-72` 的 zero 特判对齐；负半区 lemma 的前置条件旧值
`-8388608 < bits < 0` 落在负 NaN 位模式区域，已改为覆盖有限负值与 -0.0 的
`-2147483648 <= bits < -8388608`。它不是“生产 Float 实现已验证”，只是把
`next_up`/`next_down` 的位步进方向从读代码推断变成机器检查的整数引理。

CI：`.github/workflows/ci.yml` 的 `formal-verify` 在 Linux 上按白名单循环 11 个包
（`radius`、`add_abs`、`add_box`、`hull_safe`、`lim_shared_1sym`、`mul_abs`、`mul_box`、
`mul_direct_2sym`、`residual_margin`、`next_up_bridge`、`float_hull_bridge`），排除
`neg_*` 负对照、`lim_shared_2sym`（已知超时）与 `float_probe` 探针；`**/*.proof.json`
归档规则不变，结果以 Actions 日志与归档 artifact 为准。

2026-12-12 修订：`formal-verify` 的 Z3 改为下载官方发行包（5.5.0，glibc 过旧回退 5.4.1），
策略超时由 30 秒提高到 120 秒；`Prove proof packages` 循环不再因单个包失败提前退出，
而是跑完后打印失败列表，只有出现预期外的失败才以非零退出。

## 追加：Float 区间外扩位模式桥接包 float_hull_bridge（2026-12-15）

在 `next_up_bridge` 的基础上新增独立证明包
`proofs/affine/src/float_hull_bridge/`（`moon.pkg` 为 `proof_enabled = true`），
用 `Int32` 位模式表达「区间端点各自向外扩一步后仍包含原区间内任意值」以及有序键单调性：

- helper：`order_key(bits)`（保序键，与 `next_up_bridge` 语义一致）、
  `next_up_bits(bits)`、`next_down_bits(bits)`；新包自带实现，不跨包 import 引理。
- lemma `lower_outward_nonnegative(lo, x)`：`0 <= lo` 且
  `order_key(lo) <= order_key(x)` 时，
  `order_key(next_down_bits(lo)) <= order_key(x)`。
- lemma `lower_outward_negative(lo, x)`：`lo < -1` 且
  `order_key(lo) <= order_key(x)` 时，
  `order_key(next_down_bits(lo)) <= order_key(x)`（覆盖负半区有限值，避开 `-1` 的 NaN 邻域）。
- lemma `upper_outward(hi, x)`：`order_key(x) <= order_key(hi)` 时，
  `order_key(x) <= order_key(next_up_bits(hi))`。
- lemma `residual_margin_scaled_monotone(exact, stored, scale)`：`0 <= exact`、
  `exact <= stored`、`0 <= scale` 时，`0 <= exact * scale` 且
  `exact * scale <= stored * scale`。

覆盖的不变式：在 `0 <= lo` 或 `lo < -1` 的位模式域内，低位端点经
`next_down_bits` 外扩后不会在有序键意义下内缩；高位端点经 `next_up_bits` 外扩后
也不会内缩，因此原区间内任意 `x` 仍落在外扩端点的内侧；同时包含
`residual_margin` 整数缩放版的非负性与单调性。

边界声明：本包仍是位模式的整数代数建模，只覆盖端点外扩与有序键不变式；不建模
IEEE-754 指数/尾数分解，不建模次正规数舍入语义，也不建模 NaN 传播；`Int32` 在
proof prelude 中按无界数学整数解释，32 位溢出不在模型内。它不是「生产 Float 路径已验证」。

CI：`.github/workflows/ci.yml` 的 `formal-verify` 白名单在 `next_up_bridge` 之后追加
`float_hull_bridge`，其余步骤不变；本地 Windows 上 `moon prove` 的
`anomaly: Unix.Unix_error(Unix.EINVAL, "mkdir", "\\\\?")` 工具链 Bug 仍由 Linux CI
承担验证，结果以 Actions 日志与上传的 `*.proof.json` 为准。

2026-12-15 修订：`next_up_bridge` / `float_hull_bridge` 的 `next_up_bits` / `next_down_bits`
已按 `src/verification/interval.mbt:37-72` 的 zero 特判对齐（`next_up_bits(0)` 与
`next_up_bits(-2147483648)` 返回 `1`，`next_down_bits(0)` 与 `next_down_bits(-2147483648)`
返回 `-2147483647`）；`next_up_bridge` 的负半区 lemma 前置条件由负 NaN 区
`-8388608 < bits < 0` 修正为有限负值/负零区 `-2147483648 <= bits < -8388608`，结论改为
保序键不越过 `-inf`。上述仍不建模 IEEE-754 指数/尾数分解、次正规数舍入、NaN 传播与
32 位溢出。
