import Visibility

/-
# ArcShift: `rcu` is an atomic read-modify-write

Informal claim (for `ArcShift<u32>`):

  When an `rcu` call commits, the value it replaces is exactly the value that was passed
  to the closure call that produced the new value. No other update (`rcu` or `update`)
  can slip in between the closure reading its input and the new value being linked in.

The natural question is what "the value it replaces" means. In the code, the closure is
called with `item`, and the CAS then runs on `item.next`, in the same loop iteration of
`do_update`. So "the CAS targets the node the closure saw" holds just by reading the code.
What has to be proved is that this node is the new value's *immediate predecessor in the
global order of updates*. Concretely: no other update linked anything behind `item` between
the closure's read and the CAS, and none can do so afterwards. That is:

* `link_unique`: at most one event ever turns a `next` field from null into non-null.
  This is the core lemma. It follows from the C11 axioms plus `next_monotone`, and it is
  the fact behind "the chain is a list, not a tree". `Visibility.lean`'s node numbering
  (`k+1` is *the* node linked behind `k`) implicitly relies on it.
* `rcu_replaces_input`: the committing CAS of an `rcu` is `append item`, so the new node is
  `item + 1`, and the value it replaces, `val item`, is the closure's input.
* `rcu_sees_earlier`: if two commits are distinct, they are linked at different positions,
  the earlier one happens-before the later one, and the later one's closure saw the earlier
  one's result or a newer value. No update is lost.
* `rcu_counter`: if every update in the chain is an `rcu` with closure `x ↦ x + 1`, the
  value at position `n` is the initial value plus `n`.

The model is the one in `Visibility.lean`. Two facts are added (`RcuFacts`), plus the
per-call description `Rcu`. See `RCU.md` for how they map to the Rust code.
-/

namespace ArcShift

/-- Two more per-instruction facts about ArcShift's code. -/
structure RcuFacts (M : Model) : Prop where
  /-- The `do_update` CAS that publishes node `k+1` expects a null `next` (it checked
      `undecorate(cur_next).is_null()` and passes `cur_next` as the expected value). -/
  append_reads_null : ∀ k, k + 1 < M.numNodes → M.reads (M.publish (k + 1)) (.next k) none
  /-- If `next k` is ever changed from null to non-null, a node was linked behind `k`, so
      node `k+1` exists. Only `do_update`'s CAS ever does this. -/
  link_exists : ∀ {e : M.Event} {k x : Nat},
    M.reads e (.next k) none → M.writes e (.next k) (some x) → k + 1 < M.numNodes

namespace Model
variable (M : Model)

/-- An RMW on `next k` that read null cannot come mo-after a write of a non-null value. -/
theorem null_rmw_not_after {e₁ e₂ : M.Event} {k x y : Nat}
    (hw₁ : M.writes e₁ (.next k) (some x))
    (hr₂ : M.reads e₂ (.next k) none) (hw₂ : M.writes e₂ (.next k) (some y))
    (hmo : M.mo e₁ e₂) : False := by
  obtain ⟨w, hrf⟩ := M.read_has_rf hr₂
  have hw : M.writes w (.next k) none := M.rf_val hrf hr₂
  obtain ⟨_, hgap⟩ := M.rmw_atomic hw₂ hr₂ hrf
  have hne : w ≠ e₁ := by
    intro h
    rw [h] at hw
    obtain ⟨_, hv⟩ := M.writes_fun hw₁ hw
    cases hv
  rcases M.mo_total hw hw₁ hne with h | h
  · -- w mo e₁ mo e₂: e₁ sits between e₂ and the write it read from.
    exact hgap e₁ h hmo
  · -- e₁ mo w, and w wrote null after e₁ wrote non-null.
    exact M.next_monotone w e₁ k x none hw₁ h hw rfl

/-- **At most one event turns `next k` from null into non-null.** -/
theorem link_unique {e₁ e₂ : M.Event} {k x y : Nat}
    (hr₁ : M.reads e₁ (.next k) none) (hw₁ : M.writes e₁ (.next k) (some x))
    (hr₂ : M.reads e₂ (.next k) none) (hw₂ : M.writes e₂ (.next k) (some y)) :
    e₁ = e₂ := by
  by_cases h : e₁ = e₂
  · exact h
  · exfalso
    rcases M.mo_total hw₁ hw₂ h with hmo | hmo
    · exact M.null_rmw_not_after hw₁ hr₂ hw₂ hmo
    · exact M.null_rmw_not_after hw₂ hr₁ hw₁ hmo

