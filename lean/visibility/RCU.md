# Formal proof: `rcu` is an atomic read-modify-write

[`Rcu.lean`](Rcu.lean) extends the model in [`Visibility.lean`](Visibility.lean). Build both with `lake build`.

## What is proved

| Theorem | Statement |
|---|---|
| `link_unique` | At most one event ever changes a node's `next` from null to non-null. This follows from the C11 axioms and `next_monotone`, and it is why the chain is a list rather than a tree. |
| `rcu_replaces_input` | When an `rcu` commits, the node directly before its new node in the chain is the node its closure was given. So the value it replaces is the closure's input, and the new value is that same closure call's output. |
| `rcu_sees_earlier` | Take two distinct `rcu` commits. The one further right in the chain has a CAS that happens-after the other's, and its closure saw the other's result or a newer value. |
| `rcu_order` | If `rcu` R₁ returned before `rcu` R₂ started, R₂'s closure saw R₁'s value or a newer one. |
| `rcu_counter` | If every update is `rcu(\|x\| x + 1)`, the value at chain position `n` is the initial value plus `n`. No increment is lost. |

## Extra assumptions (checked by reading `arcshift/src/lib.rs`)

`RcuFacts`:
* `append_reads_null`: the successful CAS in `do_update` reads a null `next`. It passes
  `cur_next` as the expected value, after checking `undecorate(cur_next).is_null()`.
* `link_exists`: only `do_update`'s CAS changes a `next` from null to non-null, so if that
  happens to node `k`, node `k+1` exists. The other CASes on `next` either keep the pointer
  bits (`lock_node_for_gc`, `unlock_node`, `do_drop_payload_if_possible`) or are
  `set_next`. `set_next` is only called on a node reached through `prev` from the
  janitor's start node, and such a node already has a successor.

The `Rcu` structure describes the loop iteration of `do_update` that committed:
* `item`/`cas_reads`/`cas_writes`: `val_dummy_factory(item)` and
  `item.next.compare_exchange(cur_next, ...)` use the same `item`, in the same iteration.
* `input_eq`: the closure gets `&item.payload`. Payloads are immutable once published.
* `payload`: on a retry, `rcu_maybe` overwrites the reused holder's payload with the new
  closure output before the CAS. So the committed node holds the output of the *last* call.

## Not covered

* The `&T` that `rcu` returns. It is *not* always the value that `rcu` set: if the janitor
  at the end of `do_update` reports `need_rerun`, `item_ptr` is advanced again with
  `do_advance_strong`. Then `self.item`, and so the returned reference, can be a newer
  value written by another thread. The doc comment on `rcu` says so.
* The closure is `FnMut` and can run several times. Only the committing call is covered.
* Reclamation, liveness, and payload `Drop` impls.
