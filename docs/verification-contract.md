# 验证判定契约

本文固定 `verify_solution_with_credibility` 的三态判定语义。这里的
`Certified` 与 `NotVerifiable` 是契约状态名；对应公开枚举的历史名称为：

| 契约状态 | 公开枚举 | 含义 |
| --- | --- | --- |
| `Certified` | `NoContradictionFound` | 候选自身存在满足阈值的严格误差上界证书 |
| `Rejected` | `Rejected` | 候选自身存在超过阈值的严格误差下界证书 |
| `NotVerifiable` | `NotVerifiableFromResidual` | 两条候选特定的严格证书都未作决定 |

公开枚举名不改变本文谓词。`Certified` 仍不是正确性保证，只表示当前证伪层没有
发现足够否定候选的证据。

## 符号

设线性系统为 `A x = b`，`A` 可逆且 `b` 与 `A` 一致。候选解记为 `x_hat`，真实解记为

```text
x = A^{-1} b
```

令 `e(x_hat)` 为候选误差。相对误差使用

```text
e(x_hat) = ||x - x_hat|| / ||x||        (x != 0)
```

当真实解为零向量时使用绝对误差。求值范数与分母下限必须在上下界证书之间保持一致。
令 `epsilon > 0` 为调用方配置的判定阈值。

## 候选特定的误差证书

对同一个候选 `x_hat`，严格路径可以提供两个候选特定量：

```text
L(x_hat) <= e(x_hat) <= U(x_hat)
```

- `U(x_hat)` 是向外舍入后的严格误差上界证书。
- `L(x_hat)` 是向外舍入后的严格误差下界证书。
- 两个证书都必须针对当前候选重算。不能把另一个点、另一个数学对象或仅由初始盒得到的
  半径直接当作 `U(x_hat)` 或 `L(x_hat)`。
- 没有候选特定的证书时，相应的上界或下界视为不可用，而不是零或无穷小。
- 条件数估计、残差大小、迭代次数和区间盒宽度本身都不是误差证书。

### 区间残差下界证书

前置否决门不使用浮点重算的残差作为证书。对每个分量，以点区间
`[b_i, b_i]` 为起点，用现有区间乘法和减法向外舍入折叠

```text
R_i = [b_i, b_i] - sum_j ([a_ij, a_ij] * [x_hat_j, x_hat_j])
```

得到真实残差分量 `r_i = b_i - sum_j a_ij x_hat_j` 的严格包围。若任一步产生
无效区间、溢出或 NaN，则整个残差证书不可用。

逐分量绝对值下界为

```text
abs_lower([l_i, u_i]) = 0                  if l_i <= 0 <= u_i
                      = min(|l_i|, |u_i|)  otherwise
r_lower = next_down(max_i abs_lower(R_i))
```

于是 `r_lower <= ||b - A x_hat||_inf`。矩阵行绝对值和上界
`norm_upper >= ||A||_inf` 后，

```text
d_lower = next_down(r_lower / norm_upper)
||x - x_hat||_inf
    >= ||b - A x_hat||_inf / ||A||_inf
    >= r_lower / norm_upper
    >= d_lower
```

仅当证书可用且 `d_lower > epsilon` 时才返回 `Rejected`。证书不可用时跳过该门并继续
后续严格路径，不得 panic，也不得用浮点近似残差补位。`verifier.mbt` 的浮点残差保持为
诊断展示，不参与该证书。

### Krawczyk 候选包围证书

当 Krawczyk 迭代返回 `ProvenBounded(B)` 时，`B` 是真实解 `x*` 的一个严格区间包围。
候选 `x_hat` 不必位于最终认证框 `B` 内。实现从 `B` 与当前候选独立构造

```text
U_enclosure(x_hat) = max_j max(
    next_up(|x_hat_j - B.lower_j|),
    next_up(|x_hat_j - B.upper_j|)
)
```

该量是绝对无穷范数误差上界。因为绝对值在区间上的最大值出现在端点，所以只要
`x*_j in B_j`，逐分量就有

```text
|x_hat_j - x*_j| <= max(|x_hat_j - B.lower_j|, |x_hat_j - B.upper_j|)
```

向外舍入后取最大分量，得到 `||x_hat - x*||_inf <= U_enclosure(x_hat)`。仅当
`U_enclosure(x_hat) <= epsilon` 时，该路径才返回 `Certified`。

