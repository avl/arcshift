import Reclamation.StepsE

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

/-! A master theorem for steps that change the node structure. -/

namespace Reclamation
open State

structure GenHyps (s s' : State) (me : Nat) (t t' : TS) : Prop where
  hErr : s'.err = false
  hM   : s'.mutex = s.mutex
  hT   : s'.threads = s.threads.set me t'
  fresh : ∀ n, s'.nextId ≤ n → ¬ s'.alive n
  nextR : ∀ n q, s'.alive n → (s'.nodes n).next = some q → n < q ∧ s'.alive q
  nextN : ∀ n m, s'.alive n → (s'.nodes n).next = none → s'.alive m → m ≤ n
  prevS : ∀ n p, s'.alive n → (s'.nodes n).prev = some p →
            p < n ∧ (∀ q, p < q → q < n → ¬ s'.alive q) ∧ (s'.alive p ∨ jexc s' n)
  prevN : ∀ n m, s'.alive n → (s'.nodes n).prev = none → m < n → ¬ s'.alive m
  hpF   : ∀ n m, s'.alive n → (s'.nodes n).hp = false → m < n → ¬ s'.alive m
  hW   : ∀ n, s'.alive n → link s' n + grp (s'.nodes n).strong + wsum s.threads n +
           (wtl t').count n ≤ (s'.nodes n).wcnt + (wtl t).count n
  hS   : ∀ n k, s'.alive n → (s'.nodes n).strong = some k →
           ssum s.threads n + (stl t').count n ≤ k + (stl t).count n
  hA   : ∀ n, s'.alive n → asum s.threads n + (atl t').count n ≤ (s'.nodes n).adv + (atl t).count n
  hDr  : ∀ n, s'.alive n → (s'.nodes n).strong = none →
           (∀ u ∈ s'.threads, n ∉ stl u ∧ ctgt u ≠ some n) ∧
           ((s'.nodes n).next = none → ∀ u ∈ s'.threads, stl u = [])
  hR   : ∀ n ∈ refs t', s'.alive n
  hRo  : ∀ i u, i ≠ me → s.threads[i]? = some u → ∀ n ∈ refs u, s'.alive n
  hJ   : isJ t' = isJ t
  hL   : TInv s' me t'
  hO   : ∀ i ti, i ≠ me → s.threads[i]? = some ti → TInv s i ti → TInv s' i ti
  hWinJ : s.mutex = some me → ∀ i ti x v, i ≠ me → s.threads[i]? = some ti →
            win ti = some (x, v) → v < jstart t' → protect t' x v
  hWinT : ∀ j tj x v, j ≠ me → s.mutex = some j → s.threads[j]? = some tj →
            win t' = some (x, v) → v < jstart tj → protect tj x v
  hScJ : ∀ st low, scanInfo t' = some (st, low) → ∀ i ti, i ≠ me → s.threads[i]? = some ti →
           ∀ n ∈ stl ti, st ≤ n ∨ n < low ∨ etgt ti = some n
  hScT : ∀ j tj st low, j ≠ me → s.threads[j]? = some tj → scanInfo tj = some (st, low) →
           ∀ n ∈ stl t', st ≤ n ∨ n < low ∨ etgt t' = some n
  hScS : ∀ st low, scanInfo t' = some (st, low) →
           ∀ n ∈ stl t', st ≤ n ∨ n < low ∨ etgt t' = some n

theorem inv_gen {s s' : State} {me : Nat} {t t' : TS}
    (h : Inv s) (hme : s.threads[me]? = some t) (F : GenHyps s s' me t t') : Inv s' := by
  constructor
  · exact F.hErr
  · exact F.fresh
  · exact F.nextR
  · exact F.nextN
  · exact F.prevS
  · exact F.prevN
  · exact F.hpF
  · intro n hn
    have := F.hW n hn
    have hs := tsum_set' wtl s.threads me t' t n hme
    rw [F.hT, wsum_eq]; rw [wsum_eq] at this; omega
  · intro n k hn hk
    have := F.hS n k hn hk
    have hs := tsum_set' stl s.threads me t' t n hme
    rw [F.hT, ssum_eq]; rw [ssum_eq] at this; omega
  · intro n hn
    have := F.hA n hn
    have hs := tsum_set' atl s.threads me t' t n hme
    rw [F.hT, asum_eq]; rw [asum_eq] at this; omega
  · exact F.hDr
  · intro u hu n hn; rw [F.hT] at hu
    obtain ⟨i, hi⟩ := List.mem_iff_getElem?.1 hu
    rcases getElem?_set_eq hme hi with ⟨rfl, rfl⟩ | ⟨hne, hi⟩
    · exact F.hR n hn
    · exact F.hRo i u hne hi n hn
  · intro j hj; rw [F.hM] at hj
    obtain ⟨tj, htj, hJ⟩ := h.mutexI j hj
    by_cases hjm : j = me
    · subst hjm; rw [htj] at hme; cases hme
      exact ⟨t', by rw [F.hT]; exact getElem?_set_self htj, by rw [F.hJ]; exact hJ⟩
    · exact ⟨tj, by rw [F.hT, getElem?_set_ne hjm]; exact htj, hJ⟩
  · intro j tj htj hJ; rw [F.hM]; rw [F.hT] at htj
    rcases getElem?_set_eq hme htj with ⟨rfl, rfl⟩ | ⟨_, htj⟩
    · exact h.mutexC j t hme (by rw [← F.hJ]; exact hJ)
    · exact h.mutexC j tj htj hJ
  · intro i ti hti; rw [F.hT] at hti
    rcases getElem?_set_eq hme hti with ⟨rfl, rfl⟩ | ⟨hne, hti⟩
    · exact F.hL
    · exact F.hO i ti hne hti (h.loc i ti hti)
  · intro j tj i ti x v hj htj hti hw hv
    rw [F.hM] at hj; rw [F.hT] at htj hti
    rcases getElem?_set_eq hme htj with ⟨rfl, rfl⟩ | ⟨hjne, htj⟩
    · rcases getElem?_set_eq hme hti with ⟨rfl, rfl⟩ | ⟨hine, hti⟩
      · obtain ⟨tj', htj', hJ⟩ := h.mutexI _ hj
        rw [htj'] at hme; cases hme
        rw [← F.hJ] at hJ; rw [isJ_win hJ] at hw; cases hw
      · exact F.hWinJ hj i ti x v hine hti hw hv
    · have htj2 := htj
      rcases getElem?_set_eq hme hti with ⟨hi1, hi2⟩ | ⟨hine, hti⟩
      · subst hi2; exact F.hWinT j tj x v hjne hj htj2 hw hv
      · exact h.winP j tj i ti x v hj htj2 hti hw hv
  · intro j tj st low i ti htj hsc hti n hn
    rw [F.hT] at htj hti
    rcases getElem?_set_eq hme htj with ⟨rfl, rfl⟩ | ⟨hjne, htj⟩
    · rcases getElem?_set_eq hme hti with ⟨rfl, rfl⟩ | ⟨hine, hti⟩
      · exact F.hScS st low hsc n hn
      · exact F.hScJ st low hsc i ti hine hti n hn
    · have htj2 := htj
      rcases getElem?_set_eq hme hti with ⟨hi1, hi2⟩ | ⟨hine, hti⟩
      · subst hi2; exact F.hScT j tj st low hjne htj2 hsc n hn
      · exact h.scan j tj st low i ti htj2 hsc hti n hn

end Reclamation
