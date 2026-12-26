# 验证判定契约

本文固定 `judge(A, b, x_hat, epsilon)` 的判定语义。终态类型只有两种：

```text
Judgment = Proven(Proof) | NotVerifiable(advice)
Proof    = RefutationCertificate | EnclosureCertificate
```

没有第三种终态，也没有“无证书的终态”：任何路径都不能构造未被证明的接受或拒绝。
历史 API `verify_solution_with_credibility` 仍返回三态报告，但它只是这一证明门的适配层：
无匹配证书的 `NoContradictionFound` / `Rejected` 必须降级为
`NotVerifiableFromResidual`，并把原因留在 `advice`。

报告适配层中的历史名称为：

| 契约状态 | 公开枚举 | 含义 |
| --- | --- | --- |
| `Certified` | `NoContradictionFound` | 候选自身存在满足阈值的 `EnclosureCertificate` |
| `Rejected` | `Rejected` | 候选自身存在超过阈值的 `RefutationCertificate` |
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
5. 调用方供盒满足 `X_j intersect K_j(X) = empty`。这证明“您提供的盒内无解”，是盒级
   附注，不产生候选判决，也不签发候选级拒绝证书。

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

- 区间残差下界证书是唯一的候选拒绝来源：证书可用且 `d_lower > epsilon` 时，签发
  `RefutationCertificate`。证书不可用时跳过该门，不得用近似值替代。
- Krawczyk / 自认证膨胀的 `ProvenBounded(B)` 计算候选端点上界
  `U_enclosure(x_hat)`。只有 `U_enclosure(x_hat) <= epsilon` 且固定 naive 重放成功时，
  才签发 `EnclosureCertificate`。认证框是否包含候选只影响迭代入口，不是接受条件。
- κ 下界与调用方盒矛盾不是终态证明来源：拒绝侧 κ 下界只进入 `advice`，类型上不可达
  `Rejected`；接受侧 κ 下界可作为 `KappaLowerCertificate` 附证嵌入已接受的
  `EnclosureCertificate`（`AcceptanceCertificate.kappa_lower`），并须通过逐位重放，
  不触发 `Rejected`；超阈值时拒绝签发附证而不是拒绝候选。盒矛盾只证明盒内无解。
  κ 上界以 `KBoundEnclosure` 证据嵌入已接受的 `EnclosureCertificate`，并须通过 naive
  接受重放；以上证据都不是第三终态通道。
- 默认请求后端为 `Affine`，但仅在 `hull_safe` 通过（仿射像有限、有序、且不越出 naive 组件）
  时参与终态路径；证书签发与复核固定 naive Krawczyk 算子，仿射与 naive 不一致时以 naive
  为准并记 `Fallback`。B5 冻结反例已修复到 10^7 采样 0 命中。
  `AcceptanceCertificate.affine_image : IntervalVector?` 仅做接受侧 O(n)
  `hull_safe(affine, naive_image)` 对账，不一致失败关闭；签发失败不覆写 verdict
  （`affine_image=None`）；拒绝侧零改动。

若没有可重放的候选级证书，返回 `NotVerifiable`。无效输入、非有限值和向外舍入失败同样
失败关闭为 `NotVerifiable`，不得返回带 NaN 的证明结果。

### P2 证明核算的边界约束

下列约束只加强证书所依赖的运算核，不改判决三态、证书类型或 advice 降级路径。
本节涉及的 `d̲`、`γ_n`、`fallback_active`、`raw_width_misses`、
`unrounded_undercounts`、`advisory-only`、`naive sound hull` 以及
“赋值级 / timeout 级”负对照术语，口径定义见 `docs/audit-report.md` 的
“口径声明”节；本契约的语义不因该术语表而改变。

- **区间核失败关闭**：`Interval` 只接受有限端点且 `lower <= upper` 的输入。NaN、正负
  无穷、空区间、形状错误和向外舍入溢出一律返回 `Err(InvalidInterval)`（除零返回
  `Err(DivisionByZero)`）。算术与 `interval_matvec` 不传播 NaN，也不把无效区间当作
  `[0,0]`。`IntervalVector::norm_inf` / `radius` 对无效分量或半径溢出同样失败关闭。
