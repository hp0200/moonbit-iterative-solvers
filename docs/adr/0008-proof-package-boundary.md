# ADR-0008: Keep the affine proof package outside production

## Status

Accepted, 2026-12-08.

## Context

The production library is a zero-dependency MoonBit module whose numeric core
uses `Float`, `Array[Float]`, and IEEE-754 rounding helpers. MoonBit's current
proof logic does not support `Float` or the production `Array[T]` operations, but
it does support `Int32`, `FixedArray`, contracts, and lemmas. The useful proof
target is therefore an exact, no-rounding integer skeleton of the affine
enclosure algebra, not the production floating-point implementation.

The repository also forbids adding unapproved production packages and forbids
external dependencies in `diagnostics`, `verification`, and `solvers`.

## Decision

Add `proofs/affine` as a separate MoonBit module with its own `moon.mod`. It is
not under the production `source = "src"` tree, has no runtime import from the
production module, and has no production dependencies. `moon prove` is not
invoked by `.github/workflows/ci.yml`.

The proof package models only the bounded two-symbol integer skeleton. It does
not claim that the production `Float` implementation, `next_up`, or `next_down`
are verified. The production behavior continues to be covered by the sampled,
chain, and forgery test corpora.

## Consequences

- Root `moon test`, `moon check`, and `moon fmt --check` are unaffected.
- The proof package can evolve without changing the production API or adding a
  runtime dependency.
- Reproducing proofs requires a local Z3 installation and a machine-local
  `why3.conf`; this is why proof runs stay outside CI.
- Any future attempt to prove the floating-point implementation must add a
  separate rounding model and document the new trusted boundary.
