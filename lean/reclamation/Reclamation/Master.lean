import Reclamation.Frame

/-!
# The master lemma for steps that do not change the shape of the chain

Most steps only change the stepping thread's state and some counters of one node.
`inv_frame_step` reduces the preservation of `Inv` for such steps to obligations about
the stepping thread.
-/

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

namespace Reclamation
open State

structure FrameHyps (s s' : State) (me : Nat) (t t' : TS) : Prop where
  hErr : s'.err = false
  hId  : s'.nextId = s.nextId
  hM   : s'.mutex = s.mutex
  hT   : s'.threads = s.threads.set me t'
  hal  : ∀ n, (s'.nodes n).alive = (s.nodes n).alive
  hnx  : ∀ n, (s'.nodes n).next = (s.nodes n).next
  hpv  : ∀ n, (s'.nodes n).prev = (s.nodes n).prev
  hHP  : ∀ n m, s.alive n → (s'.nodes n).hp = false → (s.nodes n).hp = true → m < n →
           ¬ s.alive m
  hW   : ∀ n, s.alive n → link s n + grp (s'.nodes n).strong + wsum s.threads n +
           (wtl t').count n ≤ (s'.nodes n).wcnt + (wtl t).count n
  hS   : ∀ n k, s.alive n → (s'.nodes n).strong = some k →
           ssum s.threads n + (stl t').count n ≤ k + (stl t).count n
  hA   : ∀ n, s.alive n → asum s.threads n + (atl t').count n ≤ (s'.nodes n).adv + (atl t).count n
  hDr  : ∀ n, s.alive n → (s'.nodes n).strong = none →
           (∀ u ∈ s'.threads, n ∉ stl u ∧ ctgt u ≠ some n) ∧
           ((s.nodes n).next = none → ∀ u ∈ s'.threads, stl u = [])
  hR   : ∀ n ∈ refs t', s.alive n
  hJ   : isJ t' = isJ t
  hE   : s.mutex = some me → excRight t' = excRight t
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

theorem isJ_win {t : TS} (h : isJ t = true) : win t = none := by
  cases t <;> simp_all [isJ, win]

theorem inv_frame_step {s s' : State} {me : Nat} {t t' : TS}
    (h : Inv s) (hme : s.threads[me]? = some t) (F : FrameHyps s s' me t t') : Inv s' := by
  have hA' : ∀ n, s'.alive n ↔ s.alive n := by intro n; simp [State.alive, F.hal]
  have hlink : ∀ n, link s' n = link s n := link_congr F.hal F.hpv
  have hjexc : ∀ n, jexc s n → jexc s' n := by
    rintro n ⟨j, tj, hj, htj, hex⟩
    refine ⟨j, ?_, by rw [F.hM]; exact hj, ?_, ?_⟩
    · exact if j = me then t' else tj
    · rw [F.hT]
      by_cases hjm : j = me
      · subst hjm; simp [getElem?_set_self hme]
      · simp [getElem?_set_ne hjm, hjm, htj]
    · by_cases hjm : j = me
      · subst hjm; rw [htj] at hme; cases hme; simp [F.hE hj, hex]
      · simp [hjm, hex]
  constructor
  · exact F.hErr
  · intro n hn; rw [hA']; exact h.fresh n (by rw [← F.hId]; exact hn)
  · intro n q hn hq; rw [hA'] at hn ⊢; rw [F.hnx] at hq; exact h.nextR n q hn hq
  · intro n m hn hq hm; rw [hA'] at hn hm; rw [F.hnx] at hq; exact h.nextN n m hn hq hm
  · intro n p hn hp; rw [hA'] at hn; rw [F.hpv] at hp
    obtain ⟨h1, h2, h3⟩ := h.prevS n p hn hp
    refine ⟨h1, fun q a b => by rw [hA']; exact h2 q a b, ?_⟩
    rcases h3 with h3 | h3
    · exact Or.inl ((hA' p).2 h3)
    · exact Or.inr (hjexc n h3)
  · intro n m hn hp hm; rw [hA'] at hn ⊢; rw [F.hpv] at hp; exact h.prevN n m hn hp hm
  · intro n m hn hp hm; rw [hA'] at hn ⊢
    cases hh : (s.nodes n).hp
    · exact h.hpF n m hn hh hm
    · exact F.hHP n m hn hp hh hm
  · intro n hn; rw [hA'] at hn
    have := F.hW n hn
    have hs := tsum_set' wtl s.threads me t' t n hme
    rw [hlink, F.hT, wsum_eq]; rw [wsum_eq] at this; omega
  · intro n k hn hk; rw [hA'] at hn
    have := F.hS n k hn hk
    have hs := tsum_set' stl s.threads me t' t n hme
    rw [F.hT, ssum_eq]; rw [ssum_eq] at this; omega
  · intro n hn; rw [hA'] at hn
    have := F.hA n hn
    have hs := tsum_set' atl s.threads me t' t n hme
    rw [F.hT, asum_eq]; rw [asum_eq] at this; omega
  · intro n hn hd; rw [hA'] at hn; rw [F.hnx]; exact F.hDr n hn hd
  · intro u hu n hn; rw [hA']; rw [F.hT] at hu
    rcases mem_set_cases hu with hu | hu
    · exact h.refsA u hu n hn
    · subst hu; exact F.hR n hn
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
