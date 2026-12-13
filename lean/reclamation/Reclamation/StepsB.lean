import Reclamation.Counter

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

namespace Reclamation
open State

theorem Inv.strong_ne_none_of_ctgt {s : State} (h : Inv s) {i : Nat} {t : TS}
    (hi : s.threads[i]? = some t) {b : Nat} (hb : ctgt t = some b) (hal : s.alive b) :
    (s.nodes b).strong ≠ none := by
  intro hn
  exact ((h.dropped b hal hn).1 t (List.mem_of_getElem? hi)).2 hb

theorem Inv.strong_ne_none_of_stl {s : State} (h : Inv s) {i : Nat} {t : TS}
    (hi : s.threads[i]? = some t) {b : Nat} (hb : b ∈ stl t) (hal : s.alive b) :
    (s.nodes b).strong ≠ none := by
  intro hn
  exact ((h.dropped b hal hn).1 t (List.mem_of_getElem? hi)).1 hb

theorem step_sLoad {s : State} {me c : Nat} {k : Kont} {a b : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.sLoad k a b)) :
    Inv (tstep s me (.sLoad k a b) c) := by
  have ha : s.alive a := h.alive_of_ref hme (by simp [refs])
  have hb : s.alive b := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  have hnn := h.strong_ne_none_of_ctgt hme (by simp [ctgt]) hb
  simp only [tstep, hb, ite_true]
  split
  · refine inv_simple h hme ?_; constructor
    sauto
  · refine inv_simple h hme ?_; constructor
    sauto
  · contradiction

theorem step_sCas {s : State} {me c : Nat} {k : Kont} {a b bs : Nat} {pre : Bool} (h : Inv s)
    (hme : s.threads[me]? = some (.sCas k a b bs pre)) :
    Inv (tstep s me (.sCas k a b bs pre) c) := by
  have ha : s.alive a := h.alive_of_ref hme (by simp [refs])
  have hb : s.alive b := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  have hnn := h.strong_ne_none_of_ctgt hme (by simp [ctgt]) hb
  have hw := h.weakC b hb; have hs := h.strongC b; have hadv := h.advC b hb
  simp only [tstep, hb, ite_true]
  split
  · rename_i x hx
    split
    · rename_i hxb; subst hxb
      refine inv_counter (CounterOK.setS _) h hme ?_; constructor
      all_goals (try rw [hx] at hs; have hs := hs x rfl)
      sauto
    · split
      · refine inv_simple h hme ?_; constructor
        sauto
      · split
        · refine inv_simple h hme ?_; constructor
          sauto
        · refine inv_simple h hme ?_; constructor
          sauto
  · contradiction

theorem step_sFailDecStrong {s : State} {me c : Nat} {k : Kont} {a b : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.sFailDecStrong k a b)) :
    Inv (tstep s me (.sFailDecStrong k a b) c) := by
  have ha : s.alive a := h.alive_of_ref hme (by simp [refs])
  have hb : s.alive b := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  have hnn := h.strong_ne_none_of_stl hme (by simp [stl]) hb
  have hw := h.weakC b hb; have hs := h.strongC b; have hadv := h.advC b hb
  have hst := tsum_ge stl s.threads me _ b hme; rw [← ssum_eq] at hst
  simp only [tstep, hb, ite_true]
  split
  · rename_i x hx
    have hs := hs x hb hx
    have hx0 : x ≠ 0 := by
      have := count_pos_of_mem (show b ∈ stl (.sFailDecStrong k a b) by simp [stl]); omega
    split
    · refine inv_counter (CounterOK.setS _) h hme ?_; constructor
      sauto
    · refine inv_counter (CounterOK.setS _) h hme ?_; constructor
      sauto
  · contradiction

theorem step_sDecStrongA {s : State} {me c : Nat} {k : Kont} {a b : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.sDecStrongA k a b)) :
    Inv (tstep s me (.sDecStrongA k a b) c) := by
  have ha : s.alive a := h.alive_of_ref hme (by simp [refs])
  have hb : s.alive b := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  have hnn := h.strong_ne_none_of_stl hme (by simp [stl]) ha
  have hw := h.weakC a ha; have hs := h.strongC a; have hadv := h.advC a ha
  have hst := tsum_ge stl s.threads me _ a hme; rw [← ssum_eq] at hst
  simp only [tstep, ha, ite_true]
  split
  · rename_i x hx
    have hs := hs x ha hx
    have hx0 : x ≠ 0 := by
      have := count_pos_of_mem (show a ∈ stl (.sDecStrongA k a b) by simp [stl]); omega
    cases k
    all_goals first | (exfalso; exact hl.1 rfl) | skip
    all_goals split
    all_goals refine inv_counter (CounterOK.setS _) h hme ?_
    all_goals constructor
    all_goals sauto
  · contradiction