- **仿射 clip 与形态 B 对账**：交集后向内收缩的旧 clip 已删除。当前 `mul` 只在仿射结果
  已包含于 naive 区间时保留它，否则回退为 naive 乘积区间这一独立已证超集；回退只能放宽，
  不能向内裁掉真值。默认后端 `Affine` 仍以 `hull_safe` 为门控，证书重放固定 naive；
  `AcceptanceCertificate.affine_image` 仅做 O(n) `hull_safe(value, image)` 对账（不重算
  仿射算子，不是形态 A），失败即证书验签失败关闭。
- **残差 gamma 余量**：仿射二次残差吸收显式乘以
  `next_up(1 + gamma_n)`，其中 `gamma_n = n*u/(1-n*u)`、`u = 2^-24`，`n` 由求和项数
  推导。该余量使残差吸收对精确 Double 参照不再低估；它不是手调常数，也不改变
  `r_lower` 的区间残差证书链。
- **κ 证据**：κ 上界只作为 `KBoundEnclosure` 证据嵌入已接受的 `EnclosureCertificate`；
  签发与复核都重放 fixed-naive 接受包围。κ 下界在拒绝侧只进入 `JudgmentAdvice`，类型上
  不可达 `Rejected`；在接受侧以 `KappaLowerCertificate` 附证接入
  `AcceptanceCertificate.kappa_lower`，超阈值时拒绝签发附证并逐位重放，不触发 `Rejected`。
- **证明对象**：`proofs/affine` 的 21 个整数骨架目标证明无舍入、有界维度不变量（hull
  端点覆盖与 gamma 余量因子）；`next_up_bridge`（7 条 lemma）与 `float_hull_bridge`
  （4 条 lemma）以 Int32 位模式桥接 next_up/next_down 与端点外扩不变式。它们都不是生产
  Float/IEEE-754 实现的完整形式化证明，不建模指数/尾数分解、次正规数舍入、NaN 传播或
  32 位溢出；生产实现仍由采样、链式语料、负对照和审计计数覆盖。

## 可重放证明门

`judge` 的终态只允许：

```text
Proven(RefutationCertificate)       断言 L(x_hat) > epsilon
Proven(EnclosureCertificate)        断言 U(x_hat) <= epsilon
NotVerifiable(advice)               不形成终态
```

### 证书覆盖矩阵

以下数字全部来自测试运行时计数器；没有终态可以在没有匹配证书时通过运行时适配层。

| 门禁路径 | 终态 | 证书 | 语料来源 | 覆盖计数 |
| --- | --- | --- | --- | ---: |
| 前置区间残差下界否决 | `Rejected` | `RefutationCertificate` | 失败模式明显档 | 70 / 70 |
| 候选包围 / 自认证膨胀接受 | `Accepted` | `EnclosureCertificate` | 失败模式近真 70 + 中间 50 | 120 / 120 |
| κ 下界（拒绝侧第二道） | 无终态 | 无（`certificate=None` + advice） | 构造审计 30 | 终态拒绝 0；advice 30 / 30 |
| κ 下界（接受侧附证） | `Accepted` 由既有 Enclosure 承载 | `KappaLowerCertificate` 附证嵌入 `AcceptanceCertificate.kappa_lower`，逐位重放 | 构造审计 30 | 接受证书 kappa_lower 30 / 30；重放一致 30 / 30；缺失 0 |
| κ 上界（接受侧） | `Accepted` 由既有 Enclosure 承载 | `KBoundEnclosure` 证据嵌入 `EnclosureCertificate`，naive 重放 | 构造审计 30 | κ-bound 30 / 30；naive 一致 30 / 30；降级 0 |
| 仿射带证对账（形态 B） | `Accepted` 由既有 Enclosure 承载 | `affine_image : IntervalVector?`，复核器只做 O(n) `hull_safe` | 固定构造 27 | 签发 27 / 27；一致 27 / 27；收紧 27 / 27；负对照 9 / 9 拒 |
| 调用方盒 Newton 矛盾 | 无终态 | `BoxExclusionWitness` | 构造审计 30 + 12 | 附注见证 42 / 42 |
| 无证终态不变量 | — | — | `judge` 480 例 | 0 / 480 |
| 声明错位不变量 | — | — | `judge` 480 例 | 0 / 480 |
| 恶意供盒 × 近真候选 | 无终态 | 无 | `judge` 对抗语料 | 误杀 0 / 240 |

中间档的 50 个接受全部建立 `EnclosureCertificate`，逐例满足

```text
true_error <= certificate.endpoint_error_upper <= threshold
```

其余 20 例为 `NotVerifiable`。失败模式明显档的 70 个拒绝全部建立可复核
`RefutationCertificate`。`NotVerifiable` 永不携带证书。

