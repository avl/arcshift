/-
# ArcShift: an update that happens-after another update wins

Informal claim (for `ArcShift<u32>`):

  If two updates A and B happen such that B can know that it "happened after" A
  (A's `update` call returned, and that return *happens-before* the start of B's
  `update` call), then any `get` that starts after B's `update` has returned
  (B's return *happens-before* the `get`) returns the value written by B,
  provided no other update races with them.

More precisely, we prove:

* `update_order`        : A hb B  ⇒  B's node is strictly to the right of A's in the chain.
* `get_sees_update`     : B hb get ⇒  the node `get` returns is B's node or one to its right.
* `get_never_returns_older` : get never returns the value of *any* update that
                          happened-before B (in particular never A's value).
* `get_returns_B`       : if the only updates are A and B, `get` returns exactly B's value.

See `README.md` in this directory for a plain-language explanation of every theorem,
and for how to check the proof.

## Structure of the model

This is a proof about an *axiomatic model* of executions of `arcshift/src/lib.rs`,
not a verified translation of the Rust code. The axioms come in three groups.

### 1. C11 / Rust memory-model axioms (standard, not ArcShift-specific)
* `hb` (happens-before) is a strict partial order. It is well-founded because
  we consider finite executions (or finite prefixes of them).
* `rf` (reads-from) links each read to the write it reads.
* `mo` (modification order) is a strict total order on the writes to each location.
* `coherence_ww`: hb between two writes to a location implies mo between them.
* `coherence_wr`: if write `w` hb read `r` of the same location, `r` reads `w`
  or something mo-later. This holds for every atomic ordering, `Relaxed` included.
* `rmw_atomic`: a read-modify-write (a successful `compare_exchange`) reads
  from its immediate mo-predecessor.
* `sc_rf_hb`: a `SeqCst` load happens-after the write it reads from. There are
  two cases. If the write is `SeqCst` (every successful CAS on `next`, and the
  janitor's `prev.store`, are `SeqCst`), this is synchronises-with. If the write
  is the non-atomic initialisation of a node's fields, a reader that is not
  hb-after it would be a data race, which we exclude by assuming the program
  is data-race free / memory safe.

### 2. Per-instruction facts about ArcShift's code (each checkable locally)
* `next_write_shape`: every write to a `next` field, other than the
  initialisation when the node is allocated, is a `compare_exchange` that
  either keeps the pointer bits it read or writes a non-null pointer.
  So it can only write null if it read null. The sites are:
    - `do_update`                  (`lib.rs` ~2718): expects null, writes the new node;
    - `ItemHolder::set_next`       (~1155): writes the janitor's non-null `start_ptr`;
    - `lock_node_for_gc`           (~1282, ~1312): `decorate(undecorate(cur), ..)`;
    - `unlock_node`                (~1367): `decorate(undecorate(cur), ..)`;
    - `do_drop_payload_if_possible`(~2817): `decorate(undecorate(cur), ..)`.
  There are no plain `store`s to `next`.
* Initialisation (`make_sized_holder` / `make_unsized_holder_from_box` /
  `make_sized_holder_from_box`): the fields of node `n` are initialised exactly
  once, with no reads. `next` is initialised to null, and `prev` to a
  *different* node (never `n` itself). All of this is sequenced-before the
  node is published.
* `pointer_source`: no event "guesses" a pointer. If an event touches a field
  of node `n`, or writes pointer `n` somewhere, and is not `n`'s
  initialisation, then either it *is* `n`'s publication, or it is preceded in
  happens-before by one of the following:
    - `n`'s publication. This is the creating thread continuing after its own
      `do_update` CAS, or after `ArcShift::new` for node 0.
    - A `SeqCst` load that returned pointer `n`. Every pointer that ArcShift
      dereferences comes from a `SeqCst` load. The `Relaxed` loads of
      `next`/`prev` only feed null checks (`get`, `reload`, `shared_get`) or
      the expected value of a CAS (`set_next`, `unlock_node`,
      `do_drop_payload_if_possible`). The one at ~1194 is test-only debug code.
    - Another event that already used `n`. This covers program order within a
      thread, and handing an `ArcShift`/`ArcShiftWeak` to another thread, which
      in safe Rust always involves synchronisation (spawn/join, channel, mutex).

### 3. Derived, not assumed
The two facts the main proof needs are *theorems* here:
* `next_monotone`: once a `next` field is non-null it never becomes null again.
* `knowledge`: every non-initialisation use of node `n` happens-after `n`'s
  publication.

### Operations
* `Update`: a `do_update` call whose successful CAS publishes node `pred+1`
  (holding `value`) behind node `pred`. The CAS lies strictly between the
  call's start and finish.
* `Get`: an `ArcShift::get` call. Whatever path it takes (the `Relaxed` fast
  path, or `advance_strong_helper2` → `do_advance_strong` → `do_advance_impl`),
  it returns the payload of the node `node` right after a load of
  `node.next` returned null (`lastRead`), and that load comes after the call
  starts. The returned value is `val node`. This relies on payloads being
  immutable once published (no `try_get_mut`). For `u32` there is no `Drop` impl.

Nodes are numbered by chain position: node 0 is created by `ArcShift::new`, and
node `k+1` is the node published behind node `k`. The janitor's splicing changes
which node a `next` field points to, but not this numbering. Nodes are identified
by allocation, not address: we assume memory safety, so a freed node's address
is not reused while a pointer to it is still held (no ABA).

Not modelled: the reclamation algorithm itself (the janitor's reference counts),
`shared_get`, `rcu`, `ArcShiftWeak` and `ArcShiftCell`. Liveness of the loops
is also not modelled.
-/

namespace ArcShift

/-- The pointer-valued fields of a node. -/
inductive Loc
  | next (n : Nat)
  | prev (n : Nat)
  deriving DecidableEq

/-- The node a field belongs to. -/
def Loc.node : Loc → Nat
  | .next n => n
  | .prev n => n

/-- `e` uses node `n`: it accesses one of `n`'s fields, or writes pointer `n` somewhere.
    Pointer values are `Option Nat`: `none` is null, `some m` points at node `m`
    (decoration bits are abstracted away). -/
def Uses {E : Type} (writes reads : E → Loc → Option Nat → Prop) (e : E) (n : Nat) : Prop :=
  (∃ ℓ v, (writes e ℓ v ∨ reads e ℓ v) ∧ ℓ.node = n) ∨ (∃ ℓ, writes e ℓ (some n))

/-- A (finite) execution of an ArcShift chain, restricted to the pointer fields. -/
structure Model where
  Event : Type
  /-- happens-before -/
  hb : Event → Event → Prop
  /-- `writes e ℓ v`: `e` writes pointer `v` to `ℓ` (for a CAS: the value it wrote). -/
  writes : Event → Loc → Option Nat → Prop
  /-- `reads e ℓ v`: `e` reads pointer `v` from `ℓ` (for a CAS: the value it read). -/
  reads : Event → Loc → Option Nat → Prop
  /-- `e` is a `SeqCst` access. -/
  isSC : Event → Prop
  /-- reads-from -/
  rf : Event → Event → Prop
  /-- modification order -/
  mo : Event → Event → Prop
  numNodes : Nat
  /-- Payload of each node. -/
  val : Nat → UInt32
  /-- `publish 0`: `ArcShift::new` handing out node 0.
      `publish (k+1)`: the successful CAS in `do_update` that links node `k+1` behind node `k`. -/
  publish : Nat → Event
  /-- The initialisation of node `n`'s `next` field to null. -/
  initNext : Nat → Event
  /-- `e` is part of node `n`'s field initialisation during allocation. -/
  isInitOf : Event → Nat → Prop

  -- 1. C11 memory-model axioms
  hb_trans : ∀ {a b c : Event}, hb a b → hb b c → hb a c
  hb_irrefl : ∀ a : Event, ¬ hb a a
  hb_wf : WellFounded hb
  writes_fun : ∀ {e : Event} {ℓ ℓ' : Loc} {v v' : Option Nat},
    writes e ℓ v → writes e ℓ' v' → ℓ = ℓ' ∧ v = v'
  rf_val : ∀ {w r : Event} {ℓ : Loc} {v : Option Nat}, rf w r → reads r ℓ v → writes w ℓ v
  read_has_rf : ∀ {r : Event} {ℓ : Loc} {v : Option Nat}, reads r ℓ v → ∃ w, rf w r
  mo_trans : ∀ {a b c : Event}, mo a b → mo b c → mo a c
  mo_irrefl : ∀ a : Event, ¬ mo a a
  mo_total : ∀ {w w' : Event} {ℓ : Loc} {v v' : Option Nat},
    writes w ℓ v → writes w' ℓ v' → w ≠ w' → mo w w' ∨ mo w' w
  mo_wf : WellFounded mo
  coherence_ww : ∀ {w w' : Event} {ℓ : Loc} {v v' : Option Nat},
    writes w ℓ v → writes w' ℓ v' → hb w w' → mo w w'
  coherence_wr : ∀ {w w' r : Event} {ℓ : Loc} {v v' : Option Nat},
    writes w ℓ v → reads r ℓ v' → hb w r → rf w' r → w' = w ∨ mo w w'
  rmw_atomic : ∀ {e w : Event} {ℓ : Loc} {v r : Option Nat},
    writes e ℓ v → reads e ℓ r → rf w e → mo w e ∧ ∀ w', mo w w' → mo w' e → False
  sc_rf_hb : ∀ {w r : Event}, rf w r → isSC r → hb w r

  -- 2. Per-instruction facts about ArcShift's code
  /-- Only allocated nodes are accessed. -/
  access_exists : ∀ {e : Event} {ℓ : Loc} {v : Option Nat},
    (writes e ℓ v ∨ reads e ℓ v) → ℓ.node < numNodes
  initNext_isInit : ∀ n, n < numNodes → isInitOf (initNext n) n
  initNext_writes : ∀ n, n < numNodes → writes (initNext n) (.next n) none
  /-- `next` is initialised exactly once. -/
  init_unique_next : ∀ {e : Event} {n : Nat} {v : Option Nat},
    isInitOf e n → writes e (.next n) v → e = initNext n
  /-- Initialisation does not read. -/
  init_no_reads : ∀ {e : Event} {n : Nat} {ℓ : Loc} {v : Option Nat},
    isInitOf e n → reads e ℓ v → False
  /-- Initialisation never stores a pointer to the node itself. -/
  init_no_self : ∀ {e : Event} {n : Nat} {ℓ : Loc}, isInitOf e n → writes e ℓ (some n) → False
  /-- Initialisation is sequenced-before publication. -/
  init_hb_publish : ∀ {e : Event} {n : Nat}, isInitOf e n → n < numNodes → hb e (publish n)
  /-- The `do_update` CAS writes the new node's pointer into its predecessor's `next`. -/
  append_writes : ∀ k, k + 1 < numNodes → writes (publish (k + 1)) (.next k) (some (k + 1))
  /-- Every non-initialisation write to `next` is a CAS that writes null only if it read null. -/
  next_write_shape : ∀ {e : Event} {n : Nat} {v : Option Nat},
    writes e (.next n) v → e ≠ initNext n →
    ∃ r, reads e (.next n) r ∧ (v = none → r = none)
  /-- Pointers are never guessed (see the header). -/
  pointer_source : ∀ {e : Event} {n : Nat},
    Uses writes reads e n → ¬ isInitOf e n →
    e = publish n ∨ ∃ s, hb s e ∧
      (s = publish n ∨ (∃ ℓ, reads s ℓ (some n) ∧ isSC s) ∨
       (Uses writes reads s n ∧ ¬ isInitOf s n))

namespace Model
variable (M : Model)

/-- The CAS linking node `k+1` behind node `k`. -/
def append (k : Nat) : M.Event := M.publish (k + 1)

theorem append_writes' (k : Nat) (h : k + 1 < M.numNodes) :
    M.writes (M.append k) (.next k) (some (k + 1)) := M.append_writes k h

/-! ### Derived: every use of a node happens-after its publication -/

theorem knowledge (e : M.Event) :
    ∀ n, Uses M.writes M.reads e n → ¬ M.isInitOf e n →
      e = M.publish n ∨ M.hb (M.publish n) e := by
  refine M.hb_wf.induction (C := fun e => ∀ n, Uses M.writes M.reads e n →
      ¬ M.isInitOf e n → e = M.publish n ∨ M.hb (M.publish n) e) e ?_
  intro e ih n hu hni
  -- From "the source s happens-after publish n (or is it)" conclude for e.
  have lift : ∀ s, M.hb s e → (s = M.publish n ∨ M.hb (M.publish n) s) →
      e = M.publish n ∨ M.hb (M.publish n) e := by
    intro s hse hs
    right
    rcases hs with hs | hs
    · rw [← hs]; exact hse
    · exact M.hb_trans hs hse
  rcases M.pointer_source hu hni with h | ⟨s, hse, hs⟩
  · exact Or.inl h
  rcases hs with hp | ⟨ℓ, hr, hsc⟩ | ⟨hus, hnis⟩
  · exact lift s hse (Or.inl hp)
  · -- s loaded pointer n with SeqCst from some write w, which happens-before s.
    obtain ⟨w, hrf⟩ := M.read_has_rf hr
    have hw := M.rf_val hrf hr
    have hwe : M.hb w e := M.hb_trans (M.sc_rf_hb hrf hsc) hse
    have hwu : Uses M.writes M.reads w n := Or.inr ⟨ℓ, hw⟩
    have hwni : ¬ M.isInitOf w n := fun h => M.init_no_self h hw
    exact lift w hwe (ih w hwe n hwu hwni)
  · exact lift s hse (ih s hse n hus hnis)

/-- The initialisation of `next n` is first in `next n`'s modification order. -/
theorem init_mo_first {w : M.Event} {n : Nat} {v : Option Nat}
    (hn : n < M.numNodes) (hw : M.writes w (.next n) v) (hne : w ≠ M.initNext n) :
    M.mo (M.initNext n) w := by
  have hni : ¬ M.isInitOf w n := fun h => hne (M.init_unique_next h hw)
  have hu : Uses M.writes M.reads w n := Or.inl ⟨.next n, v, Or.inl hw, rfl⟩
  have hip : M.hb (M.initNext n) (M.publish n) :=
    M.init_hb_publish (M.initNext_isInit n hn) hn
  have hiw : M.hb (M.initNext n) w := by
    rcases M.knowledge w n hu hni with h | h
    · rw [h]; exact hip
    · exact M.hb_trans hip h
  exact M.coherence_ww (M.initNext_writes n hn) hw hiw

/-! ### Derived: `next` never goes from non-null back to null -/

theorem next_monotone (w' : M.Event) :
    ∀ (w : M.Event) (n x : Nat) (v : Option Nat),
      M.writes w (.next n) (some x) → M.mo w w' → M.writes w' (.next n) v → v ≠ none := by
  refine M.mo_wf.induction (C := fun w' => ∀ (w : M.Event) (n x : Nat) (v : Option Nat),
      M.writes w (.next n) (some x) → M.mo w w' → M.writes w' (.next n) v → v ≠ none) w' ?_
  intro w' ih w n x v hw hmo hw' hv
  subst hv
  by_cases hinit : w' = M.initNext n
  · -- w' is the initialisation, which is mo-first: contradiction with mo w w'.
    rw [hinit] at hmo
    have hn : n < M.numNodes := M.access_exists (Or.inl hw)
    have hne : w ≠ M.initNext n := by
      intro h
      rw [h] at hw
      obtain ⟨_, hv⟩ := M.writes_fun hw (M.initNext_writes n hn)
      cases hv
    exact M.mo_irrefl _ (M.mo_trans hmo (M.init_mo_first hn hw hne))
  · -- w' is a CAS that wrote null, so it read null, from its immediate mo-predecessor w0.
    obtain ⟨r, hr, hrn⟩ := M.next_write_shape hw' hinit
    have hr0 : r = none := hrn rfl
    subst hr0
    obtain ⟨w0, hrf⟩ := M.read_has_rf hr
    have hw0 := M.rf_val hrf hr
    obtain ⟨hmo0, hgap⟩ := M.rmw_atomic hw' hr hrf
    by_cases heq : w = w0
    · rw [← heq] at hw0
      obtain ⟨_, hv⟩ := M.writes_fun hw hw0
      cases hv
    · rcases M.mo_total hw hw0 heq with h | h
      · -- w mo w0 mo w': by induction w0 is non-null, but it wrote null.
        exact ih w0 hmo0 w n x none hw h hw0 rfl
      · -- w0 mo w mo w': w sits between w0 and w', impossible for an RMW.
        exact hgap w h hmo

/-! ### Appends are ordered by happens-before -/

theorem append_chain (k : Nat) (h : k + 2 < M.numNodes) :
    M.hb (M.append k) (M.append (k + 1)) := by
  have hw : M.writes (M.publish (k + 1 + 1)) (.next (k + 1)) (some (k + 1 + 1)) :=
    M.append_writes (k + 1) (by omega)
  have hni : ¬ M.isInitOf (M.publish (k + 1 + 1)) (k + 1) := by
    intro hi
    have he := M.init_unique_next hi hw
    rw [he] at hw
    obtain ⟨_, hv⟩ := M.writes_fun hw (M.initNext_writes (k + 1) (by omega))
    cases hv
  have hu : Uses M.writes M.reads (M.publish (k + 1 + 1)) (k + 1) :=
    Or.inl ⟨.next (k + 1), _, Or.inl hw, rfl⟩
  rcases M.knowledge _ (k + 1) hu hni with heq | hlt
  · -- publish (k+2) = publish (k+1) would write both `next (k+1)` and `next k`.
    exfalso
    have hw2 := M.append_writes k (by omega)
    rw [← heq] at hw2
    obtain ⟨hl, _⟩ := M.writes_fun hw hw2
    cases hl
  · exact hlt

/-- Appends are totally ordered by happens-before, in chain order. -/
theorem append_mono :
    ∀ {k k' : Nat}, k < k' → k' + 1 < M.numNodes → M.hb (M.append k) (M.append k') := by
  intro k k'
  induction k' with
  | zero => intro hlt _; exact absurd hlt (by omega)
  | succ n ih =>
    intro hlt hex
    by_cases h : k < n
    · exact M.hb_trans (ih h (by omega)) (M.append_chain n (by omega))
    · have he : k = n := by omega
      rw [he]
      exact M.append_chain n (by omega)

end Model

/-- One call of `ArcShift::update` (i.e. `do_update`), as seen through its successful CAS. -/
structure Update (M : Model) where
  start : M.Event
  finish : M.Event
  /-- The node this update linked onto. It creates node `pred + 1`. -/
  pred : Nat
  value : UInt32
  linked : pred + 1 < M.numNodes
  start_cas : M.hb start (M.append pred)
  cas_finish : M.hb (M.append pred) finish
  payload : M.val (pred + 1) = value

/-- The node created by an update. -/
def Update.node {M : Model} (u : Update M) : Nat := u.pred + 1

/-- One call of `ArcShift::get`. -/
structure Get (M : Model) where
  start : M.Event
  /-- The load of `node.next` that returned null, after which `get` returned `node`'s payload. -/
  lastRead : M.Event
  node : Nat
  start_read : M.hb start lastRead
  read_null : M.reads lastRead (.next node) none

def Get.result {M : Model} (g : Get M) : UInt32 := M.val g.node

variable {M : Model}

/-- If A happens-before B, B's node lies strictly to the right of A's node. -/
theorem update_order (A B : Update M) (hAB : M.hb A.finish B.start) : A.pred < B.pred := by
  have hcas : M.hb (M.append A.pred) (M.append B.pred) :=
    M.hb_trans A.cas_finish (M.hb_trans hAB B.start_cas)
  by_cases hlt : A.pred < B.pred
  · exact hlt
  · exfalso
    by_cases heq : A.pred = B.pred
    · rw [heq] at hcas
      exact M.hb_irrefl _ hcas
    · exact M.hb_irrefl _
        (M.hb_trans (M.append_mono (k := B.pred) (k' := A.pred) (by omega) A.linked) hcas)

/-- A `get` that starts after update B finished returns B's node or a node to its right. -/
theorem get_sees_update (B : Update M) (G : Get M) (hBG : M.hb B.finish G.start) :
    B.node ≤ G.node := by
  unfold Update.node
  have hBR : M.hb (M.append B.pred) G.lastRead :=
    M.hb_trans B.cas_finish (M.hb_trans hBG G.start_read)
  by_cases hlt : B.pred < G.node
  · omega
  · exfalso
    have hex : G.node + 1 < M.numNodes := by have := B.linked; omega
    -- The CAS that made `G.node.next` non-null happened-before the null read.
    have hw : M.hb (M.append G.node) G.lastRead := by
      by_cases heq : G.node = B.pred
      · rw [heq]; exact hBR
      · exact M.hb_trans
          (M.append_mono (k := G.node) (k' := B.pred) (by omega) B.linked) hBR
    have hwr := M.append_writes' G.node hex
    obtain ⟨w', hrf⟩ := M.read_has_rf G.read_null
    have hw' := M.rf_val hrf G.read_null
    -- By coherence the read sees that CAS or something later: never null.
    rcases M.coherence_wr hwr G.read_null hw hrf with heq | hmo
    · rw [heq] at hw'
      obtain ⟨_, hv⟩ := M.writes_fun hw' hwr
      cases hv
    · exact M.next_monotone w' _ _ _ _ hwr hmo hw' rfl

/-- `get` never returns the value of an update C that happened-before B. -/
theorem get_never_returns_older (C B : Update M) (G : Get M)
    (hCB : M.hb C.finish B.start) (hBG : M.hb B.finish G.start) : G.node ≠ C.node := by
  have h1 := update_order C B hCB
  have h2 := get_sees_update B G hBG
  unfold Update.node at *
  omega

/-- Main theorem: with A hb B and B hb get, and A, B the only updates,
    `get` returns exactly B's value. -/
theorem get_returns_B (A B : Update M) (G : Get M)
    (hAB : M.hb A.finish B.start) (hBG : M.hb B.finish G.start)
    (hOnly : G.node = 0 ∨ G.node = A.node ∨ G.node = B.node) :
    G.result = B.value := by
  have h1 := update_order A B hAB
  have h2 := get_sees_update B G hBG
  unfold Update.node at h2 hOnly
  have hn : G.node = B.pred + 1 := by omega
  unfold Get.result
  rw [hn]
  exact B.payload

/-! ## Sanity check: the axioms are satisfiable

A concrete sequential execution: `new(10)`, then `update(20)` (A), then `update(30)` (B),
then `get`. It satisfies every axiom, and the main theorem applies to it. -/
namespace Witness

inductive Ev
  | init0 | pub0 | aStart | init1 | appA | aFinish | bStart | init2 | appB | bFinish
  | gStart | gRead
  deriving DecidableEq

/-- Timestamp. Happens-before is `<` on timestamps (one sequential thread). -/
def Ev.t : Ev → Nat
  | .init0 => 0 | .pub0 => 1 | .aStart => 2 | .init1 => 3 | .appA => 4 | .aFinish => 5
  | .bStart => 6 | .init2 => 7 | .appB => 8 | .bFinish => 9 | .gStart => 10 | .gRead => 11

def wr : Ev → Option (Loc × Option Nat)
  | .init0 => some (.next 0, none) | .pub0 => none | .aStart => none
  | .init1 => some (.next 1, none) | .appA => some (.next 0, some 1) | .aFinish => none
  | .bStart => none | .init2 => some (.next 2, none) | .appB => some (.next 1, some 2)
  | .bFinish => none | .gStart => none | .gRead => none

def rd : Ev → Option (Loc × Option Nat)
  | .init0 => none | .pub0 => none | .aStart => none | .init1 => none
  | .appA => some (.next 0, none) | .aFinish => none | .bStart => none | .init2 => none
  | .appB => some (.next 1, none) | .bFinish => none | .gStart => none
  | .gRead => some (.next 2, none)

def hb (a b : Ev) : Prop := a.t < b.t
def writes (e : Ev) (ℓ : Loc) (v : Option Nat) : Prop := wr e = some (ℓ, v)
def reads (e : Ev) (ℓ : Loc) (v : Option Nat) : Prop := rd e = some (ℓ, v)
def isSC (_ : Ev) : Prop := True
def rf (w r : Ev) : Prop :=
  (w = .init0 ∧ r = .appA) ∨ (w = .init1 ∧ r = .appB) ∨ (w = .init2 ∧ r = .gRead)
def mo (w w' : Ev) : Prop :=
  ∃ ℓ v v', wr w = some (ℓ, v) ∧ wr w' = some (ℓ, v') ∧ w.t < w'.t
def publish (n : Nat) : Ev := if n = 0 then .pub0 else if n = 1 then .appA else .appB
def initNext (n : Nat) : Ev := if n = 0 then .init0 else if n = 1 then .init1 else .init2
def isInitOf (e : Ev) (n : Nat) : Prop :=
  (e = .init0 ∧ n = 0) ∨ (e = .init1 ∧ n = 1) ∨ (e = .init2 ∧ n = 2)
def val (k : Nat) : UInt32 := if k = 0 then 10 else if k = 1 then 20 else 30

theorem hb_wf : WellFounded hb := (measure Ev.t).wf

theorem mo_hb {a b : Ev} (h : mo a b) : hb a b := by
  obtain ⟨_, _, _, _, _, h⟩ := h; exact h

theorem writes_fun {e : Ev} {ℓ ℓ' : Loc} {v v' : Option Nat}
    (h1 : writes e ℓ v) (h2 : writes e ℓ' v') : ℓ = ℓ' ∧ v = v' := by
  unfold writes at h1 h2
  rw [h1] at h2
  simp only [Option.some.injEq, Prod.mk.injEq] at h2
  exact h2

theorem rf_val {w r : Ev} {ℓ : Loc} {v : Option Nat} (h : rf w r) (hr : reads r ℓ v) :
    writes w ℓ v := by
  rcases h with ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ <;>
    simp [reads, rd] at hr <;> obtain ⟨rfl, rfl⟩ := hr <;> rfl

theorem read_has_rf {r : Ev} {ℓ : Loc} {v : Option Nat} (h : reads r ℓ v) : ∃ w, rf w r := by
  cases r <;> simp [reads, rd] at h
  · exact ⟨.init0, Or.inl ⟨rfl, rfl⟩⟩
  · exact ⟨.init1, Or.inr (Or.inl ⟨rfl, rfl⟩)⟩
  · exact ⟨.init2, Or.inr (Or.inr ⟨rfl, rfl⟩)⟩

theorem mo_total {w w' : Ev} {ℓ : Loc} {v v' : Option Nat}
    (hw : writes w ℓ v) (hw' : writes w' ℓ v') (hne : w ≠ w') : mo w w' ∨ mo w' w := by
  unfold writes at hw hw'
  cases w <;> cases w' <;> simp_all [mo, wr, Ev.t]

theorem coherence_ww {w w' : Ev} {ℓ : Loc} {v v' : Option Nat}
    (hw : writes w ℓ v) (hw' : writes w' ℓ v') (h : hb w w') : mo w w' :=
  ⟨ℓ, v, v', hw, hw', h⟩

theorem coherence_wr {w w' r : Ev} {ℓ : Loc} {v v' : Option Nat}
    (hw : writes w ℓ v) (hr : reads r ℓ v') (h : hb w r) (hrf : rf w' r) :
    w' = w ∨ mo w w' := by
  left
  unfold writes at hw
  unfold reads at hr
  unfold hb at h
  rcases hrf with ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ <;>
    cases w <;> simp [wr, rd, Ev.t] at hw hr h ⊢
  all_goals (obtain ⟨rfl, _⟩ := hr; obtain ⟨h1, _⟩ := hw; cases h1)

theorem rmw_atomic {e w : Ev} {ℓ : Loc} {v r : Option Nat}
    (hw : writes e ℓ v) (hr : reads e ℓ r) (hrf : rf w e) :
    mo w e ∧ ∀ w', mo w w' → mo w' e → False := by
  unfold writes at hw
  unfold reads at hr
  rcases hrf with ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩
  · refine ⟨⟨.next 0, none, some 1, rfl, rfl, by decide⟩, ?_⟩
    intro w' h1 h2
    obtain ⟨_, _, _, a1, a2, a3⟩ := h1
    obtain ⟨_, _, _, b1, b2, b3⟩ := h2
    cases w' <;> simp only [wr, Ev.t, Option.some.injEq, Prod.mk.injEq, reduceCtorEq]
      at a1 a2 a3 b3 <;> (try omega)
    all_goals (obtain ⟨h1, _⟩ := a1; obtain ⟨h2, _⟩ := a2; rw [← h1] at h2; cases h2)
  · refine ⟨⟨.next 1, none, some 2, rfl, rfl, by decide⟩, ?_⟩
    intro w' h1 h2
    obtain ⟨_, _, _, a1, a2, a3⟩ := h1
    obtain ⟨_, _, _, b1, b2, b3⟩ := h2
    cases w' <;> simp only [wr, Ev.t, Option.some.injEq, Prod.mk.injEq, reduceCtorEq]
      at a1 a2 a3 b3 <;> (try omega)
    all_goals (obtain ⟨h1, _⟩ := a1; obtain ⟨h2, _⟩ := a2; rw [← h1] at h2; cases h2)
  · simp [wr] at hw

theorem sc_rf_hb {w r : Ev} (h : rf w r) (_ : isSC r) : hb w r := by
  rcases h with ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ <;> simp [hb, Ev.t]

theorem access_exists {e : Ev} {ℓ : Loc} {v : Option Nat}
    (h : writes e ℓ v ∨ reads e ℓ v) : ℓ.node < 3 := by
  unfold writes reads at h
  rcases h with h | h <;> cases e <;> simp [wr, rd] at h <;> obtain ⟨rfl, _⟩ := h <;> decide

theorem initNext_isInit (n : Nat) (hn : n < 3) : isInitOf (initNext n) n := by
  have : n = 0 ∨ n = 1 ∨ n = 2 := by omega
  rcases this with rfl | rfl | rfl <;> simp [isInitOf, initNext]

theorem initNext_writes (n : Nat) (hn : n < 3) : writes (initNext n) (.next n) none := by
  have : n = 0 ∨ n = 1 ∨ n = 2 := by omega
  rcases this with rfl | rfl | rfl <;> simp [writes, wr, initNext]

theorem init_unique_next {e : Ev} {n : Nat} {v : Option Nat}
    (hi : isInitOf e n) (_ : writes e (.next n) v) : e = initNext n := by
  rcases hi with ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ <;> rfl

theorem init_no_reads {e : Ev} {n : Nat} {ℓ : Loc} {v : Option Nat}
    (hi : isInitOf e n) (hr : reads e ℓ v) : False := by
  unfold reads at hr
  rcases hi with ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ <;> simp [rd] at hr

theorem init_no_self {e : Ev} {n : Nat} {ℓ : Loc}
    (hi : isInitOf e n) (hw : writes e ℓ (some n)) : False := by
  unfold writes at hw
  rcases hi with ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ <;> simp [wr] at hw

theorem init_hb_publish {e : Ev} {n : Nat} (hi : isInitOf e n) (_ : n < 3) :
    hb e (publish n) := by
  rcases hi with ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ <;> simp [hb, publish, Ev.t]

theorem append_writes (k : Nat) (hk : k + 1 < 3) :
    writes (publish (k + 1)) (.next k) (some (k + 1)) := by
  have : k = 0 ∨ k = 1 := by omega
  rcases this with rfl | rfl <;> simp [writes, wr, publish]

theorem next_write_shape {e : Ev} {n : Nat} {v : Option Nat}
    (hw : writes e (.next n) v) (hne : e ≠ initNext n) :
    ∃ r, reads e (.next n) r ∧ (v = none → r = none) := by
  unfold writes at hw
  cases e <;> simp [wr] at hw <;> obtain ⟨h1, h2⟩ := hw <;> subst h1 <;> subst h2
  all_goals first
    | exact ⟨none, rfl, fun _ => rfl⟩
    | (exfalso; simp [initNext] at hne)

theorem pointer_source {e : Ev} {n : Nat}
    (hu : Uses writes reads e n) (hni : ¬ isInitOf e n) :
    e = publish n ∨ ∃ s, hb s e ∧
      (s = publish n ∨ (∃ ℓ, reads s ℓ (some n) ∧ isSC s) ∨
       (Uses writes reads s n ∧ ¬ isInitOf s n)) := by
  unfold Uses writes reads at hu
  unfold isInitOf at hni
  cases e <;> simp [wr, rd] at hu hni
  all_goals (try simp only [Loc.node] at hu hni)
  -- initialisation events: they only use their own node, which is excluded
  all_goals (try (exfalso; omega))
  all_goals (try rcases hu with ⟨ℓ, ⟨x, ⟨rfl, _⟩ | ⟨rfl, _⟩⟩, hu⟩ | hu)
  all_goals (try subst hu)
  -- each remaining use is either the publication itself or preceded by it
  all_goals first
    | (left; simp [publish]; done)
    | (refine Or.inr ⟨_, ?_, Or.inl rfl⟩; simp [hb, publish, Ev.t])

def model : Model where
  Event := Ev
  hb := Witness.hb
  writes := Witness.writes
  reads := Witness.reads
  isSC := Witness.isSC
  rf := Witness.rf
  mo := Witness.mo
  numNodes := 3
  val := Witness.val
  publish := Witness.publish
  initNext := Witness.initNext
  isInitOf := Witness.isInitOf
  hb_trans := fun h1 h2 => Nat.lt_trans h1 h2
  hb_irrefl := fun a => Nat.lt_irrefl a.t
  hb_wf := Witness.hb_wf
  writes_fun := Witness.writes_fun
  rf_val := Witness.rf_val
  read_has_rf := Witness.read_has_rf
  mo_trans := fun h1 h2 => by
    obtain ⟨ℓ, v, v', a1, a2, a3⟩ := h1
    obtain ⟨ℓ', u, u', b1, b2, b3⟩ := h2
    rw [a2] at b1
    simp only [Option.some.injEq, Prod.mk.injEq] at b1
    obtain ⟨rfl, rfl⟩ := b1
    exact ⟨ℓ, v, u', a1, b2, Nat.lt_trans a3 b3⟩
  mo_irrefl := fun a h => Nat.lt_irrefl a.t (Witness.mo_hb h)
  mo_total := Witness.mo_total
  mo_wf := Subrelation.wf Witness.mo_hb Witness.hb_wf
  coherence_ww := Witness.coherence_ww
  coherence_wr := Witness.coherence_wr
  rmw_atomic := Witness.rmw_atomic
  sc_rf_hb := Witness.sc_rf_hb
  access_exists := Witness.access_exists
  initNext_isInit := Witness.initNext_isInit
  initNext_writes := Witness.initNext_writes
  init_unique_next := Witness.init_unique_next
  init_no_reads := Witness.init_no_reads
  init_no_self := Witness.init_no_self
  init_hb_publish := Witness.init_hb_publish
  append_writes := Witness.append_writes
  next_write_shape := Witness.next_write_shape
  pointer_source := Witness.pointer_source

def A : Update model where
  start := Ev.aStart
  finish := Ev.aFinish
  pred := 0
  value := 20
  linked := (by decide : 0 + 1 < 3)
  start_cas := (by decide : Ev.aStart.t < Ev.appA.t)
  cas_finish := (by decide : Ev.appA.t < Ev.aFinish.t)
  payload := rfl

def B : Update model where
  start := Ev.bStart
  finish := Ev.bFinish
  pred := 1
  value := 30
  linked := (by decide : 1 + 1 < 3)
  start_cas := (by decide : Ev.bStart.t < Ev.appB.t)
  cas_finish := (by decide : Ev.appB.t < Ev.bFinish.t)
  payload := rfl

def G : Get model where
  start := Ev.gStart
  lastRead := Ev.gRead
  node := 2
  start_read := (by decide : Ev.gStart.t < Ev.gRead.t)
  read_null := (rfl : rd Ev.gRead = some (.next 2, none))

/-- The main theorem is not vacuous: it applies to this execution. -/
theorem nonvacuous : G.result = (30 : UInt32) :=
  get_returns_B A B G
    (by decide : Ev.aFinish.t < Ev.bStart.t)
    (by decide : Ev.bFinish.t < Ev.gStart.t)
    (Or.inr (Or.inr rfl))

end Witness
end ArcShift
