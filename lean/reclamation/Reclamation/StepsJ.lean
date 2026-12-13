import Reclamation.JLocal

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

/-! Janitor steps that change no node. -/

namespace Reclamation
open State

theorem step_jF1 {s : State} {me c : Nat} {k : JK} {st r0 cu : Nat} {rd : Option Nat}
    {seen : Bool} (h : Inv s) (hme : s.threads[me]? = some (.jF1 k st r0 cu rd seen)) :
    Inv (tstep s me (.jF1 k st r0 cu rd seen) c) := by
  have hcu : s.alive cu := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme
  have hm : s.mutex = some me := hl.1.1
  simp only [tstep, hcu, ite_true]
  refine inv_jlocal h hme ⟨rfl, rfl, fun _ => Nat.le_refl _, rfl, ?_, rfl, ?_, ?_, ?_, ?_⟩
  · intro n hn; exact h.alive_of_ref hme (by simpa [refs] using hn)
  · exact tinv_setT (by simp) (by simp) hl
  · intro z hz; rcases hz with hz | hz | ⟨x, hz⟩
    · exact Or.inl hz
    · exact Or.inr (Or.inl hz)
    · simp [win] at hz
  · exact winJ_of h hme hm rfl (fun _ _ _ _ _ _ _ _ _ _ hp => hp)
  · apply scJ_of h hme
    intro st' low hsc
    cases seen <;> cases hls : liveStrong (s.nodes cu).strong <;> simp [scanInfo, hls] at hsc
    obtain ⟨rfl, rfl⟩ := hsc
    refine ⟨cu + 1, rfl, ?_⟩
    intro n _ h1 h2
    have : n = cu := by omega
    subst this
    revert hls
    cases (s.nodes n).strong with
    | none => simp
    | some k => cases k <;> simp [liveStrong]

theorem Inv.prev_alive {s : State} (h : Inv s) {me : Nat} {t : TS} (hm : s.mutex = some me)
    (hme : s.threads[me]? = some t) (hx : excRight t = none) {n p : Nat} (hn : s.alive n)
    (hp : (s.nodes n).prev = some p) : s.alive p := by
  rcases (h.prevS n p hn hp).2.2 with h1 | ⟨j, tj, hj, htj, hex⟩
  · exact h1
  · rw [hm] at hj; simp at hj; subst hj
    rw [hme] at htj; simp at htj; subst htj
    rw [hx] at hex; cases hex

theorem Inv.delOK_start {s : State} (h : Inv s) {me : Nat} {k : JK} {st r0 cu : Nat}
    {rd : Option Nat} {seen : Bool} (hme : s.threads[me]? = some (.jF2 k st r0 cu rd seen))
    (hpn : (s.nodes cu).prev = none) : delOK s me st r0 st := by
  have hcu : s.alive cu := h.alive_of_ref hme (by simp [refs])
  have hst : s.alive st := h.alive_of_ref hme (by simp [refs])
  obtain ⟨⟨hm, hp, hc, hr⟩, hfx, _⟩ := h.loc me _ hme
  obtain ⟨_, hgap, _⟩ := h.prevS st r0 hst hp
  refine ⟨hm, hr, Nat.le_refl _, ?_, fun _ => hp, ?_⟩
  · intro q hq hqr
    by_cases hqc : q < cu
    · exact absurd hq (h.prevN cu q hcu hpn hqc)
    · exact hfx q hq (by omega) hqr
  · intro q hq hqs
    by_cases hqr : q ≤ r0
    · exact hqr
    · exact absurd hq (hgap q (by omega) hqs)

