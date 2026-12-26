# Affine enclosure proof package

This directory is an isolated, proof-only MoonBit module. It is not imported by
`hp0200/moonbit-iterative-solvers`, it is outside the production `source = "src"`
tree, and its whitelisted packages are proved by the Linux CI `formal-verify` job
(`.github/workflows/ci.yml`; `why3.ci.conf`; proof reports archived as
`formal-verify-proof-reports`).

## Boundary statement

> 已证明对象为无舍入、有界维度整数骨架与 `Int32` 位模式桥接；生产 Float/IEEE-754
> 实现（含 next_up/next_down）不在完整形式化证明范围内，由采样包含语料（500 例违例 0）、
> 链式语料（200 条违例 0）、伪造语料（放行 0）覆盖；位模式桥接不建模指数/尾数分解、
> 次正规数舍入、NaN 传播，模型与实现的对应关系仍以审计与 CI transcript 为准。

The proof model uses `Int32` and `FixedArray[Int32]`. In the MoonBit proof
prelude, `Int32` is lowered to a **mathematical integer**, so arithmetic overflow
is not modeled. The fixed coefficient dimension is two symbols: a center plus two
coefficients, i.e. `a0 + a1*e1 + a2*e2` with `e1,e2` in the concrete box.

## Proved goals

| Package | Goal | Result |
| --- | --- | --- |
| `src/radius` | `radius = |center| + |c1| + |c2|` is nonnegative; the array form is checked against `FixedArray[Int32]` with `length == 3` | proved |
| `src/add_abs` | `|a1+b1| + |a2+b2| <= (|a1|+|a2|) + (|b1|+|b2|)` | proved |
| `src/add_box` | Interval/Minkowski add baseline: `x in ca±ra`, `y in cb±rb` implies `x+y in (ca+cb)±(ra+rb)` | proved |
| `src/mul_abs` | The explicit eight-term residual `sum |a_i*b_j|` equals `ha*rb + hb*ra + ra*rb` once `ha=|a0|`, `hb=|b0|`, `ra=|a1|+|a2|`, `rb=|b1|+|b2|` | proved |
| `src/mul_box` | Product core: with the factored residual radius, `x*y in a0*b0 ± r` | proved |
| `src/mul_direct_2sym` | Direct two-symbol product enclosure with the explicit eight-term absolute residual | proved |
| `src/hull_safe` | `sound_hull_covers`: `[lower, upper]` inside `[center-radius, center+radius]` implies `center-radius <= x <= center+radius` | proved |
| `src/residual_margin` | `gamma_factor_covers_residual`: `(1+γ_n)` factor bounds the unrounded residual | proved |
| `src/next_up_bridge` | 7 bit-pattern lemmas: order key and next_up/next_down steps, aligned with the production 0.0/-0.0 zero special cases | Linux CI `formal-verify` |
| `src/float_hull_bridge` | 4 bit-pattern lemmas: outward endpoint expansion never shrinks and residual-margin scaling is monotone | Linux CI `formal-verify` |

The add baseline is the standard interval/Minkowski statement. The separate
`add_abs` lemma shows the affine coefficient radius is no wider than that
baseline. The product goal is stated directly in `mul_direct_2sym`, so the
eight-term residual is not hidden behind an untrusted assumption.

## Audit packages

These packages are intentionally expected to fail. They are kept in separate
packages so a false postcondition cannot be assumed as an axiom by a neighbouring
goal.

| Package | Purpose | Expected result |
| --- | --- | --- |
| `src/neg_radius` | Wrong radius sign | cannot prove |
| `src/neg_add_radius` | Reversed triangle inequality | cannot prove |
| `src/neg_add_box` | Wrong add endpoint | cannot prove |
| `src/neg_mul_box` | Off-by-one product upper bound | cannot prove |
| `src/neg_clip_shrink` | Old inward clip regression | cannot prove |
| `src/neg_hull_radius` | Hull radius regression | cannot prove |
| `src/neg_residual_margin` | Residual margin regression | cannot prove |
| `src/lim_shared_2sym` | Stronger shared-noise two-symbol product bound | cannot prove (timeout) |
| `src/lim_shared_1sym` | Contraction of the preceding limitation to one symbol | proved |

`lim_shared_2sym` is **not** a weakening of the required product target. It is a
stronger correlation-aware statement that removes the fresh independent residual
symbol. Its failure marks the current bounded SMT limitation; the required
independent-product target in `mul_direct_2sym` is proved.

## Reproduce

Prerequisites (recorded in `docs/formal-verification-probe.md`):

- `moon 0.1.20261102 (ea07287 2026-11-02)`
- `moonc v0.10.19+bee578715`
- Z3 5.5.0 on `PATH`.

`why3.conf` contains machine-local `datadir`, `libdir`, and Z3 paths. Adjust
those three paths if the toolchain is installed elsewhere. Run each package from
this directory, for example:

```powershell
$z3 = "$env:TEMP\z3-5.5.0-x64-win\z3-5.5.0-x64-win\bin"
$env:PATH = $z3 + ";" + $env:PATH

moon prove src/radius --why3-config why3.conf
moon prove src/add_abs --why3-config why3.conf
moon prove src/add_box --why3-config why3.conf
moon prove src/mul_abs --why3-config why3.conf
moon prove src/mul_box --why3-config why3.conf
moon prove src/mul_direct_2sym --why3-config why3.conf
```

Expected negative-control commands:

```powershell
moon prove src/neg_radius --why3-config why3.conf
moon prove src/neg_add_radius --why3-config why3.conf
moon prove src/neg_add_box --why3-config why3.conf
moon prove src/neg_mul_box --why3-config why3.conf
```

Expected limitation commands:

```powershell
moon prove src/lim_shared_2sym --why3-config why3.conf   # timeout
moon prove src/lim_shared_1sym --why3-config why3.conf   # proved
```

The output of the 2026-12-08 run is recorded in
`docs/formal-verification-probe.md`.
