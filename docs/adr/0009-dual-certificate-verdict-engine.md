# ADR-0009: Dual-certificate verdict engine

## Status

Accepted, 2026-12-08.

## Context

The original review rejected the credibility verdict because it was not a
certificate about the candidate. The implementation checked that the caller's
`initial_box` contained the candidate and then accepted when interval Newton
produced a narrow certified box. A candidate displaced by 50 units could still
be reported as `NoContradictionFound` because the narrow box around the true
solution was never compared with the candidate.

The reproduction is fixed in `src/verification/credibility_repro_test.mbt`:

```text
A = [[4, 1, 0], [1, 3, 1], [0, 1, 2]]
x* = [1, 2, 3]
b = A x* = [6, 10, 8]
x_hat = x* + 50 e1 = [51, 2, 3]
epsilon = 1.0e-5
```

The loose initial box contains both `x*` and `x_hat`. Interval Newton certifies
a box of radius `9.953977e-6`, but that box excludes `x_hat`. The old verdict was
`NoContradictionFound`; the contract requires `Rejected`.

The stage-0 RED record, preserved in
`.github/project/prs/00-verdict-repro.md`, was:

```text
[hp0200/moonbit-iterative-solvers] test verification/credibility_repro_test.mbt:54 ("credibility rejects a candidate outside the certified box") failed: src/verification/credibility_repro_test.mbt:56:3-56:44@hp0200/moonbit-iterative-solvers FAILED: `"NoContradictionFound" != "Rejected"`
diff:
-"NoContradictionFound" +"Rejected"
[hp0200/moonbit-iterative-solvers] test verification/credibility_repro_test.mbt:61 ("credibility verdict is independent of containment-box tightness") failed: src/verification/credibility_repro_test.mbt:68:3-68:39@hp0200/moonbit-iterative-solvers FAILED: `"NoContradictionFound" != "Rejected"`
diff:
-"NoContradictionFound" +"Rejected"
Total tests: 44, passed: 42, failed: 2.
```

The exact-solution sentinel passed in the same run. Tests a and b were then
re-enabled and turned green by the lower-bound veto. The governing document is
`docs/verification-contract.md`.

## Decision 1: Two certificates, one verdict

A terminal verdict is backed by one of two candidate-specific certificates:

- `Rejected` requires a strict candidate error lower-bound certificate
  `L(x_hat) > epsilon`.
- `NoContradictionFound` requires a strict candidate error upper-bound
  certificate `U(x_hat) <= epsilon`.
- `NotVerifiableFromResidual` means neither certificate decided the candidate.
  It is not a terminal certificate and never carries one.

The implementation principle is:

> 判断用最前的最强后端，证明统一用 naive 规范重放。

The verdict path may use the strongest available backend at the front (the
affine Krawczyk backend by default). Certificate issuance and replay always
canonicalize through the fixed naive Krawczyk operator, so an affine-produced
acceptance and a naive-produced acceptance share one minimal replay format.
This keeps the trusted computing base (TCB) of `verify_certificate` smaller than
the complete verdict engine.

The coverage matrix in `docs/verification-contract.md` §证书覆盖矩阵 records
the split: residual veto refutations, Newton contradictions, and candidate
acceptances are replayable; the two kappa paths are deliberately not.

## Decision 2: Endpoint certificates, not half-width plus distance

The first candidate-aware proposal bounded the error by
`d(x_hat, B) + rad(B)`, where `d` is the distance to the nearest face of the
certified box and `rad` is its half-width. The 240-case audit corpus falsified
this as a general upper bound: the stage record counted 24/240 cases where it
understated the candidate error. A 2026-12-08 recheck with the current fixed-seed
240-case corpus measured `distance + interval_radius` against the endpoint
certificate and found 240/240 endpoint understatements, of which 16/240 were
below the true error. The numerator depends on the corpus and box asymmetry; the
falsification does not. If the true solution sits on the far face of an
asymmetric box, adding only the half-width is insufficient.

The accepted formula is componentwise and endpoint-exact:

```text
U(x_hat) = max_j max(
    next_up(|x_hat_j - B.lower_j|),
    next_up(|x_hat_j - B.upper_j|)
)
```

Every subtraction and the final maximum are rounded upward. Because the absolute
value on an interval attains its maximum at an endpoint, `x*_j in B_j` implies
`|x_hat_j - x*_j| <= U_j`; the maximum over components gives the infinity-norm
upper bound. `distance_to_box_upper` remains a diagnostic and a component of the
report, but it is not combined with a half-width to form the certificate.

Consequences fixed by the contract:

- A candidate inside the certified box is not automatically accepted.
- A candidate outside the certified box is not automatically rejected.
- A narrow box is not an acceptance condition.
- The initial box containing the candidate is only a Newton-entry precondition.

Evidence locations: `src/verification/enclosure_acceptance_test.mbt` (including
the 240-case soundness corpus), `docs/verification-contract.md` §Krawczyk
候选包围证书, and commit `2b52d10`.

## Decision 3: Interval residual certificates for the veto

The first lower-bound gate used a floating-point recomputation of `b - A x_hat`.
That is not a certificate: catastrophic cancellation can make the floating
residual much larger than the true residual, producing a false `Rejected`.
`src/verification/credibility_lower_bound_test.mbt` constructs such a case with
large, nearly cancelling products.

The gate now computes each residual row as a point/interval enclosure:

```text
R_i = [b_i, b_i] - sum_j ([a_ij, a_ij] * [x_hat_j, x_hat_j])
```

using only the existing outward-rounded `Interval` operations. The lower bound is