theorem step_jF2 {s : State} {me c : Nat} {k : JK} {st r0 cu : Nat} {rd : Option Nat}
    {seen : Bool} (h : Inv s) (hme : s.threads[me]? = some (.jF2 k st r0 cu rd seen)) :
    Inv (tstep s me (.jF2 k st r0 cu rd seen) c) := by
  have hcu : s.alive cu := h.alive_of_ref hme (by simp [refs])
  have hst : s.alive st := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme
  have hm : s.mutex = some me := hl.1.1
  simp only [tstep, hcu, ite_true]
  split
  · rename_i hpn
    have hd := h.delOK_start hme hpn
    obtain ⟨⟨_, hp, hc, hr⟩, hfx, hrd⟩ := hl
    have hwin : ∀ (x : Nat), s.alive x → x < cu → False :=
      fun x hx hxc => h.prevN cu x hcu hpn hxc hx
    have hsc : ∀ st' low, scanInfo (jLoop k st r0 (some r0) st rd rd seen) = some (st', low) →
        ∃ low', scanInfo (.jF2 k st r0 cu rd seen) = some (st', low') ∧
        ∀ n, s.alive n → low ≤ n → n < low' → (s.nodes n).strong = some 0 ∨
          (s.nodes n).strong = none ∨ st' ≤ n := by
      intro st' low hs
      cases seen
      · cases rd with
        | none => simp [jLoop, scanInfo] at hs; obtain ⟨rfl, rfl⟩ := hs
                  exact ⟨cu, rfl, fun n hn _ h2 => absurd (hwin n hn h2) id⟩
        | some m => simp only [jLoop] at hs; split at hs <;> simp [scanInfo] at hs <;>
                    (obtain ⟨rfl, rfl⟩ := hs) <;>
                    exact ⟨cu, rfl, fun n hn _ h2 => absurd (hwin n hn h2) id⟩
      · cases rd with
        | none => simp [jLoop, scanInfo] at hs
        | some m => simp only [jLoop] at hs; split at hs <;> simp [scanInfo] at hs
    cases rd with
    | none =>
      simp only [jLoop]
      refine inv_jlocal h hme ⟨rfl, rfl, fun _ => by simp [wtl], by simp [stl], ?_, rfl, ?_, ?_, ?_,
        scJ_of h hme hsc⟩
      · intro n hn; simp [refs] at hn
        rcases hn with rfl | rfl <;> exact h.alive_of_ref hme (by simp [refs])
      · apply tinv_setT (by simp) (by simp)
        exact ⟨hd, rfl, by simp, by simp, fun _ => ⟨rfl, hp⟩, by simp⟩
      · intro z hz; rcases hz with hz | hz | ⟨x, hz⟩
        · exact Or.inl (by simpa [wtl] using hz)
        · exact Or.inr (Or.inl hz)
        · simp [win] at hz
      · refine winJ_of h hme hm rfl ?_
        intro i ti x v _ _ _ hx _ _ hp'
        rcases hp' with hp' | ⟨r, hr', _⟩
        · exact absurd (hwin x hx hp') id
        · cases hr'
    | some m =>
      have hmr := hrd m rfl
      simp only [jLoop]
      split
      · rename_i hrm; subst hrm
        refine inv_jlocal h hme ⟨rfl, rfl, fun _ => by simp [wtl], by simp [stl], ?_, rfl, ?_, ?_, ?_,
          scJ_of h hme (by simpa [jLoop] using hsc)⟩
        · intro n hn; simp [refs] at hn
          rcases hn with rfl | rfl | rfl <;> exact h.alive_of_ref hme (by simp [refs])
        · apply tinv_setT (by simp) (by simp)
          exact ⟨hd, hp, by simp, fun _ r hr => by simp at hr; omega⟩
        · intro z hz; rcases hz with hz | hz | ⟨x, hz⟩
          · exact Or.inl (by simpa [wtl] using hz)
          · exact Or.inr (Or.inl hz)
          · simp [win] at hz
        · refine winJ_of h hme hm rfl ?_
          intro i ti x v _ _ _ hx _ _ hp'
          rcases hp' with hp' | hp'
          · exact absurd (hwin x hx hp') id
          · exact hp'
      · rename_i hrm
        refine inv_jlocal h hme ⟨rfl, rfl, fun _ => by simp [wtl], by simp [stl], ?_, rfl, ?_, ?_, ?_,
          scJ_of h hme (by simpa [jLoop, hrm] using hsc)⟩
        · intro n hn; simp [refs] at hn
          rcases hn with rfl | rfl | rfl <;> exact h.alive_of_ref hme (by simp [refs])
        · apply tinv_setT (by simp) (by simp)
          refine ⟨hd, hp, fun m' hm' => ?_, fun hh => by simp at hh⟩
          simp at hm'; subst hm'
          exact ⟨rfl, hmr.2.2, by omega⟩
        · intro z hz; rcases hz with hz | hz | ⟨x, hz⟩
          · exact Or.inl (by simpa [wtl] using hz)
          · exact Or.inr (Or.inl hz)
          · simp [win] at hz
        · refine winJ_of h hme hm rfl ?_
          intro i ti x v _ _ _ hx _ _ hp'
          rcases hp' with hp' | hp'
          · exact absurd (hwin x hx hp') id
          · exact hp'
  · rename_i p hpp
    have hpa : s.alive p := h.prev_alive hm hme rfl hcu hpp
    refine inv_jlocal h hme ⟨rfl, rfl, fun _ => Nat.le_refl _, rfl, ?_, rfl, ?_, ?_, ?_, ?_⟩
    · intro n hn
      simp [refs] at hn
      rcases hn with rfl | rfl | rfl | rfl
      all_goals first | exact hpa | exact h.alive_of_ref hme (by simp [refs])
    · apply tinv_setT (by simp) (by simp)
      exact ⟨hl.1, hl.2.1, hl.2.2, hpp⟩
    · intro z hz; rcases hz with hz | hz | ⟨x, hz⟩
      · exact Or.inl hz
      · exact Or.inr (Or.inl hz)
      · simp [win] at hz
    · exact winJ_of h hme hm rfl (fun _ _ _ _ _ _ _ _ _ _ hp => hp)
    · apply scJ_of h hme
      intro st' low hsc
      refine ⟨low, ?_, fun n _ h1 h2 => absurd h2 (by omega)⟩
      cases seen <;> simp [scanInfo] at hsc ⊢; exact hsc

syntax "jcreep" : tactic
macro_rules
  | `(tactic| jcreep) => `(tactic| (
    intro z hz
    rcases hz with hz | hz | ⟨x, hz⟩
    · left
      first
        | exact hz
        | (simp only [wtl, List.mem_append] at hz ⊢; exact Or.inl hz)
        | (simp only [wtl, List.mem_append, Option.toList, List.mem_cons, List.not_mem_nil,
            or_false] at hz ⊢
           (repeat' split at hz) <;> (repeat' split) <;> simp_all)
    · right; left; simpa [stl] using hz
    · simp [win] at hz))

/-- The window thread of a window `(x, v)`: `x < v` and `v` alive. -/
theorem Inv.win_facts {s : State} (h : Inv s) {i : Nat} {ti : TS} (hti : s.threads[i]? = some ti)
    {x v : Nat} (hw : win ti = some (x, v)) : x < v ∧ s.alive v ∧ 0 < (s.nodes x).adv := by
  have hx : s.alive x := h.alive_of_ref hti (by cases ti <;> simp_all [win, refs])
  have hv : s.alive v := h.alive_of_ref hti (by cases ti <;> simp_all [win, refs])
  have hlt : x < v := by have hl := h.loc i ti hti; cases ti <;> simp_all [win, TInv]
  have hat : 1 ≤ (atl ti).count x := by cases ti <;> simp_all [win, atl]
  have ha := h.advC x hx
  have := tsum_ge atl s.threads i _ x hti; rw [← asum_eq] at this
  exact ⟨hlt, hv, by omega⟩

theorem step_jF4 {s : State} {me c : Nat} {k : JK} {st r0 cu p : Nat} {rd : Option Nat}
    {seen : Bool} (h : Inv s) (hme : s.threads[me]? = some (.jF4 k st r0 cu p rd seen)) :
    Inv (tstep s me (.jF4 k st r0 cu p rd seen) c) := by
  have hcu : s.alive cu := h.alive_of_ref hme (by simp [refs])
  have hpa : s.alive p := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme
  obtain ⟨⟨hm, hsp, hc, hr⟩, hfx, hrd, hpp⟩ := hl
  obtain ⟨hpc, hgap, _⟩ := h.prevS cu p hcu hpp
  have hsc : ∀ (rd' : Option Nat), ∀ st' low, scanInfo (.jF1 k st r0 p rd' seen) = some (st', low) →
      ∃ low', scanInfo (.jF4 k st r0 cu p rd seen) = some (st', low') ∧
      ∀ n, s.alive n → low ≤ n → n < low' → (s.nodes n).strong = some 0 ∨
        (s.nodes n).strong = none ∨ st' ≤ n := by
    intro rd' st' low hs
    cases seen <;> simp [scanInfo] at hs
    obtain ⟨rfl, rfl⟩ := hs
    exact ⟨cu, rfl, fun n hn h1 h2 => absurd hn (hgap n (by omega) h2)⟩
  simp only [tstep, hpa, ite_true]
  split
  · rename_i hadv
    refine inv_jlocal h hme ⟨rfl, rfl, fun _ => Nat.le_refl _, rfl, ?_, rfl, ?_, ?_, ?_,
      scJ_of h hme (hsc _)⟩
    · intro n hn; simp [refs] at hn
      rcases hn with rfl | rfl | rfl <;> exact h.alive_of_ref hme (by simp [refs])
    · apply tinv_setT (by simp) (by simp)
      refine ⟨⟨hm, hsp, by omega, hr⟩, hfx, ?_⟩
      intro r hr'; simp at hr'; subst hr'; exact ⟨hpc, hc, hcu⟩
    · jcreep
    · refine winJ_of h hme hm rfl ?_
      intro i ti x v _ hti hw _ _ _ hp'
      obtain ⟨hxv, hva, _⟩ := h.win_facts hti hw
      simp only [protect] at hp' ⊢
      rcases hp' with hp' | ⟨r, hr', hrv⟩
      · rcases Nat.lt_or_ge x p with h1 | h1
        · exact Or.inl h1
        · right; refine ⟨cu, rfl, ?_⟩
          by_cases hv : v < cu
          · exact absurd hva (hgap v (by omega) hv)
          · omega
      · right; refine ⟨cu, rfl, ?_⟩
        have := (hrd r hr').1; omega
  · rename_i hadv
    refine inv_jlocal h hme ⟨rfl, rfl, fun _ => Nat.le_refl _, rfl, ?_, rfl, ?_, ?_, ?_,
      scJ_of h hme (hsc _)⟩
    · intro n hn; simp [refs] at hn
      rcases hn with rfl | rfl | rfl <;> exact h.alive_of_ref hme (by simp [refs])
    · apply tinv_setT (by simp) (by simp)
      refine ⟨⟨hm, hsp, by omega, hr⟩, hfx, ?_⟩
      intro r hr'; have := hrd r hr'; exact ⟨by omega, this.2⟩
    · jcreep
    · refine winJ_of h hme hm rfl ?_
      intro i ti x v _ hti hw _ _ _ hp'
      obtain ⟨hxv, hva, hxa⟩ := h.win_facts hti hw
      simp only [protect] at hp' ⊢
      rcases hp' with hp' | hp'
      · rcases Nat.lt_or_ge x p with h1 | h1
        · exact Or.inl h1
        · have : x = p := by omega
          subst this; omega
      · exact Or.inr hp'

theorem Inv.jdelOK {s : State} {me st r0 right : Nat} (hd : delOK s me st r0 right) :
    s.mutex = some me := hd.1

theorem step_jR3 {s : State} {me c : Nat} {k : JK} {st r0 right : Nat} {rdF : Option Nat}
    {seen : Bool} (h : Inv s) (hme : s.threads[me]? = some (.jR3 k st r0 right rdF seen)) :
    Inv (tstep s me (.jR3 k st r0 right rdF seen) c) := by
  have hra : s.alive right := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme
  obtain ⟨hd, hrr⟩ := hl
  have hm := hd.1
  simp only [tstep, hra, ite_true]
  have hscs : ∀ t', isJ t' = true → (∀ st' low, scanInfo t' = some (st', low) → st' = st ∧ low = 0 ∧ seen = false) →
      ∀ st' low, scanInfo t' = some (st', low) → ∀ i ti, i ≠ me → s.threads[i]? = some ti →
      ∀ n ∈ stl ti, st' ≤ n ∨ n < low ∨ etgt ti = some n := by
    intro t' _ hs
    apply scJ_of h hme
    intro st' low hsc
    obtain ⟨rfl, rfl, rfl⟩ := hs st' low hsc
    exact ⟨0, rfl, fun n _ h1 h2 => absurd h2 (by omega)⟩
  cases hpr : (s.nodes right).prev with
  | none =>
    simp only [jLoop]
    refine inv_jlocal h hme ⟨rfl, rfl, fun _ => Nat.le_refl _, rfl, ?_, rfl, ?_, ?_, ?_, ?_⟩
    · intro n hn; simp [refs] at hn; subst hn; exact h.alive_of_ref hme (by simp [refs])
    · exact tinv_setT (by simp) (by simp) hm
    · jcreep
    · intro i ti x v _ _ _ _; simp [protect]
    · apply hscs _ rfl
      intro st' low hs; cases seen <;> simp [scanInfo] at hs; obtain ⟨rfl, rfl⟩ := hs; simp
  | some cp =>
    have hca : s.alive cp := h.prev_alive hm hme rfl hra hpr
    have hcr := (h.prevS right cp hra hpr).1
    simp only [jLoop]
    refine inv_jlocal h hme ⟨rfl, rfl, fun _ => by simp [wtl], by simp [stl], ?_, rfl, ?_, ?_, ?_, ?_⟩
    · intro n hn; simp [refs] at hn
      rcases hn with rfl | rfl | rfl
      all_goals first | exact hca | exact h.alive_of_ref hme (by simp [refs])
    · apply tinv_setT (by simp) (by simp)
      refine ⟨hd, rfl, fun r hr => by have := hrr r hr; omega, by simp, fun _ => ⟨rfl, hpr⟩, by simp⟩
    · jcreep
    · exact winJ_of h hme hm rfl (fun _ _ _ _ _ _ _ _ _ _ hp => hp)
    · apply hscs _ rfl
      intro st' low hs; cases seen <;> simp [scanInfo] at hs; obtain ⟨rfl, rfl⟩ := hs; simp

theorem step_jE {s : State} {me c : Nat} {k : JK} {st r0 cu right : Nat} {must rdF : Option Nat}
    {seen : Bool} (h : Inv s) (hme : s.threads[me]? = some (.jE k st r0 cu right must rdF seen)) :
    Inv (tstep s me (.jE k st r0 cu right must rdF seen) c) := by
  have hcu : s.alive cu := h.alive_of_ref hme (by simp [refs])
  have hra : s.alive right := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme
  obtain ⟨hd, hrp, hmust, hnm⟩ := hl
  have hm := hd.1
  have hcr := (h.prevS right cu hra hrp).1
  have hd' : delOK s me st r0 cu := ⟨hd.1, hd.2.1, by have := hd.2.2.1; omega, hd.2.2.2⟩
  simp only [tstep, hcu, ite_true]
  have hscs : ∀ t', (∀ st' low, scanInfo t' = some (st', low) → st' = st ∧ low = 0 ∧ seen = false) →
      ∀ st' low, scanInfo t' = some (st', low) → ∀ i ti, i ≠ me → s.threads[i]? = some ti →
      ∀ n ∈ stl ti, st' ≤ n ∨ n < low ∨ etgt ti = some n := by
    intro t' hs
    apply scJ_of h hme
    intro st' low hsc
    obtain ⟨rfl, rfl, rfl⟩ := hs st' low hsc
    exact ⟨0, rfl, fun n _ h1 h2 => absurd h2 (by omega)⟩
  cases hpr : (s.nodes cu).prev with
  | none =>
    simp only [jLoop]
    refine inv_jlocal h hme ⟨rfl, rfl, fun _ => Nat.le_refl _, rfl, ?_, rfl, ?_, ?_, ?_, ?_⟩
    · intro n hn; simp [refs] at hn; subst hn; exact h.alive_of_ref hme (by simp [refs])
    · exact tinv_setT (by simp) (by simp) hm
    · jcreep
    · intro i ti x v _ _ _ _; simp [protect]
    · apply hscs
      intro st' low hs; cases seen <;> simp [scanInfo] at hs; obtain ⟨rfl, rfl⟩ := hs; simp
  | some cp =>
    have hca : s.alive cp := h.prev_alive hm hme rfl hcu hpr
    obtain ⟨hcpc, hgap, _⟩ := h.prevS cu cp hcu hpr
    cases must with
    | none =>
      simp only [jLoop]
      refine inv_jlocal h hme ⟨rfl, rfl, fun _ => by simp [wtl], by simp [stl], ?_, rfl, ?_, ?_, ?_, ?_⟩
      · intro n hn; simp [refs] at hn
        rcases hn with rfl | rfl | rfl
        all_goals first | exact hca | exact h.alive_of_ref hme (by simp [refs])
      · apply tinv_setT (by simp) (by simp)
        refine ⟨hd', rfl, fun r hr => by have := hnm rfl r hr; omega, by simp,
          fun _ => ⟨rfl, hpr⟩, by simp⟩
      · jcreep
      · exact winJ_of h hme hm rfl (fun _ _ _ _ _ _ _ _ _ _ hp => hp)
      · apply hscs
        intro st' low hs; cases seen <;> simp [scanInfo] at hs; obtain ⟨rfl, rfl⟩ := hs; simp
    | some mm =>
      obtain ⟨hrdF, hmA, hmc⟩ := hmust mm rfl
      simp only [jLoop]
      split
      · rename_i hcm; subst hcm
        refine inv_jlocal h hme ⟨rfl, rfl, fun _ => by simp [wtl], by simp [stl], ?_, rfl, ?_, ?_, ?_, ?_⟩
        · intro n hn; simp [refs] at hn
          rcases hn with rfl | rfl | rfl
          all_goals first | exact hca | exact h.alive_of_ref hme (by simp [refs])
        · apply tinv_setT (by simp) (by simp)
          refine ⟨hd', hpr, fun _ hh => by simp at hh, fun _ r hr => ?_⟩
          rw [hrdF] at hr; simp at hr; omega
        · jcreep
        · exact winJ_of h hme hm rfl (fun _ _ _ _ _ _ _ _ _ _ hp => hp)
        · apply hscs
          intro st' low hs; cases seen <;> simp [scanInfo] at hs; obtain ⟨rfl, rfl⟩ := hs; simp
      · rename_i hcm
        refine inv_jlocal h hme ⟨rfl, rfl, fun _ => by simp [wtl], by simp [stl], ?_, rfl, ?_, ?_, ?_, ?_⟩
        · intro n hn; simp [refs] at hn
          rcases hn with rfl | rfl | rfl
          all_goals first | exact hca | exact h.alive_of_ref hme (by simp [refs])
        · apply tinv_setT (by simp) (by simp)
          refine ⟨hd', hpr, ?_, fun hh => by simp at hh⟩
          intro m' hh; simp at hh; subst m'
          refine ⟨hrdF, hmA, ?_⟩
          by_cases h1 : mm < cp
          · exact h1
          · rcases Nat.lt_or_ge cp mm with h2 | h2
            · exact absurd hmA (hgap mm h2 hmc)
            · exact absurd (by omega : cp = mm) hcm
        · jcreep
        · exact winJ_of h hme hm rfl (fun _ _ _ _ _ _ _ _ _ _ hp => hp)
        · apply hscs
          intro st' low hs; cases seen <;> simp [scanInfo] at hs; obtain ⟨rfl, rfl⟩ := hs; simp

/-- The heart of the reclamation argument: when the janitor decides to free `z`, nobody
else can hold or be about to take a reference to `z`. -/
theorem Inv.jx4_ok {s : State} (h : Inv s) {me : Nat} {k : JK} {st r0 cu right : Nat}
    {must rdF : Option Nat} {seen : Bool} {z cnt : Nat}
    (hme : s.threads[me]? = some (.jX2 k st r0 cu right must rdF seen (some z) cnt))
    (hw1 : ¬ (s.nodes z).wcnt > 1) :
    (s.nodes z).wcnt ≤ 1 ∧ grp (s.nodes z).strong = 0 ∧
      ∀ (j : Nat) (u : TS), j ≠ me → s.threads[j]? = some u →
        z ∉ wtl u ∧ z ∉ stl u ∧ ∀ x, win u ≠ some (x, z) := by
  have hz : s.alive z := h.alive_of_ref hme (by simp [refs])
  have hra : s.alive right := h.alive_of_ref hme (by simp [refs])
  obtain ⟨hd, hmust, hrdF, hxz, h0, hpos⟩ := h.loc me _ hme
  have hzc := hxz z rfl
  have hw := h.weakC z hz
  have hm := hd.1
  -- the weak count of `z` is fully accounted for by the janitor
  have hacc : link s z + (wtl (.jX2 k st r0 cu right must rdF seen (some z) cnt)).count z ≥ 1 := by
    rcases Nat.eq_zero_or_pos cnt with c0 | c0
    · obtain ⟨hx, hrp⟩ := h0 c0; simp at hx; subst hx
      have := link_one hra hrp; omega
    · have : z ∈ wtl (.jX2 k st r0 cu right must rdF seen (some z) cnt) := by simp [wtl, c0]
      have := count_pos_of_mem this; omega
  have hzst : z < st := by
    have hrs := hd.2.2.1
    rcases Nat.eq_zero_or_pos cnt with c0 | c0
    · obtain ⟨hx, hrp⟩ := h0 c0
      have := (h.prevS right cu hra hrp).1; omega
    · have := (hpos c0).2.2.1; omega
  refine ⟨by omega, ?_, ?_⟩
  · have := tsum_ge wtl s.threads me _ z hme; rw [← wsum_eq] at this; omega
  · intro j u hj hu
    refine ⟨fun hzu => ?_, fun hzu => ?_, fun x hwu => ?_⟩
    · have := tsum_ge2 wtl s.threads j me u _ z hu hme hj; rw [← wsum_eq] at this
      have := count_pos_of_mem hzu; omega
    · have hg : grp (s.nodes z).strong = 0 := by
        have := tsum_ge wtl s.threads me _ z hme; rw [← wsum_eq] at this; omega
      cases hs : (s.nodes z).strong with
      | none => exact ((h.dropped z hz hs).1 u (List.mem_of_getElem? hu)).1 hzu
      | some kk =>
        cases kk with
        | zero =>
          have := h.strongC z 0 hz hs
          have := tsum_ge stl s.threads j u z hu; rw [← ssum_eq] at this
          have := count_pos_of_mem hzu; omega
        | succ kk => rw [hs] at hg; simp [grp] at hg
    · have hp := h.winP me _ j u x z hm hme hu hwu hzst
      obtain ⟨r, hr, hrz⟩ := hp
      have := hrdF r hr; omega

theorem step_jX2 {s : State} {me c : Nat} {k : JK} {st r0 cu right : Nat} {must rdF : Option Nat}
    {seen : Bool} {x : Option Nat} {cnt : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.jX2 k st r0 cu right must rdF seen x cnt)) :
    Inv (tstep s me (.jX2 k st r0 cu right must rdF seen x cnt) c) := by
  have hra : s.alive right := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme
  obtain ⟨hd, hmust, hrdF, hxz, h0, hpos⟩ := hl
  have hm := hd.1
  have hscs : ∀ t', (∀ st' low, scanInfo t' = some (st', low) → st' = st ∧ low = 0 ∧ seen = false) →
      ∀ st' low, scanInfo t' = some (st', low) → ∀ i ti, i ≠ me → s.threads[i]? = some ti →
      ∀ n ∈ stl ti, st' ≤ n ∨ n < low ∨ etgt ti = some n := by
    intro t' hs
    apply scJ_of h hme
    intro st' low hsc
    obtain ⟨rfl, rfl, rfl⟩ := hs st' low hsc
    exact ⟨0, rfl, fun n _ h1 h2 => absurd h2 (by omega)⟩
  simp only [tstep]
  cases x with
  | none =>
    simp only
    split
    · rename_i hc
      refine inv_jlocal h hme ⟨rfl, rfl, fun _ => by simp [wtl, hc], by simp [stl], ?_,
        by simp [excRight, hc], ?_, ?_, ?_, ?_⟩
      · intro n hn; simp [refs] at hn
        rcases hn with rfl | rfl <;> exact h.alive_of_ref hme (by simp [refs])
      · apply tinv_setT (by simp) (by simp)
        exact ⟨hd, hpos hc, by simp⟩
      · jcreep
      · exact winJ_of h hme hm rfl (fun _ _ _ _ _ _ _ _ _ _ hp => hp)
      · apply hscs
        intro st' low hs; cases seen <;> simp [scanInfo] at hs; obtain ⟨rfl, rfl⟩ := hs; simp
    · rename_i hc
      have := (h0 (by omega)).1; cases this
  | some z =>
    have hz : s.alive z := h.alive_of_ref hme (by simp [refs])
    simp only [hz, ite_true]
    split
    · rename_i hw
      split
      · rename_i hc
        refine inv_jlocal h hme ⟨rfl, rfl, fun _ => by simp [wtl, hc], by simp [stl], ?_,
          by simp [excRight, hc], ?_, ?_, ?_, ?_⟩
        · intro n hn; simp [refs] at hn
          rcases hn with rfl | rfl | rfl
          all_goals first | exact hz | exact h.alive_of_ref hme (by simp [refs])
        · apply tinv_setT (by simp) (by simp)
          refine ⟨hd, hpos hc, ?_⟩
          intro r z' hr hz'; simp at hz'; subst hz'
          have := hrdF r hr; have := hxz z rfl; omega
        · jcreep
        · exact winJ_of h hme hm rfl (fun _ _ _ _ _ _ _ _ _ _ hp => hp)
        · apply hscs
          intro st' low hs; cases seen <;> simp [scanInfo] at hs; obtain ⟨rfl, rfl⟩ := hs; simp
      · rename_i hc
        have hc0 : cnt = 0 := by omega
        obtain ⟨hx, hrp⟩ := h0 hc0
        simp at hx; subst hx
        refine inv_jlocal h hme ⟨rfl, rfl, fun _ => by simp [wtl, hc0], by simp [stl], ?_,
          by simp [excRight, hc0], ?_, ?_, ?_, ?_⟩
        · intro n hn; simp [refs] at hn
          rcases hn with rfl | rfl | rfl
          all_goals first | exact hz | exact h.alive_of_ref hme (by simp [refs])
        · apply tinv_setT (by simp) (by simp)
          refine ⟨hd, hrp, fun mm hh => (by rw [hmust] at hh; cases hh), fun _ r hr => ?_⟩
          have := hrdF r hr; omega
        · jcreep
        · exact winJ_of h hme hm rfl (fun _ _ _ _ _ _ _ _ _ _ hp => hp)
        · apply hscs
          intro st' low hs; cases seen <;> simp [scanInfo] at hs; obtain ⟨rfl, rfl⟩ := hs; simp
    · rename_i hw
      obtain ⟨hw1, hg0, hex⟩ := h.jx4_ok hme hw
      refine inv_jlocal h hme ⟨rfl, rfl, fun _ => by simp only [wtl]; split <;> simp, by simp [stl],
        ?_, rfl, ?_, ?_, ?_, ?_⟩
      · intro n hn; simp [refs] at hn
        rcases hn with rfl | rfl | rfl
        all_goals first | exact hz | exact h.alive_of_ref hme (by simp [refs])
      · refine ⟨hd, hmust, hrdF, hxz z rfl, fun hc => ?_, fun hc => hpos hc, hw1, hg0, ?_⟩
        · obtain ⟨hx, hrp⟩ := h0 hc; simp at hx; exact ⟨hx, hrp⟩
        · intro j u hj hu
          simp only [setT_threads, getElem?_set_ne hj] at hu
          exact hex j u hj hu
      · jcreep
      · exact winJ_of h hme hm rfl (fun _ _ _ _ _ _ _ _ _ _ hp => hp)
      · apply hscs
        intro st' low hs; cases seen <;> simp [scanInfo] at hs; obtain ⟨rfl, rfl⟩ := hs; simp

end Reclamation