对以候选为中心、半宽为 `rad(B)` 的对称盒，端点式可化简为
`d(x_hat, B) + rad(B)`。非对称认证盒必须保留端点形式；只加半宽可能低估候选到较远
一侧端点的距离。`distance_to_box_upper` 仍作为候选到最近盒面的诊断距离报告，但不能
单独配半宽充当上界证书。

## 三态谓词

三态判定由以下三个谓词精确给出：

```text
Certified(x_hat)       <=> U(x_hat) <= epsilon
Rejected(x_hat)        <=> L(x_hat) > epsilon
NotVerifiable(x_hat)   <=> not Certified(x_hat) and not Rejected(x_hat)
```

边界语义是固定的：

- 上界恰为 `epsilon` 时接受上界证书，即 `U(x_hat) = epsilon` 属于 `Certified`。
- 下界恰为 `epsilon` 时不拒绝，即 `L(x_hat) > epsilon` 才属于 `Rejected`。
- 有下界证书时 `L(x_hat) <= U(x_hat)`。因此这两条严格证书不能同时为真；若实现观察到
  两者同时成立，说明证书或舍入方向失效，必须失败关闭，不能返回 `Certified`。

## 盒不是候选证书

以下事实都不足以产生 `Certified`：

1. `initial_box` 包含 `x_hat`。包含候选只说明可以把候选送入区间路径，不说明候选位于
   最终认证框内，也不说明候选误差满足阈值；它只是 Krawczyk/Newton 迭代入口的前置条件。
2. 某个认证框很窄。窄框只有在同时证明候选属于该框、并由该框导出候选特定的
   `U_enclosure(x_hat) <= epsilon` 时，才能支持 `Certified`。
3. 某个认证框排除了候选。此时框半径本身不是候选误差上界；必须使用上面的候选到盒端点
   距离证书。候选位于最终框外既不是自动拒绝理由，也不能单独当作接受理由。
4. 区间 Newton 满足 `K(X) subset int(X)`。这证明对应框内的存在性与唯一性前提，不等于
   证明任意候选接近真实解；候选参与和候选误差上界必须另外建立。

因此，“初始盒包含候选”既不是接受条件，也不是拒绝条件；“盒窄”同样不是接受条件。
判定对象始终是候选 `x_hat`，不是调用方碰巧选择的初始盒。

### 候选自认证膨胀

调用方省略 `initial_box` 时，若前置否决门与 Neumann 路径仍未作出决定，实现从候选
自身构造认证盒，不依赖调用方提供的盒：

```text
delta0_j = eps0 * max(1, |x_hat_j|)       eps0 ~ 1e-10
X0_j = [next_down(x_hat_j - delta0_j), next_up(x_hat_j + delta0_j)]
```

第 `n+1` 次迭代计算当前后端的 `K(X_n)`。若

```text
K(X_n) subset int(X_n)
```

则返回认证包围 `X_n ∩ K(X_n)`；候选接受仍必须通过端点证书
`U_enclosure(x_hat) <= epsilon`。否则围绕 `mid(X_n)` 逐分量膨胀

```text
r_(n+1) = next_up(next_up(r_n * (1 + eps_inf)) + delta0)
```

并在最大相对半径超过 `Rmax` 或达到 `kmax` 时失败关闭为 `NotVerifiable`。该流程只从
`x_hat` 出发，因此认证结论不对调用方选择初始盒敏感。自生成盒的用途只是证明真实解包围；
盒窄本身仍不是接受条件，最终仍以候选端点误差上界决定是否 `Certified`。

前置否决门始终最先执行。自膨胀不增加新的 `Rejected` 路径；局部交集为空或膨胀失败只
表示不能由该路径认证。失败时报告保留原有 `NotVerifiable` 判定，并附带迭代次数、`kmax`
与停止原因。

## 严格路径

- 区间残差下界证书可产生候选特定的 `L(x_hat)`；证书可用且下界超过 `epsilon` 时，
  前置门直接返回 `Rejected`。证书不可用时跳过该门，不得用近似值替代。
- Neumann 级数严格上界可以产生候选特定的 `U(x_hat)`；上界不超过 `epsilon` 时返回
  `Certified`。
- Neumann 级数严格下界或候选包含于其中的区间矛盾可以产生候选特定的
  `L(x_hat)`；下界超过 `epsilon` 时返回 `Rejected`。
