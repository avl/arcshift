import Reclamation.Mutex

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

namespace Reclamation
open State

theorem J_stl_scan {t : TS} (hJ : isJ t = true) {st low : Nat}
    (hs : scanInfo t = some (st, low)) : ∀ n ∈ stl t, st ≤ n := by
  cases t <;> simp [isJ] at hJ <;> unfold scanInfo at hs <;> split at hs <;>
    simp_all <;> (obtain ⟨rfl, -⟩ := hs) <;> intro n hn <;> (rename_i k _; cases k) <;>
    simp_all [stl, jS]

theorem J_atl {t : TS} (hJ : isJ t = true) : atl t = [] := by
  cases t <;> simp_all [isJ, atl]

theorem J_ctgt {t : TS} (hJ : isJ t = true) : ctgt t = none := by
  cases t <;> simp_all [isJ, ctgt]

theorem J_etgt {t : TS} (hJ : isJ t = true) : etgt t = none := by
  cases t <;> simp_all [isJ, etgt]

/-- Janitor steps that change no node. -/
structure JLocalHyps (s : State) (me : Nat) (t t' : TS) : Prop where
  hJ  : isJ t = true
  hJ' : isJ t' = true
  hW  : ∀ n, (wtl t').count n ≤ (wtl t).count n
  hSeq : stl t' = stl t
  hR  : ∀ n ∈ refs t', s.alive n
  hE  : excRight t' = excRight t
  hL  : TInv (s.setT me t') me t'
  hcreep : ∀ z, (z ∈ wtl t' ∨ z ∈ stl t' ∨ ∃ x, win t' = some (x, z)) →
        z ∈ wtl t ∨ z ∈ stl t ∨ ∃ x, win t = some (x, z)
  hWinJ : ∀ i ti x v, i ≠ me → s.threads[i]? = some ti →
            win ti = some (x, v) → v < jstart t' → protect t' x v
  hScJ : ∀ st low, scanInfo t' = some (st, low) → ∀ i ti, i ≠ me → s.threads[i]? = some ti →
           ∀ n ∈ stl ti, st ≤ n ∨ n < low ∨ etgt ti = some n

theorem inv_jlocal {s : State} {me : Nat} {t t' : TS}
    (h : Inv s) (hme : s.threads[me]? = some t) (L : JLocalHyps s me t t') :
    Inv (s.setT me t') := by
  refine inv_local h hme ⟨L.hW, ?_, ?_, ?_, ?_, ?_, L.hR, by rw [L.hJ, L.hJ'], fun _ => L.hE, L.hL,
    hO_local h hme L.hcreep ?_ ?_, fun _ => L.hWinJ, ?_, L.hScJ, ?_, ?_⟩
  · intro n; rw [L.hSeq]; exact Nat.le_refl _
  · intro n; rw [J_atl L.hJ, J_atl L.hJ']; exact Nat.le_refl _
  · intro n hn; rwa [L.hSeq] at hn
  · intro n _ _ hc; rw [J_ctgt L.hJ'] at hc; cases hc
  · intro he; rw [L.hSeq]; exact he
  · intro x hx; have := L.hJ'; rw [hx] at this; simp [isJ] at this
  · intro hx; have := L.hJ; rw [hx] at this; simp [isJ] at this
  · intro j tj x v _ _ _ hw; rw [isJ_win L.hJ'] at hw; cases hw
  · intro j tj st low _ htj hsc n hn
    rw [L.hSeq] at hn
    rcases h.scan j tj st low me t htj hsc hme n hn with h1 | h1 | h1
    · exact Or.inl h1
    · exact Or.inr (Or.inl h1)
    · rw [J_etgt L.hJ] at h1; cases h1
  · intro st low hsc n hn; exact Or.inl (J_stl_scan L.hJ' hsc n hn)

/-- Old window protection transfers when the new janitor state protects at least as much. -/
theorem winJ_of {s : State} {me : Nat} {t t' : TS} (h : Inv s) (hme : s.threads[me]? = some t)
    (hm : s.mutex = some me) (hst : jstart t' = jstart t)
    (hp : ∀ i ti x v, i ≠ me → s.threads[i]? = some ti → win ti = some (x, v) → s.alive x →
       (atl ti).count x > 0 → v < jstart t → protect t x v → protect t' x v) :
    ∀ i ti x v, i ≠ me → s.threads[i]? = some ti →
      win ti = some (x, v) → v < jstart t' → protect t' x v := by
  intro i ti x v hne hti hw hv
  rw [hst] at hv
  have hx : s.alive x := by
    cases ti <;> simp [win] at hw
    obtain ⟨rfl, rfl⟩ := hw
    exact h.alive_of_ref hti (by simp [refs])
  have ha : (atl ti).count x > 0 := by
    cases ti <;> simp [win] at hw
    obtain ⟨rfl, rfl⟩ := hw
    simp [atl]
  exact hp i ti x v hne hti hw hx ha hv (h.winP me t i ti x v hm hme hti hw hv)

/-- The scan claim of an unchanged scan transfers. -/
theorem scJ_of {s : State} {me : Nat} {t t' : TS} (h : Inv s) (hme : s.threads[me]? = some t)
    (hsame : ∀ st low, scanInfo t' = some (st, low) → ∃ low', scanInfo t = some (st, low') ∧
      ∀ n, s.alive n → low ≤ n → n < low' → (s.nodes n).strong = some 0 ∨ (s.nodes n).strong = none ∨ st ≤ n) :
    ∀ st low, scanInfo t' = some (st, low) → ∀ i ti, i ≠ me → s.threads[i]? = some ti →
      ∀ n ∈ stl ti, st ≤ n ∨ n < low ∨ etgt ti = some n := by
  intro st low hsc i ti hne hti n hn
  obtain ⟨low', hsc', hgap⟩ := hsame st low hsc
  rcases h.scan me t st low' i ti hme hsc' hti n hn with h1 | h1 | h1
  · exact Or.inl h1
  · by_cases hl : n < low
    · exact Or.inr (Or.inl hl)
    · have hna : s.alive n := h.alive_of_ref hti (stl_sub_refs _ _ hn)
      rcases hgap n hna (by omega) (by omega) with h2 | h2 | h2
      · have := h.strongC n 0 hna h2
        have := tsum_ge stl s.threads i ti n hti; rw [← ssum_eq] at this
        have := count_pos_of_mem hn; omega
      · exact absurd hn ((h.dropped n hna h2).1 ti (List.mem_of_getElem? hti)).1
      · exact Or.inl h2
  · exact Or.inr (Or.inr h1)

end Reclamation

namespace Reclamation
open State

theorem tinv_setT {s : State} {me i : Nat} {x t : TS}
    (h4 : ∀ k st r0 cur right must rdF seen z cnt, t ≠ .jX4 k st r0 cur right must rdF seen z cnt)
    (h7 : ∀ y, t ≠ .dW7 y) (h : TInv s i t) : TInv (s.setT me x) i t :=
  tinv_frame (s := s) (s' := s.setT me x) (fun _ => rfl) (fun _ => rfl) (fun _ => rfl) rfl
    (fun k st r0 cur right must rdF seen z cnt he => absurd he (h4 k st r0 cur right must rdF seen z cnt))
    (fun _ _ _ _ _ _ _ hh => hh) (fun y he => absurd he (h7 y)) h

end Reclamation
