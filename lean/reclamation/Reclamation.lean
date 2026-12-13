import Reclamation.Model
import Reclamation.Defs
import Reclamation.Lemmas
import Reclamation.Frame
import Reclamation.Master
import Reclamation.Helpers
import Reclamation.Counter
import Reclamation.StepsA
import Reclamation.StepsB
import Reclamation.StepsC
import Reclamation.Mutex
import Reclamation.JLocal
import Reclamation.StepsJ
import Reclamation.StepsK
import Reclamation.StepsD
import Reclamation.StepsE
import Reclamation.Gen
import Reclamation.StepsF
import Reclamation.StepsG
import Reclamation.StepsH
import Reclamation.StepsI
import Reclamation.Grow
import Reclamation.Clone
import Reclamation.Main

/-!
# ArcShift: an `ArcShift` instance never points at freed memory

Main result: `Reclamation.arcshift_never_dangles` (in `Reclamation/Main.lean`):

```
theorem arcshift_never_dangles {s : State} (hr : Reachable s) :
    s.err = false ∧
    (∀ t ∈ s.threads, ∀ h, t = .idle h → s.alive h) ∧
    (∀ t ∈ s.threads, ∀ n ∈ refs t, s.alive n)
```

In every reachable state of the model (`Reclamation/Model.lean`):
* no step ever touched a freed node (every access in the model checks that the node is still
  allocated and otherwise sets `err`, as does reading `STRONG_DROPPED` where the real code
  would increment it),
* every `ArcShift` handle (a thread in state `idle h`) points to an allocated node, and
* every node any thread may dereference in its next steps is allocated.

The proof uses only Lean core (no Mathlib) and the standard axioms
(`propext`, `Classical.choice`, `Quot.sound`).

## The model

`Reclamation/Model.lean` is an interleaving state machine with one atomic memory operation
per step, mirroring `arcshift/src/lib.rs`:

* `do_advance_impl`, including the `advance_count` window, and the closures of
  `do_advance_strong` / `do_advance_weak` (`strong_count` CAS loop with the
  `0 → 1` pre-increment of the weak count, give-back when a newer node appeared);
* `do_janitor_task`: first loop (`set_next`, `advance_count` check, `rightmost_deletable`),
  deletion loop (`must_see`, weak-count check, deallocation, `prev` rewiring and clearing
  `WEAK_HAVE_PREV`), the strong-ref scan that yields `NoStrongRefsExist`;
* `do_drop_weak` (the `STRONG_DROPPED` CAS, the `WeakWord` CAS and deallocation of the last node);
* `do_update` (including cancellation as in `rcu_maybe`), `do_drop_strong`, `clone`,
  and `reload`/`get` (advance plus janitor).

Modelling decisions and exclusions:
* **Memory model:** sequential consistency. The proof says nothing about weak-memory
  orderings.
* **One chain:** node ids are given in chain order when the update CAS publishes a node.
  Before that the node is private to the updating thread.
* **Handles:** only strong `ArcShift` handles are modelled. Not modelled: `ArcShiftWeak`,
  `upgrade`, the slow path of `shared_get`, `ArcShiftCell`, `try_get_mut`, and payload
  drops (and any re-entrancy from user `Drop` impls).
* **Janitor locks:** the per-node lock sweep is modelled as one atomic acquisition of a
  global lock, released at the end of the task. Lock acquisition may fail
  nondeterministically, and the "disturbed / re-run" result is nondeterministic. This
  abstraction rests on the informal argument that at most one janitor can be past its
  lock sweep at any time. That argument is not itself checked here.
* **Pointer tag bits** on `next` are dropped. CASes on `next` may fail spuriously instead.

## The proof

* `Reclamation/Defs.lean`: ghost ownership of each thread state (weak, strong and
  `advance_count` units: `wtl`/`stl`/`atl`; nodes it may dereference: `refs`), and the
  inductive invariant `Inv`. It contains:
  - reference-count bounds
  - chain-shape facts about `next`/`prev`/`have_prev`
  - the `STRONG_DROPPED` invariant
  - thread-local invariants `TInv`
  - window protection `winP`, which captures why `advance_count` and
    `rightmost_deletable` keep in-flight advances safe
  - the strong-ref scan invariant `scan`, which justifies `NoStrongRefsExist`
* `inv_init` and `inv_step` (`Reclamation/Main.lean`) show that `Inv` is inductive, one
  lemma per program location (`Steps*.lean`, `Grow.lean`, `Clone.lean`). Two of these
  carry the reclamation argument:
  - `Inv.jx4_ok` (`StepsJ.lean`): a node the janitor frees has no other owner and no
    in-flight advance into it.
  - `Inv.only_node` (`StepsD.lean`): `do_drop_weak` frees the last node only when it is
    the only remaining node.
* `scratch/` holds an executable simulator, a bounded invariant checker and mutated models.
  They were used to validate the model and invariant before the proof, and are not part of
  the proof.
-/