/-- Any event that turns `next k` from null into non-null is `append k`, and the node it
    links is `k + 1`. -/
theorem link_is_append (F : RcuFacts M) {e : M.Event} {k x : Nat}
    (hr : M.reads e (.next k) none) (hw : M.writes e (.next k) (some x)) :
    e = M.append k ∧ x = k + 1 := by
  have hk := F.link_exists hr hw
  have he : e = M.append k :=
    M.link_unique hr hw (F.append_reads_null k hk) (M.append_writes' k hk)
  refine ⟨he, ?_⟩
  rw [he] at hw
  obtain ⟨_, hv⟩ := M.writes_fun hw (M.append_writes' k hk)
  cases hv
  rfl

end Model

/-- One call of `ArcShift::rcu` (or `rcu_maybe` returning `true`), seen through the loop
    iteration of `do_update` whose CAS succeeded. -/
structure Rcu (M : Model) where
  start : M.Event
  finish : M.Event
  /-- The node `do_update` passed to the closure (`prev` in `rcu_maybe`) in the committing
      iteration. The CAS of that same iteration runs on `item.next`. -/
  item : Nat
  /-- The value the closure was called with. -/
  input : UInt32
  /-- The value the closure returned in the committing iteration. -/
  output : UInt32
  /-- The committing CAS. -/
  cas : M.Event
  /-- The node the CAS linked in (the holder). -/
  newNode : Nat
  /-- The closure was given `item`'s payload, which is immutable once published. -/
  input_eq : M.val item = input
  /-- The CAS saw a null `next` (it expects `cur_next`, which was checked to be null). -/
  cas_reads : M.reads cas (.next item) none
  /-- The CAS wrote a pointer to the holder. -/
  cas_writes : M.writes cas (.next item) (some newNode)
  /-- The holder carries the output of the *last* closure call: on a retry `rcu_maybe`
      overwrites the reused holder's payload. -/
  payload : M.val newNode = output
  start_cas : M.hb start cas
  cas_finish : M.hb cas finish

variable {M : Model}

/-- The node an `rcu` linked in sits directly behind the node its closure saw, and its CAS
    is that node's (unique) append. -/
theorem rcu_links_behind_item (F : RcuFacts M) (R : Rcu M) :
    R.newNode = R.item + 1 ∧ R.cas = M.append R.item := by
  obtain ⟨he, hx⟩ := M.link_is_append F R.cas_reads R.cas_writes
  exact ⟨hx, he⟩

/-- **Main theorem.** When an `rcu` commits, the value it replaces (the payload of the node
    directly before its new node in the chain) is exactly the value its closure was given,
    and the new node's value is what that closure call returned. -/
theorem rcu_replaces_input (F : RcuFacts M) (R : Rcu M) :
    0 < R.newNode ∧ M.val (R.newNode - 1) = R.input ∧ M.val R.newNode = R.output := by
  obtain ⟨hn, _⟩ := rcu_links_behind_item F R
  refine ⟨by omega, ?_, R.payload⟩
  rw [hn, Nat.add_sub_cancel]
  exact R.input_eq

/-- An `rcu` and a plain `update` never link at the same place, unless they are the same
    CAS. Same for two `rcu`s. -/
theorem rcu_update_distinct (F : RcuFacts M) (R : Rcu M) (U : Update M) :
    R.cas = M.append U.pred ∨ R.item ≠ U.pred := by
  obtain ⟨_, he⟩ := rcu_links_behind_item F R
  by_cases h : R.item = U.pred
  · left; rw [he, h]
  · right; exact h

theorem rcu_rcu_distinct (F : RcuFacts M) (R₁ R₂ : Rcu M) (hne : R₁.cas ≠ R₂.cas) :
    R₁.newNode ≠ R₂.newNode := by
  obtain ⟨h₁, e₁⟩ := rcu_links_behind_item F R₁
  obtain ⟨h₂, e₂⟩ := rcu_links_behind_item F R₂
  intro h
  apply hne
  rw [e₁, e₂]
  have : R₁.item = R₂.item := by omega
  rw [this]

/-- **No lost updates.** Of two distinct `rcu` commits, one is linked strictly to the right
    of the other, its CAS happens-after the other's, and its closure saw the other's
    result (or a newer value). -/
theorem rcu_sees_earlier (F : RcuFacts M) (R₁ R₂ : Rcu M) (hlt : R₁.newNode < R₂.newNode) :
    M.hb R₁.cas R₂.cas ∧ R₁.newNode ≤ R₂.item := by
  obtain ⟨h₁, e₁⟩ := rcu_links_behind_item F R₁
  obtain ⟨h₂, e₂⟩ := rcu_links_behind_item F R₂
  have hex : R₂.item + 1 < M.numNodes := F.link_exists R₂.cas_reads R₂.cas_writes
  refine ⟨?_, by omega⟩
  rw [e₁, e₂]
  exact M.append_mono (by omega) hex

/-- If `R₁` returned before `R₂` started, `R₂`'s closure saw `R₁`'s value or a newer one. -/
theorem rcu_order (F : RcuFacts M) (R₁ R₂ : Rcu M) (h : M.hb R₁.finish R₂.start) :
    R₁.newNode ≤ R₂.item := by
  have hcas : M.hb R₁.cas R₂.cas := M.hb_trans R₁.cas_finish (M.hb_trans h R₂.start_cas)
  rcases Nat.lt_or_ge R₁.newNode R₂.newNode with hlt | hge
  · exact (rcu_sees_earlier F R₁ R₂ hlt).2
  · exfalso
    rcases Nat.lt_or_ge R₂.newNode R₁.newNode with hlt' | hge'
    · exact M.hb_irrefl _ (M.hb_trans hcas (rcu_sees_earlier F R₂ R₁ hlt').1)
    · obtain ⟨_, e₁⟩ := rcu_links_behind_item F R₁
      obtain ⟨_, e₂⟩ := rcu_links_behind_item F R₂
      obtain ⟨h₁, _⟩ := rcu_links_behind_item F R₁
      obtain ⟨h₂, _⟩ := rcu_links_behind_item F R₂
      have : R₁.cas = R₂.cas := by
        rw [e₁, e₂]; have : R₁.item = R₂.item := by omega
        rw [this]
      rw [this] at hcas
      exact M.hb_irrefl _ hcas

/-- **Counter corollary.** Suppose every node `1..n` was linked by an `rcu` whose committing
    closure call returned its input plus one (e.g. `arc.rcu(|x| x + 1)` on many threads).
    Then the value at position `n` is the initial value plus `n`: no increment is lost. -/
theorem rcu_counter (F : RcuFacts M)
    (byRcu : ∀ k, 0 < k → k < M.numNodes → ∃ R : Rcu M, R.newNode = k ∧ R.output = R.input + 1) :
    ∀ n, n < M.numNodes → M.val n = M.val 0 + n.toUInt32 := by
  intro n
  induction n with
  | zero => intro _; simp
  | succ k ih =>
    intro hk
    obtain ⟨R, hR, hinc⟩ := byRcu (k + 1) (by omega) hk
    obtain ⟨_, hprev, hnew⟩ := rcu_replaces_input F R
    rw [hR] at hprev hnew
    rw [hnew, hinc, ← hprev, Nat.add_sub_cancel, ih (by omega)]
    simp only [Nat.toUInt32, UInt32.ofNat_add]
    have h1 : UInt32.ofNat 1 = 1 := rfl
    rw [h1]
    ac_rfl

/-! ## Sanity check: the extra facts hold in `Witness.model`, and `Rcu` is inhabited.

Read update A of the witness execution as `rcu(|x| x + 10)` on node 0 (value 10). -/
namespace Witness

theorem facts : RcuFacts model where
  append_reads_null := by
    intro k hk
    have : k = 0 ∨ k = 1 := by
      change k + 1 < 3 at hk; omega
    rcases this with rfl | rfl <;> rfl
  link_exists := by
    intro e k x hr hw
    change rd e = some (.next k, none) at hr
    change k + 1 < 3
    cases e <;> simp [rd] at hr <;> obtain ⟨rfl⟩ := hr <;> first | decide | (change wr _ = some _ at hw; simp [wr] at hw)

def R : Rcu model where
  start := Ev.aStart
  finish := Ev.aFinish
  item := 0
  input := 10
  output := 20
  cas := Ev.appA
  newNode := 1
  input_eq := rfl
  cas_reads := (rfl : rd Ev.appA = some (.next 0, none))
  cas_writes := (rfl : wr Ev.appA = some (.next 0, some 1))
  payload := rfl
  start_cas := (by decide : Ev.aStart.t < Ev.appA.t)
  cas_finish := (by decide : Ev.appA.t < Ev.aFinish.t)

/-- The main theorem is not vacuous. -/
theorem rcu_nonvacuous : model.val (R.newNode - 1) = (10 : UInt32) :=
  (rcu_replaces_input facts R).2.1

end Witness
end ArcShift
