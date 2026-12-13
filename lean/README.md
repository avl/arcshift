# Formal proofs for ArcShift

This directory contains machine-checked proofs, written in [Lean 4](https://lean-lang.org/),
about ArcShift's algorithm. They are proofs about *models* of the algorithm, not about the Rust
source itself. Each project's README lists exactly what its model includes, what it assumes,
and how the model was checked against `arcshift/src/lib.rs`.

| Project | Property | Memory model |
|---|---|---|
| [`visibility/`](visibility/README.md) | **Updates become visible in order.** If update B starts after update A has returned, a `get` that starts after B has returned sees B's value or a newer one, never A's. | C11 (axiomatic, includes `Relaxed`) |
| [`visibility/Rcu.lean`](visibility/RCU.md) | **`rcu` is an atomic read-modify-write.** The value an `rcu` replaces is the value its closure was given, so concurrent `rcu(\|x\| x + 1)` calls never lose an increment. | C11 (axiomatic) |
| [`reclamation/`](reclamation/README.md) | **No `ArcShift` ever points at freed memory.** However threads interleave `get`, `reload`, `update`, `clone` and drops, no thread touches a freed node. | Sequential consistency, extended to C11 by a [written argument](#from-sequential-consistency-to-c11-the-relaxed-operations) |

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
  `SeqCst`, but 30 are `Relaxed`, and the Lean model does not account for them.

The step from sequential consistency to C11 is covered by the written argument in the next
section, which goes through every `Relaxed` operation. With it, the chain "reclamation ⇒ memory
safety ⇒ visibility" has no gap, but that step is argued by hand, not machine-checked.

## From sequential consistency to C11: the `Relaxed` operations

### The starting point

In C11 (with the C++20 rules for `SeqCst`, as used by Rust), a program whose atomic operations
are all `SeqCst`, and whose non-atomic accesses do not race, has only sequentially consistent
executions. If every atomic in `lib.rs` were `SeqCst`, the reclamation model would therefore
apply to the real code as it stands. (The three `fence(SeqCst)` calls are no obstacle.) So it is
enough to show that each `Relaxed` operation can be treated as if it were `SeqCst`: every
decision the code makes comes out the same either way.

There are 30 `Relaxed` operations in `arcshift/src/lib.rs`. Twelve are compiled only for tests
or the `validate` feature. The other 18 fall into three patterns. None of them is on a path
where `Relaxed` changes a decision, so none needs to become `SeqCst`.

Two facts about `next` are used throughout. Both follow from the fact that `next` is only
written by `do_update` (CAS from a null pointer), `set_next` (keeps the tag bits) and the
lock, unlock, disturbed and dropped CASes (keep the pointer part):

* **(N1)** The pointer part of `next` starts as null, becomes non-null once, and never becomes
  null again. `set_next` may change it to another non-null pointer.
* **(N2)** The `dropped` tag bit is never cleared once set.

### Not compiled in normal builds (12)

* `debug_all_to_left`: the load of `prev` (`#[cfg(test)]`).
* `ItemHolder::verify`: the two loads of `magic1`/`magic2`, and under loom/shuttle the
  `MAGIC.fetch_add` and the four `fetch_and`/`fetch_or` on the magic fields (all
  `#[cfg(feature = "validate")]`).
* `raw_deallocate_node` and `do_dealloc`: the two stores of `0xdeaddead`/`0xdeaddea2` each
  (`validate` only).

The magic fields are read only by `verify`. The algorithm never reads them, so these
operations cannot affect it.

### Pattern 1: fast-path loads of `next` (6)

`get`, `shared_get` and `reload` each start with a `Relaxed` load of `self.item`'s `next`, in
both the sized and the unsized branch.

* The load reads a node the thread holds a strong reference to. The reclamation theorem says
  that node is allocated (`idle h → alive h`). So the access itself is safe.
* If the load sees null, the thread returns at once: `reload` does nothing, and `get` and
  `shared_get` return the payload of the node the handle already holds. No shared state is
  written. This is the model's idle thread choosing not to start an operation, which the model
  allows in every state. So it does not matter whether `next` really was null.
* If the load sees non-null, the thread enters the slow path (`advance_strong_helper2` or
  `slow_shared_get`). The slow path does not use the loaded value and starts again with a
  `SeqCst` load of the same `next`. This is the model's idle thread starting `reload`, which
  is also allowed in every state. `slow_shared_get` asserts that its `SeqCst` reload of `next`
  is non-null. By read-read coherence it sees the value the `Relaxed` load saw or a later
  one, and by (N1) that is still non-null.

A load writes nothing, so other threads cannot tell when it happened or what it read. A
`Relaxed` load followed by a fence could only add happens-before edges, never remove one.
The payload that `get` returns is kept alive by the strong reference, not by the value of
`next`. (Payload lifetime is outside the reclamation model either way.)

### Pattern 2: loads whose value a `SeqCst` CAS checks (6)

Each of these reads a value that is then used as the expected value of a `SeqCst`
`compare_exchange`. A CAS is a read-modify-write, so it always reads the latest value of the
location. If it succeeds, the guess was exactly the current value, and the result is what a
`SeqCst` load immediately before it would have given. If it fails, nothing is written and the
code retries or backs off. A stale guess can therefore only cause an extra failed CAS. The
model already lets CASes on `next` fail spuriously.

* **`set_next`, initial load of `next`.** Only the CAS seed. The new value keeps the tag bits
  of the seed, and on success those are the current tag bits.
* **`unlock_node`, the load of `next` and the CAS's `Relaxed` failure ordering.** The failure
  value is discarded and the loop reloads. The function returns `is_disturbed()` of the seed,
  and on success the seed is exactly the value the unlock replaced. So the disturbed flag
  cannot be lost.
* **`do_upgrade_weak`, the `Relaxed` failure ordering of the `strong_count` CAS.** The failure
  value is discarded. The `else` branch uses `prior_strong_count`, which came from a `SeqCst`
  load, and the loop starts again with `SeqCst` loads.
* **`slow_shared_get`, the load of `next.strong_count`.** Apart from the CAS seed, the value
  is used once: if it is 0, the function gives back its `advance_count` and returns `None`.
  The caller then makes a full `clone()`. That is also what happens when the CAS fails, and it
  is correct in every state, so a stale 0 only costs speed. A stale non-zero value can only
  make the CAS fail.
* **`do_drop_payload_if_possible`, the load of `next`.** Apart from the CAS seed, the value
  can cause an early return in two cases:
  - The `dropped` bit is set. By (N2) it is still set, so the return is correct.
  - The pointer part is null and `override_rightmost_check` is false. Both callers that pass
    `false` have seen `next` non-null earlier in the same thread. `do_update` wrote the
    non-null pointer itself with its successful CAS. `do_advance_strong`'s closure runs only
    after `do_advance_impl` moved off `a`, which needed a `SeqCst` load of `a.next` that was
    non-null. By coherence (write-read and read-read) and (N1), the `Relaxed` load also sees
    a non-null pointer, so this early return cannot be taken wrongly.

  In the model this function only sets the `dropped` tag bit, which the model does not
  track. The argument above matters for payload drops, not for reclamation.

The load in `slow_shared_get` belongs to the slow path of `shared_get`, which the model does
not cover. The argument is given anyway, so that every `Relaxed` operation has one.

### Pattern 3: reference-count increments by a holder (6)

* `do_clone_strong`: `strong_count.fetch_add(1)`, and the `fetch_sub(1)` that undoes it on
  overflow.
* `do_clone_weak` (`ArcShiftWeak::clone` and `ArcShift::downgrade`): `weak_count.fetch_add(1)`
  and its overflow `fetch_sub(1)`.
* `do_upgrade_weak`: the initial `weak_count.fetch_add(1)` and its overflow `fetch_sub(1)`.

This is the pattern `std::sync::Arc::clone` uses. The argument has three parts.

1. **The arithmetic is exact.** These are read-modify-writes, and all read-modify-writes on
   one location are totally ordered and each reads the latest value. So the counts never
   lose or invent an increment, whatever the ordering. In C++20 a `Relaxed` read-modify-write
   also continues a release sequence, so the `SeqCst` decrements still synchronize through it.
2. **The increment comes before every decrement it could be confused with.** The thread
   already holds a counted reference on the node (the `&self` handle being cloned, downgraded
   or upgraded). That handle is borrowed for the whole call, so it cannot be dropped during
   it, and its later decrement comes after the increment in program order. The new reference
   is returned to the caller, so anything that later drops it is ordered after the increment
   by happens-before. By coherence, both decrements come after the increment in the counter's
   modification order. So the count never drops below the number of live references, as in
   the sequentially consistent model.
3. **A reader that misses the increment decides the same way.** What `Relaxed` changes is
   that a `SeqCst` load in another thread may see the count without the increment (`n`
   instead of `n + 1`). The holder's reference is already included in `n`, so `n ≥ 1`. Every
   load of these counters either feeds a CAS seed (pattern 2: exact on success) or tests a
   predicate that has the same value for `n` and `n + 1`:
   - `strong_count == 0`, `live_strong_count(..) > 0` and `== STRONG_DROPPED`
     (`do_advance_strong`, the janitor's scan, `do_drop_weak`, `do_upgrade_weak`). These are
     false, true and false for any count of at least 1. `STRONG_DROPPED` can only be
     installed by a CAS from 0.
   - The janitor's `weak_count > 1` (keep the node). The janitor only looks at nodes with a
     non-null `next`, and the link from `next` holds one weak count. A node held by a strong
     reference also has the shared weak count that strong references hold, and a node held
     by an `ArcShiftWeak` has that handle's count. Either way the count is at least 2 without
     the increment.
   - `try_get_mut`'s `weak_count == 1` and `strong_count == 1`. The caller holds `&mut self`,
     so the handle being cloned is a different one. If another thread clones a strong handle
     on the same node, the strong count is already at least 2 without the increment. If it
     clones or upgrades a weak handle, the weak count is already at least 2. The one case
     where the first weak-count check can see `n = 1` is a strong handle on the same node
     being downgraded. Its holder still has a strong reference, so `strong_count == 1` can
     only be seen after that holder's `SeqCst` decrement. That decrement synchronizes with
     `try_get_mut`'s `SeqCst` load and comes after the `Relaxed` increment in program order.
     So the second weak-count check sees the increment and refuses. This is the case the
     double check in `try_get_mut` exists for (its case 4).

   Overflow decrements run only after the count passed `MAX_REF_COUNT`, while the thread
   still holds its original reference, and are followed by a panic. The model has no overflow
   and no panics.

Of these, only `do_clone_strong`'s increment is in the reclamation model: it is the model's
`clone` step. `do_clone_weak`, `do_upgrade_weak` and `try_get_mut` are outside the model, and
the argument for them is given for completeness.

### Re-checking after a code change

The argument depends on the following facts. A change that breaks one of them needs a new
argument, or the operation should become `SeqCst`:

* (N1) and (N2): nothing writes a null pointer into `next`, and nothing clears `dropped`.
* Fast paths only read `next`, write nothing to shared state, and the slow path they enter
  starts with its own `SeqCst` load.
* Each Pattern 2 load is used only as a CAS seed or for the early exits listed above. Every
  caller of `do_drop_payload_if_possible` that passes `false` has already seen `next`
  non-null.
* Each Pattern 3 increment is made by a thread holding a reference on the same node.
  Readers of `strong_count` and `weak_count` test only the predicates listed above, or use
  the value as a CAS seed.
* No new `Relaxed` operation: `grep -n 'Ordering::Relaxed' arcshift/src/lib.rs` should list exactly the
  30 operations above, plus one mention in the crate documentation.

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
