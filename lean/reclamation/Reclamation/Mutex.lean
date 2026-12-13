import Reclamation.Counter

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

/-! Steps that take or release the janitor mutex (`jAcq` success, `jEnd`). -/

namespace Reclamation
open State

theorem tinv_mutex {s : State} {m : Option Nat} {i : Nat} {ti : TS} (hJ : isJ ti = false)
    (h : TInv s i ti) : TInv { s with mutex := m } i ti := by
  cases ti <;> simp [isJ] at hJ <;> exact h

structure MutexHyps (s : State) (me : Nat) (t t' : TS) (m' : Option Nat) : Prop where
  hcase : (s.mutex = none ∧ m' = some me ∧ isJ t' = true) ∨
          (s.mutex = some me ∧ m' = none ∧ isJ t' = false ∧ excRight t = none)
  hW  : ∀ n, (wtl t').count n ≤ (wtl t).count n
  hS  : ∀ n, (stl t').count n ≤ (stl t).count n
  hA  : ∀ n, (atl t').count n ≤ (atl t).count n
  hsN : ∀ n, n ∈ stl t' → n ∈ stl t
  hcN : ∀ n, s.alive n → (s.nodes n).strong = none → ctgt t' = some n → ctgt t = some n
  hsE : stl t = [] → stl t' = []
  hR  : ∀ n ∈ refs t', s.alive n
  hL  : TInv ({ s with mutex := m' }.setT me t') me t'
  hcreep : ∀ z, (z ∈ wtl t' ∨ z ∈ stl t' ∨ ∃ x, win t' = some (x, z)) →
        z ∈ wtl t ∨ z ∈ stl t ∨ ∃ x, win t = some (x, z)
  hno7 : ∀ x, t' ≠ .dW7 x
  hnd  : t ≠ .done
  hwn  : win t' = none
  hWinJ : m' = some me → ∀ i ti x v, i ≠ me → s.threads[i]? = some ti →
            win ti = some (x, v) → v < jstart t' → protect t' x v
  hScJ : ∀ st low, scanInfo t' = some (st, low) → ∀ i ti, i ≠ me → s.threads[i]? = some ti →
           ∀ n ∈ stl ti, st ≤ n ∨ n < low ∨ etgt ti = some n
  hScT : ∀ j tj st low, j ≠ me → s.threads[j]? = some tj → scanInfo tj = some (st, low) →
           ∀ n ∈ stl t', st ≤ n ∨ n < low ∨ etgt t' = some n
  hScS : ∀ st low, scanInfo t' = some (st, low) →
           ∀ n ∈ stl t', st ≤ n ∨ n < low ∨ etgt t' = some n

theorem inv_mutex {s : State} {me : Nat} {t t' : TS} {m' : Option Nat}
    (h : Inv s) (hme : s.threads[me]? = some t) (M : MutexHyps s me t t' m') :
    Inv ({ s with mutex := m' }.setT me t') := by
  have hT : ({ s with mutex := m' }.setT me t').threads = s.threads.set me t' := rfl
  have hnoexc : ∀ n, ¬ jexc s n := by
    rintro n ⟨j, tj, hj, htj, hex⟩
    rcases M.hcase with ⟨h0, _⟩ | ⟨h0, _, _, hx⟩
    · rw [h0] at hj; cases hj
    · rw [h0] at hj; cases hj; rw [hme] at htj; cases htj; rw [hx] at hex; cases hex
  have hoJ : ∀ i ti, i ≠ me → s.threads[i]? = some ti → isJ ti = false := by
    intro i ti hne hti
    cases hJ : isJ ti
    · rfl
    · have := h.mutexC i ti hti hJ
      rcases M.hcase with ⟨h0, _⟩ | ⟨h0, _⟩
      · rw [h0] at this; cases this
      · rw [h0] at this; cases this; exact absurd rfl hne
  have hlink : ∀ n, link ({ s with mutex := m' }.setT me t') n = link s n :=
    link_congr (fun _ => rfl) (fun _ => rfl)
  constructor
  · simp [h.noErr]
  · exact h.fresh
  · exact h.nextR
  · exact h.nextN
  · intro n p hn hp
    obtain ⟨h1, h2, h3⟩ := h.prevS n p hn hp
    rcases h3 with h3 | h3
    · exact ⟨h1, h2, Or.inl h3⟩
    · exact absurd h3 (hnoexc n)
  · exact h.prevN
  · exact h.hpF
  · intro n hn; have h0 := h.weakC n hn; have := M.hW n
    have hs := tsum_set' wtl s.threads me t' t n hme
    rw [hlink, hT, wsum_eq]; rw [wsum_eq] at h0
    show _ + grp (s.nodes n).strong + _ ≤ (s.nodes n).wcnt; omega
  · intro n k hn hk; have h0 := h.strongC n k hn hk; have := M.hS n
    have hs := tsum_set' stl s.threads me t' t n hme
    rw [hT, ssum_eq]; rw [ssum_eq] at h0; omega
  · intro n hn; have h0 := h.advC n hn; have := M.hA n
    have hs := tsum_set' atl s.threads me t' t n hme
    rw [hT, asum_eq]; rw [asum_eq] at h0
    show _ ≤ (s.nodes n).adv; omega
  · intro n hn hd
    obtain ⟨h1, h2⟩ := h.dropped n hn hd
    have ht := h1 t (List.mem_of_getElem? hme)
    refine ⟨?_, ?_⟩
    · intro u hu; rw [hT] at hu
      rcases mem_set_cases hu with hu | hu
      · exact h1 u hu
      · subst hu
        exact ⟨fun hc => ht.1 (M.hsN n hc), fun hc => ht.2 (M.hcN n hn hd hc)⟩
    · intro hnx0 u hu; rw [hT] at hu
      rcases mem_set_cases hu with hu | hu
      · exact h2 hnx0 u hu
      · subst hu; exact M.hsE (h2 hnx0 t (List.mem_of_getElem? hme))
  · intro u hu n hn; rw [hT] at hu
    rcases mem_set_cases hu with hu | hu
    · exact h.refsA u hu n hn
    · subst hu; exact M.hR n hn
  · intro j hj
    rcases M.hcase with ⟨_, h0, hJ'⟩ | ⟨_, h0, _⟩
    · change m' = some j at hj; rw [h0] at hj; cases hj
      exact ⟨t', getElem?_set_self hme, hJ'⟩
    · change m' = some j at hj; rw [h0] at hj; cases hj
  · intro j tj htj hJ; rw [hT] at htj
    rcases getElem?_set_eq hme htj with ⟨rfl, rfl⟩ | ⟨hjne, htj⟩
    · rcases M.hcase with ⟨_, h0, _⟩ | ⟨_, _, hJ', _⟩
      · exact h0
      · rw [hJ'] at hJ; cases hJ
    · rw [hoJ j tj hjne htj] at hJ; cases hJ
  · intro i ti hti; rw [hT] at hti
    rcases getElem?_set_eq hme hti with ⟨rfl, rfl⟩ | ⟨hne, hti⟩
    · exact M.hL
    · have h1 := hO_local h hme M.hcreep M.hno7 M.hnd i ti hne hti (h.loc i ti hti)
      exact tinv_mutex (m := m') (hoJ i ti hne hti) h1
  · intro j tj i ti x v hj htj hti hw hv
    change m' = some j at hj
    rw [hT] at htj hti
    rcases M.hcase with ⟨_, h0, _⟩ | ⟨_, h0, _⟩
    · rw [h0] at hj; cases hj
      rw [getElem?_set_self hme] at htj; cases htj
      rcases getElem?_set_eq hme hti with ⟨rfl, rfl⟩ | ⟨hine, hti⟩
      · rw [M.hwn] at hw; cases hw
      · exact M.hWinJ h0 i ti x v hine hti hw hv
    · rw [h0] at hj; cases hj
  · intro j tj st low i ti htj hsc hti n hn
    rw [hT] at htj hti
    rcases getElem?_set_eq hme htj with ⟨rfl, rfl⟩ | ⟨hjne, htj⟩
    · rcases getElem?_set_eq hme hti with ⟨rfl, rfl⟩ | ⟨hine, hti⟩
      · exact M.hScS st low hsc n hn
      · exact M.hScJ st low hsc i ti hine hti n hn
    · have htj2 := htj
      rcases getElem?_set_eq hme hti with ⟨hi1, hi2⟩ | ⟨hine, hti⟩
      · subst hi2; exact M.hScT j tj st low hjne htj2 hsc n hn
      · exact h.scan j tj st low i ti htj2 hsc hti n hn

end Reclamation
