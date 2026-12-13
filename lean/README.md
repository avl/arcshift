# Formal proofs for ArcShift

This directory contains machine-checked proofs, written in [Lean 4](https://lean-lang.org/),
about ArcShift's algorithm. They are proofs about *models* of the algorithm, not about the Rust
source itself. Each project's README lists exactly what its model includes, what it assumes,
and how the model was checked against `arcshift/src/lib.rs`.

| Project | Property | Memory model |
|---|---|---|
| [`visibility/`](visibility/README.md) | **Updates become visible in order.** If update B starts after update A has returned, a `get` that starts after B has returned sees B's value or a newer one, never A's. | C11 (axiomatic, includes `Relaxed`) |
| [`visibility/Rcu.lean`](visibility/RCU.md) | **`rcu` is an atomic read-modify-write.** The value an `rcu` replaces is the value its closure was given, so concurrent `rcu(\|x\| x + 1)` calls never lose an increment. | C11 (axiomatic) |
| [`reclamation/`](reclamation/README.md) | **No `ArcShift` ever points at freed memory.** However threads interleave `get`, `reload`, `update`, `clone` and drops, no thread touches a freed node. | Sequential consistency |

Each project builds with `lake build` in its directory. A successful build means every theorem
is proved. None of them contains `sorry`, and they use only Lean's standard axioms (`propext`,
`Classical.choice`, `Quot.sound`).

## How the proofs fit together

The two projects make different assumptions, and each relies on something the other one
provides only in part:

* `visibility` assumes **memory safety**: a node's address is not reused while a pointer to it
  is still held. It proves ordering facts under the full C11 memory model.
* `reclamation` proves memory safety, but only under **sequential consistency**, where every
  thread sees every atomic operation in one global order. Most of ArcShift's atomics are
  `SeqCst`, but about 30 are `Relaxed`. The proof does not account for them.

So the chain "reclamation ⇒ memory safety ⇒ visibility" currently has a gap in the middle: the
step from sequential consistency to C11 is not covered. Closing it with a written argument for
each `Relaxed` operation is planned.

## What these proofs do not cover

The models cover the concurrent algorithm: the chain of nodes, the reference counts and the
janitor. They do not cover the unsafe Rust that implements it (allocation, layout, pointer
casts), panics, user `Drop` impls, or `ArcShiftCell`.

ArcShift's Miri, loom and shuttle test suites cover those parts, because they run the real code
(see the main [README](../README.md)). The proofs complement them. The tests check the real
code, but only for small numbers of threads and operations. The proofs cover any number of
threads and any length of chain, but only for a model.

## Keeping the proofs in sync with the code

None of the proofs reads `lib.rs` when it builds. If the algorithm changes, the models must be
re-checked by hand:

* `visibility`: follow the checklist in
  [`visibility/CORRESPONDENCE.md`](visibility/CORRESPONDENCE.md#4-re-checking-after-a-code-change).
* `reclamation`: the program points in `reclamation/Reclamation/Model.lean` are named after the
  code they mirror. Re-read the changed functions against them.