- Krawczyk 区间认证在 `ProvenBounded(B)` 后计算候选特定的端点误差上界
  `U_enclosure(x_hat)`；只有该证书不超过 `epsilon` 时才参与 `Certified`。认证框是否
  包含候选只影响迭代入口，不是接受条件。证书不成立时继续第二道严格路径，不得直接接受。
- 无调用方初始盒且 Neumann 路径未决时，候选自认证膨胀可从 `x_hat` 自行生成认证框；
  成功包围仍须通过同一个端点误差证书。该路径受 `kmax` 与 `Rmax` 双重预算约束，失败
  只返回 `NotVerifiable`。

若所有严格路径都只给出跨越阈值的区间、缺少候选特定证书，或输入使证书无法构造，则返回
`NotVerifiable`。无效输入、非有限值和向外舍入失败同样失败关闭为 `NotVerifiable`，不得
返回带 NaN 的 `Certified` 结果。

## 自包含判定证书

终态判定可以编译为自包含、可独立复核的证书。`NotVerifiable` 没有结论，因此永不签发
证书。当前覆盖率不是 100%：签发范围只包括能由最小复核器独立重放的终态证明，即免 κ
区间下界否决、Krawczyk/膨胀认证接受，以及能在固定 naive 算子上重放的 Newton 矛盾拒绝。
没有可重放证明的旧严格路径仍保留原判定，但不得静默省略证书。

### 证书覆盖矩阵

“可签发”表示该门禁路径的终态结论有最小复核器可重放的证书。“覆盖计数”全部来自测试
实测：失败模式语料见 `src/verification/failure_mode_test.mbt`（固定 210 例），构造审计
见 `src/verification/certificate_coverage_test.mbt`（κ 接受 30、Newton 拒绝 30），新矛盾
语料见 `src/verification/contradiction_certificate_test.mbt`（12 例）。

| 门禁路径 | 终态 | 可签发 | 语料来源 | 覆盖计数 |
| --- | --- | --- | --- | ---: |
| 前置免 κ 区间下界否决 | `Rejected` | 是（Refutation） | 失败模式 210 | 70 / 70 |
| κ 严格下界（第二道） | `Rejected` | 否 | 失败模式 210 | 0 / 66 |
| 区间 Newton 矛盾 | `Rejected` | 是（Contradiction） | 构造审计 30 + 新矛盾 12 | 42 / 42 |
| 候选感知 / 自认证膨胀接受 | `Certified` | 是（Acceptance） | 失败模式 210 | 74 / 74 |
| κ 严格上界接受 | `Certified` | 否 | 构造审计 30 | 0 / 30 |
| 失败模式 210 有证终态合计 | — | — | 失败模式 210 | 144 / 210 |
| 失败模式 210 无证终态缺口 | — | — | 失败模式 210 | 66 / 210 |
| 构造审计有证终态合计 | — | — | Newton 30 + 新矛盾 12 | 42 / 42 |
| 构造审计无证终态缺口 | — | — | κ 接受 30 | 30 / 30 |

本轮 `NoContradictionFound` 实际为 74 例（近真 70 + 中间档 4），另有前置否决拒绝
70 例；因此 `certificate != None` 的终态合计 144 例。不能把这 144 例全部写成“接受”：
其中接受 74 例、拒绝 70 例。中间档的 4 个接受（转置混淆 2、量化管线 2）逐例满足

```text
true_error <= certificate.endpoint_error_upper <= threshold
```

该台账由测试逐例打印并断言。

因此契约不能写成“终态判定必携带可重放证书”。缺口语义固定为：

- 无证书的终态报告必须显式保持 `certificate == None`；不得伪造空证书或把不可重放路径
  标成已认证。
- 无证书的接受报告必须在 `reason` 中包含
  `该接受结论暂不可第三方重放`。
- 无证书的 κ 严格下界拒绝必须在 `reason` 中包含
  `该拒绝由 κ 严格下界判定，重放证明暂未纳入证书体系。`
- 无证书的区间 Newton 矛盾拒绝必须在 `reason` 中包含
  `该拒绝由 Newton 矛盾判定，但固定 naive 重放未能复现 X ∩ K(X) = ∅，暂不可第三方重放。`
  该分支只覆盖仿射后端发现、但固定 naive 算子无法复现的矛盾；能复现的矛盾必须携带
  Contradiction 证书，且不得再附加“不可重放”声明。
