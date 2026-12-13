import Reclamation.StepsA
import Reclamation.StepsB
import Reclamation.StepsC
import Reclamation.Clone

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

/-! # Main theorem

Every reachable state satisfies the invariant `Inv`; in particular no thread ever accesses
freed memory (`err` stays `false`), and every `ArcShift` handle points to a live node. -/

namespace Reclamation
open State

theorem inv_tstep {s : State} {me c : Nat} {t : TS} (h : Inv s)
    (hme : s.threads[me]? = some t) : Inv (tstep s me t c) := by
  cases t with
  | idle hh =>
    by_cases hc : c ≤ 2
    · exact step_idle_op h hme hc
    · exact step_clone h hme (by omega)
  | jR1 k st r0 right rdF seen np =>
    cases np with
    | none => exact step_jR1_none h hme
    | some z => exact step_jR1_some h hme
  | done => exact step_done h
  | _ =>
    first
      | exact step_aLoad h hme | exact step_aIncAdv h hme | exact step_aReload h hme
      | exact step_aIncWeak h hme | exact step_aDecAdv h hme | exact step_aDecWeak h hme
      | exact step_sLoad h hme | exact step_sIncWeak h hme | exact step_sCas h hme
      | exact step_sUndo h hme | exact step_sReload h hme | exact step_sFailDecStrong h hme
      | exact step_sFailDecWeak h hme | exact step_sDecWeakB h hme
      | exact step_sDecStrongA h hme | exact step_sDecWeakA h hme | exact step_wDecWeakA h hme
      | exact step_jAcq h hme | exact step_jF1 h hme | exact step_jF2 h hme
      | exact step_jF3 h hme | exact step_jF4 h hme | exact step_jX2 h hme
      | exact step_jX4 h hme | exact step_jR2 h hme | exact step_jR3 h hme
      | exact step_jE h hme | exact step_jEnd h hme
      | exact step_dW2 h hme | exact step_dW3 h hme | exact step_dW4 h hme
      | exact step_dW5 h hme | exact step_dW6 h hme | exact step_dW7 h hme
      | exact step_uU1 h hme | exact step_uU2 h hme | exact step_uU3 h hme
      | exact step_uU3f h hme | exact step_uU4 h hme | exact step_uU5 h hme
      | exact step_uU7 h hme | exact step_pP1 h hme

theorem inv_step {s : State} (h : Inv s) (me c : Nat) : Inv (step s me c) := by
  unfold step
  split
  · rename_i t hme; exact inv_tstep h hme
  · exact h

theorem init_alive (n : Nat) : init.alive n ↔ n = 0 := by
  by_cases e : n = 0 <;> simp [init, State.alive, e]

theorem inv_init : Inv init := by
  have hal := init_alive
  have hT : init.threads = [.idle 0] := rfl
  have h0 : init.nodes 0 = ({ alive := true, strong := some 1, wcnt := 1 } : Node) := rfl
  have hth : ∀ (j : Nat) (u : TS), init.threads[j]? = some u → j = 0 ∧ u = .idle 0 := by
    intro j u hj; rw [hT] at hj
    cases j with
    | zero => simp at hj; exact ⟨rfl, hj.symm⟩
    | succ j => simp at hj
  constructor
  · rfl
  · intro n hn ha; rw [hal] at ha; subst ha; simp [init] at hn
  · intro n q hn hq; rw [hal] at hn; subst hn; rw [h0] at hq; cases hq
  · intro n m hn _ hm; rw [hal] at hn hm; omega
  · intro n p hn hp; rw [hal] at hn; subst hn; rw [h0] at hp; cases hp
  · intro n m hn _ hm hh; rw [hal] at hn hh; omega
  · intro n m hn _ hm hh; rw [hal] at hn hh; omega
  · intro n hn; rw [hal] at hn; subst hn
    have : link init 0 = 0 := by
      apply link_zero; intro m hm hp; rw [hal] at hm; subst hm; rw [h0] at hp; cases hp
    rw [this, h0, hT]; simp [wsum, wtl, grp]
  · intro n k hn hk; rw [hal] at hn; subst hn; rw [h0] at hk; simp at hk; subst hk
    rw [hT]; simp [ssum, stl]
  · intro n hn; rw [hT]; simp [asum, atl]
  · intro n hn hd; rw [hal] at hn; subst hn; rw [h0] at hd; cases hd
  · intro u hu n hn; rw [hT] at hu; simp at hu; subst hu; simp [refs] at hn; subst hn
    exact (hal 0).2 rfl
  · intro j hj; cases hj
  · intro j tj htj hJ; obtain ⟨_, rfl⟩ := hth j tj htj; simp [isJ] at hJ
  · intro i ti hti; obtain ⟨_, rfl⟩ := hth i ti hti; trivial
  · intro j tj i ti x v hj; cases hj
  · intro j tj st low i ti htj hsc; obtain ⟨_, rfl⟩ := hth j tj htj; simp [scanInfo] at hsc

theorem reachable_inv {s : State} (hr : Reachable s) : Inv s := by
  induction hr with
  | init => exact inv_init
  | step me c _ ih => exact inv_step ih me c

/-- **Main theorem.** In every reachable state of the model:
* no thread has ever dereferenced a freed node (the model sets `err` on any access to a
  node that is not alive, and on reading `STRONG_DROPPED` in the strong-advance closure), and
* every `ArcShift` instance (`idle h` thread) points to a live (not deallocated) node;
  more generally, every node a thread may dereference next is alive. -/
theorem arcshift_never_dangles {s : State} (hr : Reachable s) :
    s.err = false ∧
    (∀ t ∈ s.threads, ∀ h, t = .idle h → s.alive h) ∧
    (∀ t ∈ s.threads, ∀ n ∈ refs t, s.alive n) := by
  have h := reachable_inv hr
  refine ⟨h.noErr, ?_, h.refsA⟩
  intro t ht hh e; subst e
  exact h.refsA _ ht hh (by simp [refs])

end Reclamation