```text
abs_lower([l, u]) = 0                  if l <= 0 <= u
                  = min(|l|, |u|)      otherwise
r_lower = next_down(max_i abs_lower(R_i))
norm_upper = next_up(row absolute-sum upper bound of A)
d_lower = next_down(r_lower / norm_upper)
```

The certificate chain is

```text
||x - x_hat||_inf >= ||b - A x_hat||_inf / ||A||_inf
                   >= r_lower / norm_upper
                   >= d_lower.
```

The gate runs immediately after input validation, before any `initial_box`,
interval Newton, or `strict_kappa_report` path. If the interval certificate is
unavailable (overflow, invalid interval, NaN, or non-finite input), the gate is
skipped conservatively; it never panics and never falls back to the floating
approximation. This replaced the 38-line `residual_inf_norm_lower`
approximation in commit `eeb4ba2` (`115` insertions, `52` deletions in
`credibility.mbt`).

The older kappa lower veto removed in `main@04c65e6` was mathematically wrong:
a lower bound on the condition number cannot supply the direction needed for a
candidate error bound. The interval residual gate is a different, correct
lower-bound argument. The kappa lower check remains as the second gate.

## Decision 4: The affine engine and its honest benefit

The affine Krawczyk twin shares one symbolic promotion of `A` across the
`A x0` and `R A (X - x0)` consumptions. It is not universally tighter. The
measured benefit has three parts:

1. **Boundary flips:** `10/10` witness cases move from naive
   `NotVerifiable` to affine `ProvenBounded` in
   `src/verification/affine_krawczyk_test.mbt`.
2. **Chain width:** the 200-chain, 2400-sample corpus reports a median
   affine/naive width ratio of `0.6578946566686602` with zero containment or
   width violations.
3. **No structural benefit on point/diagonal matrices:** the 36-case accepted
   corpus reports `median_bound_ratio = 1.0`. When there is no interval
   dependency to recover, sharing symbols does not buy width.

The affine backend is the default, with the naive backend retained for replay
and A/B audit (commit `6f8067b`). P3 is closed on evidence: the witness corpus
flips 10/10, the chain corpus has zero violations and a median ratio below one,
the acceptance corpus has zero flips, zero bound violations, and zero false
accepts, and the veto-parity corpus is identical across backends.

Kappa certificates are explicitly deferred. Issuing a κ-strict-lower rejection
certificate or a κ-strict-upper acceptance certificate would require replaying
the whole Neumann upper-bound chain in `verify_certificate`, substantially
enlarging the TCB. The contract therefore keeps both rows at
`certificate == None`, names the path in `reason`, and records the decision and
trigger condition for a later stage.

## Verification methodology: prompts are also inputs under test

Three upstream formulas were treated as hypotheses, not instructions:

1. **`rad + dist` upper bound:** falsified by the 240-case corpus; replaced by
   the endpoint maximum.
2. **Wrong bound direction:** the earlier kappa lower veto used a quantity in
   the wrong direction for a candidate error bound; removed in `04c65e6`.
   A single scalar cannot certify both safe acceptance and safe rejection.
3. **Existential versus universal predicate:** a box proof is universal over
   the box; checking that one candidate is contained is existential and cannot
   transfer to an error bound. The candidate-specific upper/lower certificates
   replace box-membership reasoning.

Each replacement followed the same loop: fixed corpus, RED assertion, minimal
implementation, green gate, then contract text. No formula was accepted because
it was stated confidently in a prompt or review.

## Formal verification boundary

`proofs/affine` is an isolated, proof-only integer-skeleton module. The current
`moon prove` run proves 17 goals across six packages:

| Package | Goals proved |
| --- | ---: |
| `radius` | 8 |
| `add_abs` | 1 |
| `add_box` | 2 |
| `mul_abs` | 2 |
| `mul_box` | 2 |
| `mul_direct_2sym` | 2 |

Four negative controls are `cannot prove` only at the timeout level, not at the
countermodel level: `neg_radius`, `neg_add_radius`, `neg_add_box`, and
`neg_mul_box`. The shared-noise two-symbol limitation `lim_shared_2sym` is
archived at `0/2` proved (timeout). Its one-symbol contraction
`lim_shared_1sym` is proved at `2/2`; this is a bounded retry, not a weakening
of the required independent-residual product target.

The proof model is **not** the production implementation. It uses exact `Int32`
and `FixedArray[Int32]` with no rounding and fixed dimension. The production
`Float`/IEEE-754 path, including `next_up` and `next_down`, is outside the proof
and is covered by sampled containment, chain, and forgery corpora. This boundary
is stated in three places:

1. `proofs/affine/README.md` §Boundary statement.
2. `docs/formal-verification-probe.md` §边界声明.
3. `docs/adr/0008-proof-package-boundary.md` (Decision and Consequences).

## Coverage gaps and next stage

The current matrix is deliberately not 100%:

- κ strict lower rejection: `0/66` certificates, path named in `reason`.
- κ strict upper acceptance: `0/30` certificates, path named in `reason`.
- All other terminal paths in the audit corpus are replayable: residual
  refutation `70/70`, Newton contradiction `42/42`, acceptance `74/74`.

The next stage for a 100% terminal-certificate promise is to add the Neumann
upper-bound chain to the minimal verifier. That is a TCB expansion, not a
formality, so it is scheduled separately and must not be implied by the current
contract.

## Consequences

- The verdict object is always the candidate `x_hat`, never the initial box.
- `NoContradictionFound` and `Rejected` are certificate-backed where the
  coverage matrix says so; `NotVerifiableFromResidual` is certificate-free.
- The affine backend may decide; the naive backend proves.
- The proof package and production package remain separate, with no runtime
  dependency and no `moon prove` in production CI.
- The audited numbers live in `docs/audit-report.md`, generated by
  `src/verification/audit_master_test.mbt`.
