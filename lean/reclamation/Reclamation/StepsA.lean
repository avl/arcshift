import Reclamation.Counter

/-! Steps of `do_advance_impl` and of the closures of `do_advance_strong`/`do_advance_weak`. -/

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

namespace Reclamation
open State

theorem step_aIncAdv {s : State} {me c : Nat} {k : Kont} {a i : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.aIncAdv k a i)) :
    Inv (tstep s me (.aIncAdv k a i) c) := by
  have hi : s.alive i := h.alive_of_ref hme (by simp [refs])
  have ha : s.alive a := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  have hw := h.weakC i hi; have hs := h.strongC i; have hadv := h.advC i hi
  simp only [tstep, hi, if_true]
  refine inv_counter CounterOK.incA h hme ?_
  constructor
  sauto

theorem step_aIncWeak {s : State} {me c : Nat} {k : Kont} {a i v : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.aIncWeak k a i v)) :
    Inv (tstep s me (.aIncWeak k a i v) c) := by
  have hi : s.alive i := h.alive_of_ref hme (by simp [refs])
  have ha : s.alive a := h.alive_of_ref hme (by simp [refs])
  have hv : s.alive v := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  have hw := h.weakC v hv; have hs := h.strongC v; have hadv := h.advC v hv
  simp only [tstep, hv, if_true]
  refine inv_counter CounterOK.incW h hme ?_
  constructor
  sauto

theorem step_aDecAdv {s : State} {me c : Nat} {k : Kont} {a i v : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.aDecAdv k a i v)) :
    Inv (tstep s me (.aDecAdv k a i v) c) := by
  have hi : s.alive i := h.alive_of_ref hme (by simp [refs])
  have ha : s.alive a := h.alive_of_ref hme (by simp [refs])
  have hv : s.alive v := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  have hw := h.weakC i hi; have hs := h.strongC i; have hadv := h.advC i hi
  have hat := tsum_ge atl s.threads me _ i hme; rw [← asum_eq] at hat
  simp only [tstep, hi, if_true]
  split
  · refine inv_counter CounterOK.decA h hme ?_
    constructor
    sauto
  · refine inv_counter CounterOK.decA h hme ?_
    constructor
    sauto

theorem step_aDecWeak {s : State} {me c : Nat} {k : Kont} {a i v : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.aDecWeak k a i v)) :
    Inv (tstep s me (.aDecWeak k a i v) c) := by
  have hi : s.alive i := h.alive_of_ref hme (by simp [refs])
  have ha : s.alive a := h.alive_of_ref hme (by simp [refs])
  have hv : s.alive v := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  have hw := h.weakC i hi; have hs := h.strongC i; have hadv := h.advC i hi
  have hwt := tsum_ge wtl s.threads me _ i hme; rw [← wsum_eq] at hwt
  simp only [tstep, hi, if_true]
  refine inv_counter CounterOK.decW h hme ?_
  constructor
  sauto

theorem step_sIncWeak {s : State} {me c : Nat} {k : Kont} {a b : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.sIncWeak k a b)) :
    Inv (tstep s me (.sIncWeak k a b) c) := by
  have ha : s.alive a := h.alive_of_ref hme (by simp [refs])
  have hb : s.alive b := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  have hw := h.weakC b hb; have hs := h.strongC b; have hadv := h.advC b hb
  simp only [tstep, hb, if_true]
  refine inv_counter CounterOK.incW h hme ?_
  constructor
  sauto

theorem step_sUndo {s : State} {me c : Nat} {k : Kont} {a b e : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.sUndo k a b e)) :
    Inv (tstep s me (.sUndo k a b e) c) := by
  have ha : s.alive a := h.alive_of_ref hme (by simp [refs])
  have hb : s.alive b := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  have hw := h.weakC b hb; have hs := h.strongC b; have hadv := h.advC b hb
  have hwt := tsum_ge wtl s.threads me _ b hme; rw [← wsum_eq] at hwt
  simp only [tstep, hb, if_true]
  split
  · refine inv_counter CounterOK.decW h hme ?_
    constructor
    sauto
  · refine inv_counter CounterOK.decW h hme ?_
    constructor
    sauto

theorem step_sFailDecWeak {s : State} {me c : Nat} {k : Kont} {a b : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.sFailDecWeak k a b)) :
    Inv (tstep s me (.sFailDecWeak k a b) c) := by
  have ha : s.alive a := h.alive_of_ref hme (by simp [refs])
  have hb : s.alive b := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  have hw := h.weakC b hb; have hs := h.strongC b; have hadv := h.advC b hb
  have hwt := tsum_ge wtl s.threads me _ b hme; rw [← wsum_eq] at hwt
  simp only [tstep, hb, if_true]
  refine inv_counter CounterOK.decW h hme ?_
  constructor
  sauto

theorem step_sDecWeakB {s : State} {me c : Nat} {k : Kont} {a b : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.sDecWeakB k a b)) :
    Inv (tstep s me (.sDecWeakB k a b) c) := by
  have ha : s.alive a := h.alive_of_ref hme (by simp [refs])
  have hb : s.alive b := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  have hw := h.weakC b hb; have hs := h.strongC b; have hadv := h.advC b hb
  have hwt := tsum_ge wtl s.threads me _ b hme; rw [← wsum_eq] at hwt
  simp only [tstep, hb, if_true]
  refine inv_counter CounterOK.decW h hme ?_
  constructor
  sauto

theorem step_sDecWeakA {s : State} {me c : Nat} {k : Kont} {a b : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.sDecWeakA k a b)) :
    Inv (tstep s me (.sDecWeakA k a b) c) := by
  have ha : s.alive a := h.alive_of_ref hme (by simp [refs])
  have hb : s.alive b := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  have hw := h.weakC a ha; have hs := h.strongC a; have hadv := h.advC a ha
  have hwt := tsum_ge wtl s.threads me _ a hme; rw [← wsum_eq] at hwt
  simp only [tstep, ha, if_true]
  cases k
  all_goals first | (exfalso; exact hl.1 rfl) | skip
  all_goals refine inv_counter CounterOK.decW h hme ?_
  all_goals constructor
  all_goals sauto

theorem step_wDecWeakA {s : State} {me c : Nat} {a b : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.wDecWeakA a b)) :
    Inv (tstep s me (.wDecWeakA a b) c) := by
  have ha : s.alive a := h.alive_of_ref hme (by simp [refs])
  have hb : s.alive b := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  have hw := h.weakC a ha; have hs := h.strongC a; have hadv := h.advC a ha
  have hwt := tsum_ge wtl s.threads me _ a hme; rw [← wsum_eq] at hwt
  simp only [tstep, ha, if_true]
  refine inv_counter CounterOK.decW h hme ?_
  constructor
  sauto

end Reclamation