### 类型层的无证终态禁令

`Judgment` 只有 `Proven` 与 `NotVerifiable` 两个构造器，且 `Proven` 只能包装
`RefutationCertificate` 或 `EnclosureCertificate`。因此不存在“无证明的接受/拒绝”这一
类型值。旧 `CredibilityReport` 是适配层：若 `NoContradictionFound` 没有 `Acceptance`
证书，或 `Rejected` 没有 `Refutation` 证书，运行时会把它降级为
`NotVerifiableFromResidual`，并保留 `advice`。

### 证书语义

### 接受证书

接受证书携带完整的 `A`、`b`、候选 `x_hat`、近似逆 `R`、证明盒 `X`、认证盒 `B`、
端点误差上界、阈值、后端标签、判定摘要，以及可选证据字段
`kappa_bound : KBoundEnclosureCertificate?`、`kappa_lower : KappaLowerCertificate?` 与
`affine_image : IntervalVector?`。两个盒子的关系是

```text
K_naive(X) subset int(X)
B = X intersect K_naive(X)
U_cert(x_hat) = max_j max(|x_hat_j - B.lower_j|, |x_hat_j - B.upper_j|)
```

签发时从已验证的证明盒出发，用固定 naive Krawczyk 算子重新生成规范证明，因此仿射后端
产生的接受判定也能被同一个最小复核器重放。复核器逐位核对 `A`、`b`、`x_hat` 和摘要，
重算 `K_naive(X) subset int(X)`、交集 `B`、端点误差上界，并要求
`U_cert(x_hat) <= epsilon`。`B` 是真实解的严格包围，故端点公式给出候选误差上界。
复核器对可选证据字段分别在 `verify_kappa_bound_certificate`、`verify_kappa_lower_certificate`
与 O(n) `hull_safe(value, image)` 中对账；任一失败均返回 false（失败关闭），不产生新的接受或拒绝终态。

### 拒绝证书

拒绝证书携带 `d_lower`、`r_lower`、`norm_upper`、阈值和摘要。复核器只重算区间残差、
矩阵行范数上界与向下舍入的商，并要求

```text
d_lower = next_down(r_lower / norm_upper) > epsilon
```

伪造的盒、端点、上界、后端标签、阈值、候选或摘要都不能通过复核。

### 盒排除见证

旧 `ContradictionCertificate` 仅作为盒排除见证保留。它携带完整的 `A`、`b`、近似逆 `R`、
矛盾发生时的盒 `X`、固定 naive 算子重放出的 `K_naive(X)` 端点，以及摘要。签发时从
`X` 重新计算固定 naive 图像：只要存在一个分量满足

```text
X_j intersect K_j(X) = empty
```

才生成见证；仿射后端发现、但固定 naive 算子无法复现的矛盾不生成见证。复核器逐位核对
`A`、`b`、`K` 端点与摘要，重算同一个 `K_naive(X)`，并要求同一分量交集为空。该见证只证明
“您提供的盒内无解，仅供参考，不构成对候选的判定”，**不可独立支撑对候选的拒绝**。
`judge` 永远不会把它放进 `Proof`。

### 复核器信任边界

`verify_certificate` 只做位级输入一致性检查、固定区间乘加、固定的 naive Krawczyk 重放
（接受检查严格包含，盒排除见证检查至少一个分量交集为空）、`verify_kappa_bound_certificate`
对 κ 上界链的重算重放、`verify_kappa_lower_certificate` 的逐位重放，以及可选 `affine_image`
的 O(n) `hull_safe` 对账与比较；它不运行膨胀循环、不选择后端、不运行自适应回退策略。
复核器仍必须信任其自身的区间算术、`Float` 向外舍入、固定 Krawczyk 公式与
`compute_kappa_upper` / `strict_residual_bound` 重算路径。这只把可信计算基（TCB）从完整
判定引擎缩小到最小复核器，并不把 TCB 归零。

## 回归含义

同一候选的终态只能由候选级 `EnclosureCertificate` / `RefutationCertificate` 决定。
调用方初始盒只影响迭代入口；盒矛盾只能作为 advice。若调用方提供恶意盒，使
`X_j intersect K_j(X) = empty`，不得因此把误差仍小于阈值的候选判为 `Proven(Refutation)`。
近真解哨兵 `x_hat = x` 在上界证书存在且 `U(x_hat) <= epsilon` 时不得被判为
`Proven(Refutation)`。
