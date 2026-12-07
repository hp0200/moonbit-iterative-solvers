# [verification] Reproduce candidate-independent `NoContradictionFound` verdict

- Local archive ID: `00` (placeholder; no GitHub issue number was assigned because `gh auth status` reports no authenticated host)
- Suggested labels: `test`
- Branch: `issue0-verdict-repro`
- Scope: tests and documentation only
- Follow-up: `N1` must re-enable the two tests disabled for CI and fix the production verdict logic.

## Problem

`verify_solution_with_credibility` only checks that the caller-supplied `initial_box` contains the candidate `x_hat`. If interval Newton certifies a small box around the true solution, the function returns `NoContradictionFound` when the certified radius is within tolerance, without checking that `x_hat` lies in that certified box.

This makes the verdict depend on an incidental starting box rather than on the candidate. A candidate displaced by 50 units can therefore be reported as having no contradiction found.

## Required reproduction

Add `src/verification/credibility_repro_test.mbt` with three tests:

1. **Fixed-point reproduction** using
   `A = [[4, 1, 0], [1, 3, 1], [0, 1, 2]]`.
   Take a known `x*`, set `b = A x*`, and choose
   `x_hat = x* + 50 * e_k` for one unit vector `e_k`. Use a loose
   `initial_box` containing both `x*` and `x_hat`. Assert `Rejected`.
   The current implementation is expected to return `NoContradictionFound`,
   so the assertion should fail as a mismatch, not as a compile error.
2. **Box independence** with the same candidate and three containment boxes of
   different tightness. All three verdicts must agree and be `Rejected`.
3. **Near-solution sentinel** with `x_hat = x*`, the same loose box, and an
   assertion that the verdict is not `Rejected`. This test is expected to pass
   before any production fix.

## Documentation

Add `docs/verification-contract.md` defining the tri-state predicate precisely:

- `Certified` iff the candidate error upper-bound certificate is at most `epsilon`.
- `Rejected` iff the candidate error lower-bound certificate is greater than `epsilon`.
- Otherwise `NotVerifiable`.

The document must state explicitly that neither "the initial box contains the
candidate" nor "the box is narrow" is an acceptance condition.

## CI handling

The two expected-failing tests will be commented out after recording their red
output, and this issue records why. This keeps CI green for this test/documentation
stage. `N1` owns restoring the tests and implementing the production fix.

## Acceptance checks

- [ ] Issue archive is linked from the PR.
- [ ] Branch is `issue0-verdict-repro`; `main` has no new commits.
- [ ] Red output for tests 1 and 2 is pasted verbatim in the PR.
- [ ] The contract document is included.
- [ ] CI is green with tests 1 and 2 temporarily disabled.
- [ ] Tests 1 and 2 remain tied to this issue for restoration in `N1`.
