# Formal proof: updates become visible in order

This directory contains a machine-checked proof, written in [Lean 4](https://lean-lang.org/),
of the following property of `ArcShift`:

> If two updates A and B happen such that B can know that it happened after A
> (A's `update` call returned before B's `update` call started, in the
> happens-before sense), then any `get` that starts after B's `update` has
> returned sees B's value, or the value of an even newer update. It never
> sees A's value, or the value of any other update that happened before B.

The proof is in [`Visibility.lean`](Visibility.lean). This README explains what it
proves and what it assumes, so you don't need to read Lean to follow it.

"Happens-before" is the ordering from the C11/Rust memory model. B "knows" it
happened after A when, for example, both calls are made by the same thread, or
when A's thread signals B's thread through a channel, a mutex, or `thread::join`
after A returns.

## What kind of proof this is

The proof is about a mathematical *model* of ArcShift executions, not about the
Rust source itself. The model consists of:

* the standard rules of the C11 memory model (which Rust's atomics follow), and
* a small number of facts about individual instructions in
  [`arcshift/src/lib.rs`](../../arcshift/src/lib.rs). Each can be checked by
  reading a single code site. They are listed [below](#assumptions).

Lean has checked that the theorems follow from these assumptions. The step
that has *not* been machine-checked is whether the instruction-level facts
match the Rust code. That was done by reading the code. No tool exists today
that can verify unbounded weak-memory properties of unsafe Rust directly. The
model is a way to make that gap small, explicit and reviewable.
[`CORRESPONDENCE.md`](CORRESPONDENCE.md) writes the inspection down: which part of
the Rust code each part of the model corresponds to, and how to check each
assumption against the code.

## The results

The model describes one execution: a set of events (atomic loads, stores and
CASes on the nodes' `next`/`prev` pointers), the happens-before order between
them, and the chain of nodes. Node 0 is created by `ArcShift::new`, and node
`k+1` is the node linked in behind node `k`. An *update* is one `update` call.
A *get* is one `get` call.

In the Lean statements below, `M.hb X Y` means "X happens-before Y", and a named
argument such as `(hAB : ...)` is a hypothesis of the theorem.

### Main theorems

**`update_order`: updates are ordered in the chain the way they are ordered in time.**

```lean
theorem update_order (A B : Update M) (hAB : M.hb A.finish B.start) : A.pred < B.pred
```

If update A returned before update B started, B's new node lies strictly to the
right of A's in the chain. B can never link its value in "behind" an update it
already knew about.

**`get_sees_update`: a later `get` never stops before B's node.**

```lean
theorem get_sees_update (B : Update M) (G : Get M) (hBG : M.hb B.finish G.start) :
    B.node ≤ G.node
```

If update B returned before `get` G started, G returns B's node or a node
further to the right, meaning a newer value. This also covers the fast path of
`get`, which loads `next` with `Ordering::Relaxed`.

**`get_never_returns_older`: a later `get` never returns a stale value.**

```lean
theorem get_never_returns_older (C B : Update M) (G : Get M)
    (hCB : M.hb C.finish B.start) (hBG : M.hb B.finish G.start) : G.node ≠ C.node
```

If update C finished before update B started, and B finished before `get` G
started, G does not return C's value. With C = A: once B has finished, a later
`get` never returns A's value. The same holds for every update that finished
before B started.

**`get_returns_B`: the property as originally stated.**

```lean
theorem get_returns_B (A B : Update M) (G : Get M)
    (hAB : M.hb A.finish B.start) (hBG : M.hb B.finish G.start)
    (hOnly : G.node = 0 ∨ G.node = A.node ∨ G.node = B.node) :
    G.result = B.value
```

Suppose A finished before B started, B finished before the `get` started, and A
and B are the only updates (`hOnly`). Then the `get` returns exactly the value B
wrote. The "only updates" condition is needed: if a third update runs
concurrently with or after B, returning *its* value is correct behaviour.
`get_never_returns_older` still guarantees that the `get` never goes backwards.

### Supporting theorems

The main theorems rest on these facts. They are proved from the assumptions,
not assumed.

**`next_monotone`: a `next` pointer never goes back to null.**

```lean
theorem next_monotone (w' : M.Event) :
    ∀ (w : M.Event) (n x : Nat) (v : Option Nat),
      M.writes w (.next n) (some x) → M.mo w w' → M.writes w' (.next n) v → v ≠ none
```

Once a write has made node `n`'s `next` non-null, every later write to it (later
in the field's modification order `mo`) is also non-null. This includes the
janitor's splicing and the CASes that only change decoration bits.

**`knowledge`: nobody touches a node before it is published.**

```lean
theorem knowledge (e : M.Event) :
    ∀ n, Uses M.writes M.reads e n → ¬ M.isInitOf e n →
      e = M.publish n ∨ M.hb (M.publish n) e
```

Any event that touches node `n`, or writes a pointer to it, is either:
* part of `n`'s initialisation in the constructor,
* `n`'s publication itself (the `do_update` CAS, or `ArcShift::new` for node 0), or
* happens-after that publication.

**`append_mono`: nodes are linked in chain order.**

```lean
theorem append_mono :
    ∀ {k k' : Nat}, k < k' → k' + 1 < M.numNodes → M.hb (M.append k) (M.append k')
```

If `k < k'`, the CAS that linked node `k+1` happens-before the CAS that linked
node `k'+1`.

### `rcu` is an atomic read-modify-write

[`Rcu.lean`](Rcu.lean) extends this model to `rcu`. It proves that the value an `rcu` call
replaces is exactly the value its closure was given, and that concurrent increments with
`rcu(|x| x + 1)` are never lost. See [`RCU.md`](RCU.md) for the statements and the extra
assumptions.

### The axioms are consistent

```lean
theorem nonvacuous : G.result = (30 : UInt32)
```

If the assumptions contradicted each other, every theorem above would hold
trivially and mean nothing. The file therefore builds one concrete execution:
`new(10)`, `update(20)`, `update(30)`, then `get`. It proves that this execution
satisfies every assumption, and that `get_returns_B` applies to it.

## Assumptions

### Memory-model rules (standard C11, not specific to ArcShift)

* Happens-before is a strict partial order, and executions are finite.
* Each location's writes are totally ordered (modification order).
* **Write-write and write-read coherence.** If a write happens-before another
  access to the same location, that access is ordered after the write, or sees
  it or something newer. This holds for every atomic ordering, including
  `Relaxed`.
* **RMW atomicity.** A successful `compare_exchange` reads the write immediately
  before it in modification order.
* **`SeqCst` loads synchronise.** A `SeqCst` load happens-after the write it reads.
  For `SeqCst` writes this is synchronises-with. For the non-atomic initialisation
  of a freshly allocated node, it follows from the program being free of data races.

### Facts about ArcShift's code (checked by reading `lib.rs`)

The full inspection, with line references, is in [`CORRESPONDENCE.md`](CORRESPONDENCE.md).

* **`next_write_shape`.** After initialisation, every write to a node's `next`
  field is a `compare_exchange` that writes null only if it read null. There
  are no plain stores to `next`. The write sites are:
  * `do_update`: expects null, writes the new node;
  * `ItemHolder::set_next` (janitor splice): writes a non-null node;
  * `lock_node_for_gc`, `unlock_node`, `do_drop_payload_if_possible`: these use
    `decorate(undecorate(current), ...)`, so they change decoration bits only.
* **Initialisation.** A node's fields are initialised once, by the constructor,
  without reading anything. `next` starts as null, and `prev` never points at
  the node itself. Initialisation is sequenced-before the node is published.
* **`pointer_source`: pointers are never guessed.** A thread uses node `n` only
  after one of these:
  * publishing `n` itself;
  * a `SeqCst` load that returned `n`. Every pointer ArcShift dereferences comes
    from a `SeqCst` load. The `Relaxed` loads of `next`/`prev` only feed null
    checks or the expected value of a CAS, apart from test-only debug code.
  * an earlier event that already used `n`. This covers program order, and
    passing an `ArcShift`/`ArcShiftWeak` to another thread, which in safe Rust
    always involves synchronisation.
* Every successful CAS on `next` uses `Ordering::SeqCst`.

### Modelling assumptions

* **Memory safety.** A node's address is not reused while someone still holds a
  pointer to it, so nodes can be identified by allocation rather than address.
  This is the property ArcShift's loom, shuttle and Miri test suites target.
* **`get`.** Whichever path it takes, `get` returns the payload of the node whose
  `next` it last read as null.
* **Payloads are immutable once published.** The proof assumes no
  `try_get_mut` call happens concurrently with the updates and gets.

### Not covered

* The reclamation algorithm itself (reference counts, the janitor's freeing logic). That is
  the subject of the separate proof in [`../reclamation`](../reclamation/README.md).
* `shared_get`, `ArcShiftWeak` and `ArcShiftCell`. `rcu` is covered by `Rcu.lean`, apart from
  the reference it returns (see [`RCU.md`](RCU.md)).
* Termination and lock-freedom of the loops.

## Checking the proof

You need the Lean toolchain. Install it with [elan](https://github.com/leanprover/elan).
The `lean-toolchain` file pins the Lean version, and elan downloads it
automatically. Then run:

```sh
cd lean/visibility
lake build
```

A successful build means every theorem is proved. The file contains no `sorry`
(Lean's placeholder for a missing proof). To confirm that nothing beyond Lean's
standard logical axioms is used, add this at the end of `Visibility.lean` and run
`lake build` again:

```lean
#print axioms ArcShift.get_returns_B
```

It should report only `propext`, `Classical.choice` and `Quot.sound`.

This proof is not run in CI. It doesn't depend on the Rust code at build time.
If the algorithm in `lib.rs` changes, go through the checklist in
[`CORRESPONDENCE.md`](CORRESPONDENCE.md#4-re-checking-after-a-code-change).

## Files

| File | Contents |
|---|---|
| `Visibility.lean` | The model, the theorems and their proofs, and the example execution |
| `Rcu.lean` | The `rcu` theorems, built on the model in `Visibility.lean`, with their own example execution |
| `RCU.md` | Plain-language explanation of `Rcu.lean` and its extra assumptions |
| `CORRESPONDENCE.md` | How the model corresponds to the Rust code, and how to re-check it |
| `inventory.py` | Lists every access to `next`/`prev` in `lib.rs`, as a starting point for re-checking |
| `lakefile.toml`, `lean-toolchain` | Lake project configuration and pinned Lean version |