- 其它无证拒绝保留通用声明 `该拒绝结论暂不可第三方重放`；不得用通用文案掩盖已知路径。
- `NotVerifiable` 不附带上述终态声明，也永不携带证书。

这遵循“承诺不大于行为”的规则：没有第三方可重放证明时，报告只声明判定结果本身，不声明
证书覆盖。

### 决策记录：第三类证书

- **已实现（Newton 矛盾）**：复核器重放固定 naive Krawczyk 算子，检查证书盒 `X` 与
  `K_naive(X)` 在至少一个分量上交集为空。该版本不新增算术组件，只复用接受证书已经使用的
  同一个 Krawczyk 重放和区间交。
- **仍不实现（κ 严格下界拒绝 / κ 严格上界接受）**：两类保持 `certificate == None` 并在
  `reason` 中点名路径。下一阶段若纳入证书，需要把 Neumann 上界链并入复核器，TCB 显著
  增长；在当前下游只要求拒绝结论可解释、不可重放状态可见时，不做该扩展。
- **触发条件**：若下游需要把 κ 拒绝跨进程流转并独立复核，或 N5 要求拒绝证书覆盖率
  100%，应先补 κ 证书，再修改本契约的覆盖率承诺。

### 接受证书

接受证书携带完整的 `A`、`b`、候选 `x_hat`、近似逆 `R`、证明盒 `X`、认证盒 `B`、
端点误差上界、阈值、后端标签和判定摘要。两个盒子的关系是

```text
K_naive(X) subset int(X)
B = X intersect K_naive(X)
U_cert(x_hat) = max_j max(|x_hat_j - B.lower_j|, |x_hat_j - B.upper_j|)
```

签发时从已验证的证明盒出发，用固定 naive Krawczyk 算子重新生成规范证明，因此仿射后端
产生的接受判定也能被同一个最小复核器重放。复核器逐位核对 `A`、`b`、`x_hat` 和摘要，
重算 `K_naive(X) subset int(X)`、交集 `B`、端点误差上界，并要求
`U_cert(x_hat) <= epsilon`。`B` 是真实解的严格包围，故端点公式给出候选误差上界。

### 拒绝证书

拒绝证书携带 `d_lower`、`r_lower`、`norm_upper`、阈值和摘要。复核器只重算区间残差、
矩阵行范数上界与向下舍入的商，并要求

```text
d_lower = next_down(r_lower / norm_upper) > epsilon
```

伪造的盒、端点、上界、后端标签、阈值、候选或摘要都不能通过复核。

### 矛盾拒绝证书

矛盾证书携带完整的 `A`、`b`、近似逆 `R`、矛盾发生时的盒 `X`、固定 naive 算子重放出的
`K_naive(X)` 端点，以及摘要。签发时从 `X` 重新计算固定 naive 图像：只要存在一个分量满足

```text
X_j intersect K_j(X) = empty
```

才签发证书；仿射后端发现、但固定 naive 算子无法复现的矛盾不签发，报告保持
`certificate == None` 并点名不可重放路径。复核器逐位核对 `A`、`b`、`K` 端点与摘要，重算
同一个 `K_naive(X)`，并要求同一分量交集为空。伪造的盒端点、`K` 端点、`R`、候选或摘要都
不能通过复核。该证书证明 `X` 内无解，与触发本次判定的候选无关。

### 复核器信任边界

`verify_certificate` 只做位级输入一致性检查、固定区间乘加、固定的 naive Krawczyk 重放
（接受检查严格包含，矛盾检查至少一个分量交集为空）与比较；它不运行膨胀循环、不选择
后端、不运行 Neumann 估计或任何回退策略。
复核器仍必须信任其自身的区间算术、`Float` 向外舍入和固定 Krawczyk 公式。这只把可信
计算基（TCB）从完整判定引擎缩小到最小复核器，并不把 TCB 归零。

## 回归含义

同一候选在包含它的不同初始盒中必须得到一致判定。若一个包含候选的宽盒返回
`Certified`，而同一候选在另一个包含盒中返回 `Rejected`，则至少有一个判定违反了本契约。
近真解哨兵 `x_hat = x` 在上界证书存在且 `U(x_hat) <= epsilon` 时不得被判为
`Rejected`。
