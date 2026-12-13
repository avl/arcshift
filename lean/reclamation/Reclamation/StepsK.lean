import Reclamation.StepsJ

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

/-! Janitor lock acquisition and release. -/

namespace Reclamation
open State

theorem scT_of {s : State} {me : Nat} {t t' : TS} (h : Inv s) (hme : s.threads[me]? = some t)
    (hsub : ∀ n ∈ stl t', n ∈ stl t) (he : etgt t = none) (he' : etgt t' = none) :
    ∀ j tj st low, j ≠ me → s.threads[j]? = some tj → scanInfo tj = some (st, low) →
      ∀ n ∈ stl t', st ≤ n ∨ n < low ∨ etgt t' = some n := by
  intro j tj st low _ htj hsc n hn
  rcases h.scan j tj st low me t htj hsc hme n (hsub n hn) with h1 | h1 | h1
  · exact Or.inl h1
  · exact Or.inr (Or.inl h1)
  · rw [he] at h1; cases h1

/-- With no live node below `st`, every strong reference is at or above `st`. -/
theorem Inv.scan_from_bottom {s : State} (h : Inv s) {st : Nat} (hst : s.alive st)
    (hp : (s.nodes st).prev = none) :
    ∀ (i : Nat) (ti : TS), s.threads[i]? = some ti → ∀ n ∈ stl ti, st ≤ n := by
  intro i ti hti n hn
  have hna := h.alive_of_ref hti (stl_sub_refs _ _ hn)
  by_cases hl : n < st
  · exact absurd hna (h.prevN st n hst hp hl)
  · omega

theorem step_jAcq {s : State} {me c : Nat} {k : JK} {st : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.jAcq k st)) :
    Inv (tstep s me (.jAcq k st) c) := by
  have hst : s.alive st := h.alive_of_ref hme (by simp [refs])
  have hmeJ := h.not_mutex_of_not_J hme rfl
  simp only [tstep, hst, ite_true]
  split
  · cases k <;> (by_cases hc1 : c = 1) <;> simp only [retJan, hc1, decide_true, decide_false] <;>
      refine inv_simple h hme ?_ <;> constructor <;> sauto
  · rename_i hc
    split
    · rename_i hpn
      cases k
      · by_cases hc2 : c = 2 <;> simp only [retJan, hc2, decide_true, decide_false] <;>
          refine inv_simple h hme ?_ <;> constructor <;> sauto
      · by_cases hc2 : c = 2 <;> simp only [retJan, hc2, decide_true, decide_false]
        · refine inv_simple h hme ?_; constructor <;> sauto
        · refine inv_local h hme ⟨?hW, ?hS, ?hA, ?hsN, ?hcN, ?hsE, ?hR, rfl,
            fun hm => absurd hm hmeJ, ?hL, hO_local h hme ?hc1 ?hc2 ?hc3, fun hm => absurd hm hmeJ,
            ?hWinT, ?hScJ, ?hScT, ?hScS⟩
          case hScJ =>
            intro st' low hsc i ti _ hti n hn
            simp [scanInfo] at hsc; obtain ⟨h1, h2⟩ := hsc
            rw [← h1]; exact Or.inl (h.scan_from_bottom hst hpn i ti hti n hn)
          case hScT => exact scT_of h hme (by simp [stl]) rfl rfl
          all_goals sauto
    · rename_i r0 hp
      have hmn : s.mutex = none := by
        cases hmm : s.mutex <;> simp_all
      obtain ⟨hr0, hgap, hr0a⟩ := h.prevS st r0 hst hp
      have hra : s.alive r0 := by
        rcases hr0a with h1 | ⟨j, tj, hj, _⟩
        · exact h1
        · rw [hmn] at hj; cases hj
      refine inv_mutex h hme ⟨Or.inl ⟨hmn, rfl, rfl⟩, fun _ => Nat.le_refl _, fun _ => Nat.le_refl _,
        fun _ => Nat.le_refl _, fun _ hn => hn, fun _ _ _ hc => by simp [ctgt] at hc, fun hh => hh,
        ?_, ?_, ?_, ?_, ?_, rfl, ?_, ?_, ?_, ?_⟩
      · intro n hn; simp [refs] at hn
        rcases hn with rfl | rfl <;> assumption
      · exact ⟨⟨rfl, hp, Nat.le_refl _, hr0⟩, fun q _ h1 h2 => absurd h2 (by omega),
          fun r hr => by cases hr⟩
      · intro z hz; rcases hz with hz | hz | ⟨x, hz⟩
        · exact Or.inl hz
        · exact Or.inr (Or.inl hz)
        · simp [win] at hz
      · intro x hx; cases hx
      · intro hx; cases hx
      · intro _ i ti x v _ hti hw hv
        obtain ⟨hxv, hva, _⟩ := h.win_facts hti hw
        simp only [protect, jstart] at hv ⊢
        left
        by_cases h1 : v ≤ r0
        · omega
        · exact absurd hva (hgap v (by omega) hv)
      · intro st' low hsc i ti _ hti n hn
        simp [scanInfo] at hsc; obtain ⟨h1, h2⟩ := hsc
        rw [← h1, ← h2]
        have hna := h.alive_of_ref hti (stl_sub_refs _ _ hn)
        by_cases h1 : n < st
        · right; left
          by_cases h2 : n ≤ r0
          · omega
          · exact absurd hna (hgap n (by omega) h1)
        · left; omega
      · exact scT_of h hme (fun n hn => hn) rfl rfl
      · intro st' low hsc n hn; exact Or.inl (J_stl_scan rfl hsc n hn)

theorem step_jEnd {s : State} {me c : Nat} {k : JK} {st : Nat} {seen : Bool} (h : Inv s)
    (hme : s.threads[me]? = some (.jEnd k st seen)) :
    Inv (tstep s me (.jEnd k st seen) c) := by
  have hst : s.alive st := h.alive_of_ref hme (by simp [refs])
  have hm : s.mutex = some me := h.loc me _ hme
  simp only [tstep]
  have key : ∀ t', isJ t' = false → (∀ n, (wtl t').count n ≤ (wtl (.jEnd k st seen)).count n) →
      (∀ n, (stl t').count n ≤ (stl (.jEnd k st seen)).count n) → atl t' = [] →
      (∀ n ∈ stl t', n ∈ stl (.jEnd k st seen)) → ctgt t' = none → etgt t' = none →
      (stl (.jEnd k st seen) = [] → stl t' = []) → (∀ n ∈ refs t', n = st) →
      TInv ({ s with mutex := none }.setT me t') me t' →
      (∀ z, (z ∈ wtl t' ∨ z ∈ stl t' ∨ ∃ x, win t' = some (x, z)) →
        z ∈ wtl (.jEnd k st seen) ∨ z ∈ stl (.jEnd k st seen) ∨ ∃ x, win (.jEnd k st seen) = some (x, z)) →
      (∀ x, t' ≠ .dW7 x) → win t' = none →
      (∀ st' low, scanInfo t' = some (st', low) → st' = st ∧ low = 0 ∧ seen = false) →
      Inv ({ s with mutex := none }.setT me t') := by
    intro t' hJ' hW hS hA hsN hc he hsE hR hL hcr h7 hwn hsc
    refine inv_mutex h hme ⟨Or.inr ⟨hm, rfl, hJ', rfl⟩, hW, hS, fun n => (by rw [hA]; exact Nat.zero_le _),
      hsN, fun _ _ _ hh => (by rw [hc] at hh; cases hh), hsE, ?_, hL, hcr, h7, (by simp), hwn,
      fun hh => (by cases hh), ?_, scT_of h hme hsN rfl he, ?_⟩
    · intro n hn; rw [hR n hn]; exact hst
    · intro st' low hs i ti hne hti n hn
      obtain ⟨h1, h2, h3⟩ := hsc st' low hs
      rw [h1, h2]; subst h3
      exact h.scan me _ st 0 i ti hme rfl hti n hn
    · intro st' low hs n hn
      obtain ⟨h1, h2, h3⟩ := hsc st' low hs
      rw [h1]; subst h3
      exact Or.inl (J_stl_scan rfl rfl n (hsN n hn))
  have hsc0 : ∀ st' low, scanInfo (.jEnd k st seen) = some (st', low) → True := fun _ _ _ => trivial
  cases k
  · by_cases hc1 : c = 1
    · simp only [retJan, hc1, decide_true]
      refine key _ rfl (fun n => by simp [wtl, jW, primW, adv1]) (fun n => by simp [stl, jS, primS])
        rfl (fun n hn => by simpa [stl, jS, primS] using hn) rfl rfl (fun hh => by simp [stl, jS] at hh)
        (fun n hn => by simp [refs] at hn; omega) (by simp [TInv]) ?_ (by simp) rfl
        (fun _ _ hh => by simp [scanInfo] at hh)
      intro z hz; rcases hz with hz | hz | ⟨x, hz⟩
      · simp [wtl, primW, adv1] at hz
      · exact Or.inr (Or.inl (by simpa [stl, jS, primS] using hz))
      · simp [win] at hz
    · simp only [retJan, hc1, decide_false]
      refine key _ rfl (fun n => by simp [wtl, jW]) (fun n => by simp [stl, jS])
        rfl (fun n hn => by simpa [stl, jS] using hn) rfl rfl (fun hh => by simp [stl, jS] at hh)
        (fun n hn => by simpa [refs] using hn) (by simp [TInv]) ?_ (by simp) rfl
        (fun _ _ hh => by simp [scanInfo] at hh)
      intro z hz; rcases hz with hz | hz | ⟨x, hz⟩
      · simp [wtl] at hz
      · exact Or.inr (Or.inl (by simpa [stl, jS] using hz))
      · simp [win] at hz
  · by_cases hc1 : c = 1
    · simp only [retJan, hc1, decide_true]
      refine key _ rfl (fun n => by simp [wtl, jW, primW, adv1]) (fun n => by simp [stl, jS, primS])
        rfl (fun n hn => by simpa [stl, jS, primS] using hn) rfl rfl (fun hh => by simp [stl, primS])
        (fun n hn => by simp [refs] at hn; omega) (by simp [TInv]) ?_ (by simp) rfl
        (fun _ _ hh => by simp [scanInfo] at hh)
      intro z hz; rcases hz with hz | hz | ⟨x, hz⟩
      · exact Or.inl (by simpa [wtl, jW, primW, adv1] using hz)
      · simp [stl, primS] at hz
      · simp [win] at hz
    · simp only [retJan, hc1, decide_false]
      refine key _ rfl (fun n => by simp [wtl, jW]) (fun n => by simp [stl, jS])
        rfl (fun n hn => by simp [stl] at hn) rfl rfl (fun hh => by simp [stl])
        (fun n hn => by simpa [refs] using hn) (by simp [TInv]) ?_ (by simp) rfl ?_
      · intro z hz; rcases hz with hz | hz | ⟨x, hz⟩
        · exact Or.inl (by simpa [wtl, jW] using hz)
        · simp [stl] at hz
        · simp [win] at hz
      · intro st' low hs
        cases seen <;> simp [statusOf, scanInfo] at hs
        obtain ⟨h1, h2⟩ := hs; exact ⟨h1.symm, h2.symm, rfl⟩

end Reclamation
