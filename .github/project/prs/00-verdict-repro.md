# [verification] Reproduce candidate-independent `NoContradictionFound` verdict

- Issue: 待人工创建；本地归档 [.github/project/issues/00-verdict-repro.md](.github/project/issues/00-verdict-repro.md)
- Issue archive ID: `00` (placeholder because `gh auth status` is not authenticated)
- Branch: `issue0-verdict-repro`
- Base: `origin/main` at `04c65e6`
- Scope: tests and documentation only; no production file is changed

## Summary

The current credibility decision can accept a candidate because the caller's
`initial_box` contains it, even when interval Newton certifies a different,
small box that excludes the candidate. The candidate is never checked against
the certified box, so the verdict depends on the chosen initial box.

This PR adds:

- `src/verification/credibility_repro_test.mbt` with the fixed-point,
  box-independence, and near-solution sentinel cases.
- `docs/verification-contract.md` with the candidate-specific tri-state
  predicates and the non-acceptance rules for initial-box containment and box
  narrowness.

## Reproduction fixture

```text
A = [[4, 1, 0], [1, 3, 1], [0, 1, 2]]
x* = [1, 2, 3]
b = A x* = [6, 10, 8]
x_hat = x* + 50 e1 = [51, 2, 3]
epsilon = 1.0e-5
```

The loose box is
`[0.999994, 51] x [1, 3] x [2, 4]`. It contains both `x*` and `x_hat`.
Interval Newton certifies a box with radius `9.953977e-6 <= epsilon`, but the
certified box does not contain `x_hat`. The current verdict is consequently
`NoContradictionFound`; the contract requires `Rejected`.

The box-independence case also checks a medium box and a tight box containing
the same candidate. The fixed-point and box-independence assertions fail as a
value mismatch, not as a compile error.

## Red output before disabling tests a and b

```text
[hp0200/moonbit-iterative-solvers] test verification/credibility_repro_test.mbt:54 ("credibility rejects a candidate outside the certified box") failed: src/verification/credibility_repro_test.mbt:56:3-56:44@hp0200/moonbit-iterative-solvers FAILED: `"NoContradictionFound" != "Rejected"`
diff:
-"NoContradictionFound" +"Rejected"
[hp0200/moonbit-iterative-solvers] test verification/credibility_repro_test.mbt:61 ("credibility verdict is independent of containment-box tightness") failed: src/verification/credibility_repro_test.mbt:68:3-68:39@hp0200/moonbit-iterative-solvers FAILED: `"NoContradictionFound" != "Rejected"`
diff:
-"NoContradictionFound" +"Rejected"
Total tests: 44, passed: 42, failed: 2.
```

The sentinel test `credibility sentinel does not reject the exact solution`
passed in the same run. Its focused output is:

```text
$ moon test src/verification/credibility_repro_test.mbt --filter "credibility sentinel*" --no-parallelize
Total tests: 1, passed: 1, failed: 0.
```

## CI handling

Tests a and b are commented out in the committed green state with an explicit
comment explaining that they reproduce an expected failure. The issue records
the disable reason and assigns restoration plus the production fix to `N1`.

After disabling, the local gate is:

```text
$ moon test
Total tests: 42, passed: 42, failed: 0.

$ moon check --target wasm-gc
Finished. moon: ran 1 task, now up to date

$ moon fmt --check
Finished. moon: ran 19 tasks, now up to date
```

Remote CI runs on the pushed branch. The first pushed commit
`e83e25fe68c6bbe135efacaa0adc154515841095` passed all four required checks:

```text
check (native):     success
check (js):         success
check (wasm-gc):    success
format check:       success
```

The archived PR still must be created manually because `gh` is not
authenticated; this archive-only follow-up repeats the same CI gate.

## Completion checklist

- [x] Issue archive created and linked in this PR body.
- [x] Branch is `issue0-verdict-repro`; `main` has no new commits.
- [x] Tests a and b are red with assertion mismatches; the verbatim output is
  included above.
- [x] The contract document is included.
- [x] The local CI-equivalent gate is green with tests a and b temporarily
  disabled.
- [x] Remote CI is green on the pushed branch.

Closes #<待人工创建的 Issue 编号>
