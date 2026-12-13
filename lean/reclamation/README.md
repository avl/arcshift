# Formal proof: an `ArcShift` never points at freed memory

This directory contains a machine-checked proof, written in [Lean 4](https://lean-lang.org/),
that ArcShift's memory reclamation is safe:

> However the threads of a program interleave their `get`, `reload`, `update`, `clone` and
> drop calls, no thread ever reads or writes a node after it has been freed, and every
> `ArcShift` handle always points to a node that is still allocated.

This is the hard part of ArcShift. Every update adds a node to a chain, and old nodes must be
freed while other threads may still be advancing through them. The reference counts, the
`advance_count` window and the janitor's locking and scanning exist to get this right.

The main theorem is `Reclamation.arcshift_never_dangles`, in
[`Reclamation/Main.lean`](Reclamation/Main.lean). This README explains what it proves and what
it assumes, so you don't need to read Lean to follow it.

## What kind of proof this is

The proof is about a *model* of ArcShift: a state machine written in Lean, in
[`Reclamation/Model.lean`](Reclamation/Model.lean). Each thread is a program counter plus a few
local variables. Each step of the machine is one atomic memory operation of one thread, and
follows the corresponding line of [`arcshift/src/lib.rs`](../../arcshift/src/lib.rs). Any
thread may take the next step, so the model covers every interleaving, for any number of
threads and any length of chain.

Lean has checked that the theorem holds in every reachable state of the model. The step that
has *not* been machine-checked is that the model matches the Rust code. That was done by
reading the code. The program points of the model are named after the code they mirror.

## The result

```lean
theorem arcshift_never_dangles {s : State} (hr : Reachable s) :
    s.err = false ∧
    (∀ t ∈ s.threads, ∀ h, t = .idle h → s.alive h) ∧
    (∀ t ∈ s.threads, ∀ n ∈ refs t, s.alive n)
```

In every state `s` that the model can reach from `ArcShift::new`:

* **`s.err = false`: no step has ever touched a freed node.** Every step of the model first
  checks that the node it accesses is still allocated. If it is not, the step sets `err`
  instead of doing anything. The same happens if the strong-advance closure reads the
  `STRONG_DROPPED` sentinel, where the real code would increment it.
* **Every handle is valid.** A thread that holds an `ArcShift` and is between operations
  (`idle h`) points to an allocated node `h`.
* **Every pointer a thread holds is valid.** `refs t` is the set of nodes that thread `t` may
  dereference in its next steps, for example the node it is advancing from and the node it is
  advancing to. All of them are allocated.

## The model

The model includes, step by step:

* `do_advance_impl`, including the `advance_count` window;
* the closures of `do_advance_strong` and `do_advance_weak`: the `strong_count` CAS loop, the
  `0 → 1` pre-increment of the weak count, and giving the count back when a newer node appeared;
* `do_janitor_task`:
  - the first loop (`set_next`, the `advance_count` check, `rightmost_deletable`);
  - the deletion loop (`must_see`, the weak-count check, deallocation, rewiring `prev` and
    clearing `WEAK_HAVE_PREV`);
  - the scan for strong references that yields `NoStrongRefsExist`;
* `do_drop_weak`: the `STRONG_DROPPED` CAS, the CAS on the whole weak-count word, and
  deallocation of the last node;
* `do_update`, including cancellation as in `rcu_maybe`;
* `do_drop_strong`, `clone`, and `reload`/`get` (advance, then janitor).

An idle thread can start any of these operations at any time. `clone` creates a new thread
holding the clone.

### Modelling decisions

* **Sequential consistency.** Steps happen one at a time, and every thread sees every earlier
  step. Most of ArcShift's atomics are `SeqCst`, but 30 are `Relaxed`. The Lean proof says
  nothing about weak-memory effects. A written argument, not machine-checked, shows that every
  `Relaxed` operation can be treated as `SeqCst` (see
  [`../README.md`](../README.md#from-sequential-consistency-to-c11-the-relaxed-operations)).
* **Node ids.** Nodes are numbered in chain order. A node gets its number when `do_update`
  publishes it. Before that only the updating thread can see it, so numbering it earlier would
  not change anything.
* **Janitor locks.** The real janitor locks the start node, then every node to its left, one
  CAS at a time. If any lock fails it releases the ones it took. The model replaces this with
  one atomic step that takes a global lock. Lock acquisition may fail at any time, and whether
  a failed janitor is asked to re-run is chosen freely. This rests on an argument that is *not*
  checked here: a janitor gets past its lock sweep only if it locked every node to its left,
  including the leftmost one, so at most one janitor can be past its lock sweep at a time.
* **Tag bits.** The lock and "disturbed" bits stored in `next` are not modelled. Instead, a CAS
  on `next` may fail spuriously at any time.

### Not covered

* `ArcShiftWeak` handles and `upgrade`. Weak references are counted, but only the ones the
  algorithm takes internally.
* The slow path of `shared_get`, `try_get_mut` and `ArcShiftCell`.
* The payload: when it is dropped, and user `Drop` impls (including re-entrancy).
* Memory leaks. The theorem says nothing is freed too early, not that everything is
  eventually freed.
* Termination and lock-freedom of the loops.
* Weak-memory behaviour, except through the written argument mentioned above.

## How the proof works

The proof finds an *invariant*: a property that holds in the initial state and is preserved
by every step. Every reachable state then satisfies it.

* [`Reclamation/Defs.lean`](Reclamation/Defs.lean) defines the invariant `Inv`. It tracks
  which reference counts and `advance_count` units each thread owns (`wtl`, `stl`, `atl`), and
  which nodes it may dereference (`refs`). `Inv` contains:
  - bounds on the reference counts in terms of what the threads own;
  - facts about the shape of the chain (`next`, `prev`, `WEAK_HAVE_PREV`);
  - the `STRONG_DROPPED` invariant;
  - per-thread invariants for each program point (`TInv`);
  - window protection (`winP`), which says why `advance_count` and `rightmost_deletable` keep
    advances in progress safe;
  - the strong-ref scan invariant (`scan`), which justifies `NoStrongRefsExist`.
* `inv_init` and `inv_step` in [`Reclamation/Main.lean`](Reclamation/Main.lean) show that `Inv`
  holds initially and is preserved, with one lemma per program point (`Steps*.lean`,
  `Grow.lean`, `Clone.lean`). Two of them carry the reclamation argument:
  - `Inv.jx4_ok` (`StepsJ.lean`): a node the janitor frees has no other owner, and no advance
    in progress is moving into it.
  - `Inv.only_node` (`StepsD.lean`): `do_drop_weak` frees the last node only when it is the
    only node left.

Before the invariant was proved, the model and invariant were tested by running them. See
[`validation/`](validation/README.md). The simulator there also confirms that the model
really frees nodes (about 5,800 frees in 3,000 random runs), so the theorem is not true merely
because nothing is ever freed.

## Checking the proof

Install the Lean toolchain with [elan](https://github.com/leanprover/elan). The
`lean-toolchain` file pins the Lean version, and elan downloads it automatically. Then run:

```sh
cd lean/reclamation
lake build
```

This takes under a minute. A successful build means the theorem is proved. The proof uses only
Lean's core library (no Mathlib), and contains no `sorry` (Lean's placeholder for a missing
proof). To confirm that nothing beyond Lean's standard logical axioms is used, add this at the
end of `Reclamation.lean` and run `lake build` again:

```lean
#print axioms Reclamation.arcshift_never_dangles
```

It should report only `propext`, `Classical.choice` and `Quot.sound`.

## Files

| File | Contents |
|---|---|
| `Reclamation/Model.lean` | The state machine |
| `Reclamation/Defs.lean` | Ownership bookkeeping and the invariant `Inv` |
| `Reclamation/Main.lean` | `inv_init`, `inv_step` and the main theorem |
| `Reclamation/Steps*.lean`, `Grow.lean`, `Clone.lean` | One lemma per program point: the step preserves `Inv` |
| `Reclamation/Lemmas.lean`, `Frame.lean`, `Helpers.lean`, `Counter.lean`, `Master.lean`, `Mutex.lean`, `JLocal.lean`, `Gen.lean` | Shared lemmas |
| `validation/` | Simulator, executable invariant checker and deliberate model bugs (not part of the proof) |
| `lakefile.toml`, `lean-toolchain` | Lake project configuration and pinned Lean version |
