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
   最终认证框内，也不说明候选误差满足阈值。
2. 某个认证框很窄。窄框只有在同时证明候选属于该框、并由该框导出候选特定的
   `U(x_hat) <= epsilon` 时，才能支持 `Certified`。
3. 某个认证框排除了候选。此时框的半径与候选无关，不能把该半径当作候选误差上界；窄框
   排除候选也不能被解释为 `Certified`。
4. 区间 Newton 满足 `K(X) subset int(X)`。这证明对应框内的存在性与唯一性前提，不等于
   证明任意候选接近真实解；候选参与和候选误差上界必须另外建立。

因此，“初始盒包含候选”既不是接受条件，也不是拒绝条件；“盒窄”同样不是接受条件。
判定对象始终是候选 `x_hat`，不是调用方碰巧选择的初始盒。

## 三类严格路径

- Neumann 级数严格上界可以产生候选特定的 `U(x_hat)`；上界不超过 `epsilon` 时返回
  `Certified`。
- Neumann 级数严格下界或候选包含于其中的区间矛盾可以产生候选特定的
  `L(x_hat)`；下界超过 `epsilon` 时返回 `Rejected`。
- Krawczyk 区间认证只有在认证框同时包含候选并给出候选误差上界时，才能参与
  `Certified`。认证框排除候选时，不得用框半径替代候选证书。

若所有严格路径都只给出跨越阈值的区间、缺少候选特定证书，或输入使证书无法构造，则返回
`NotVerifiable`。无效输入、非有限值和向外舍入失败同样失败关闭为 `NotVerifiable`，不得
返回带 NaN 的 `Certified` 结果。

## 回归含义

同一候选在包含它的不同初始盒中必须得到一致判定。若一个包含候选的宽盒返回
`Certified`，而同一候选在另一个包含盒中返回 `Rejected`，则至少有一个判定违反了本契约。
近真解哨兵 `x_hat = x` 在上界证书存在且 `U(x_hat) <= epsilon` 时不得被判为
`Rejected`。