theorem step_aLoad {s : State} {me c : Nat} {k : Kont} {a i : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.aLoad k a i)) :
    Inv (tstep s me (.aLoad k a i) c) := by
  have ha : s.alive a := h.alive_of_ref hme (by simp [refs])
  have hi : s.alive i := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  simp only [tstep, hi, ite_true]
  split
  · rename_i v hv
    refine inv_simple h hme ?_; constructor
    all_goals (try simp only [TInv, setT_nodes, hv]; try simp)
    sauto
  · rename_i hnx
    split
    · rename_i hia; subst hia
      cases k
      all_goals refine inv_simple h hme ?_
      all_goals constructor
      all_goals sauto
    · split
      · rename_i hk; subst hk
        refine inv_simple h hme ?_; constructor
        sauto
      · rename_i hia hk
        refine inv_simple h hme ?_; constructor
        case hcN =>
          intro n hn hd hc
          simp only [ctgt, Option.some.injEq] at hc; subst hc
          have := ((h.dropped _ hn hd).2 hnx) _ (List.mem_of_getElem? hme)
          simp [stl, primS, hk] at this
        all_goals sauto

theorem step_uU1 {s : State} {me c : Nat} {i : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.uU1 i)) :
    Inv (tstep s me (.uU1 i) c) := by
  have hi : s.alive i := h.alive_of_ref hme (by simp [refs])
  simp only [tstep, hi, ite_true]
  split
  · refine inv_simple h hme ?_; constructor
    sauto
  · split
    · refine inv_simple h hme ?_; constructor
      sauto
    · refine inv_simple h hme ?_; constructor
      sauto

theorem step_uU2 {s : State} {me c : Nat} {i : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.uU2 i)) :
    Inv (tstep s me (.uU2 i) c) := by
  have hi : s.alive i := h.alive_of_ref hme (by simp [refs])
  have hw := h.weakC i hi; have hs := h.strongC i; have hadv := h.advC i hi
  simp only [tstep, hi, ite_true]
  refine inv_counter CounterOK.incW h hme ?_; constructor
  sauto

theorem step_uU3f {s : State} {me c : Nat} {i : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.uU3f i)) :
    Inv (tstep s me (.uU3f i) c) := by
  have hi : s.alive i := h.alive_of_ref hme (by simp [refs])
  have hw := h.weakC i hi; have hs := h.strongC i; have hadv := h.advC i hi
  have hwt := tsum_ge wtl s.threads me _ i hme; rw [← wsum_eq] at hwt
  simp only [tstep, hi, ite_true]
  refine inv_counter CounterOK.decW h hme ?_; constructor
  sauto

theorem step_uU4 {s : State} {me c : Nat} {i v : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.uU4 i v)) :
    Inv (tstep s me (.uU4 i v) c) := by
  have hi : s.alive i := h.alive_of_ref hme (by simp [refs])
  have hv : s.alive v := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  have hw := h.weakC i hi; have hs := h.strongC i; have hadv := h.advC i hi
  simp only [tstep, hi, ite_true]
  refine inv_counter CounterOK.setHn h hme ?_; constructor
  sauto

theorem step_uU5 {s : State} {me c : Nat} {i v : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.uU5 i v)) :
    Inv (tstep s me (.uU5 i v) c) := by
  have hi : s.alive i := h.alive_of_ref hme (by simp [refs])
  have hv : s.alive v := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  have hnn := h.strong_ne_none_of_stl hme (by simp [stl]) hi
  have hw := h.weakC i hi; have hs := h.strongC i; have hadv := h.advC i hi
  have hst := tsum_ge stl s.threads me _ i hme; rw [← ssum_eq] at hst
  simp only [tstep, hi, ite_true]
  split
  · rename_i x hx
    have hs := hs x hi hx
    have hx0 : x ≠ 0 := by
      have := count_pos_of_mem (show i ∈ stl (.uU5 i v) by simp [stl]); omega
    split
    · refine inv_counter (CounterOK.setS _) h hme ?_; constructor
      sauto
    · refine inv_counter (CounterOK.setS _) h hme ?_; constructor
      sauto
  · contradiction

theorem step_uU7 {s : State} {me c : Nat} {i v : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.uU7 i v)) :
    Inv (tstep s me (.uU7 i v) c) := by
  have hi : s.alive i := h.alive_of_ref hme (by simp [refs])
  have hv : s.alive v := h.alive_of_ref hme (by simp [refs])
  have hw := h.weakC i hi; have hs := h.strongC i; have hadv := h.advC i hi
  have hwt := tsum_ge wtl s.threads me _ i hme; rw [← wsum_eq] at hwt
  simp only [tstep, hi, ite_true]
  refine inv_counter CounterOK.decW h hme ?_; constructor
  sauto

theorem step_pP1 {s : State} {me c : Nat} {r : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.pP1 r)) :
    Inv (tstep s me (.pP1 r) c) := by
  have hi : s.alive r := h.alive_of_ref hme (by simp [refs])
  have hnn := h.strong_ne_none_of_stl hme (by simp [stl]) hi
  have hw := h.weakC r hi; have hs := h.strongC r; have hadv := h.advC r hi
  have hst := tsum_ge stl s.threads me _ r hme; rw [← ssum_eq] at hst
  simp only [tstep, hi, ite_true]
  split
  · rename_i x hx
    have hs := hs x hi hx
    have hx0 : x ≠ 0 := by
      have := count_pos_of_mem (show r ∈ stl (.pP1 r) by simp [stl]); omega
    split
    · refine inv_counter (CounterOK.setS _) h hme ?_; constructor
      sauto
    · refine inv_counter (CounterOK.setS _) h hme ?_; constructor
      sauto
  · contradiction

end Reclamation
