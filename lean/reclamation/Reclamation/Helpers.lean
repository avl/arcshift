import Reclamation.Master

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

namespace Reclamation
open State

/-- Every node a thread may dereference is justified by something it owns. -/
theorem refs_just (t : TS) (n : Nat) (h : n ∈ refs t) :
    n ∈ wtl t ∨ n ∈ stl t ∨ (∃ x, win t = some (x, n)) ∨ isJ t = true ∨ t = .dW7 n := by
  cases t <;> simp only [refs, List.mem_cons, List.mem_append, Option.mem_toList,
    List.not_mem_nil, or_false] at h <;>
    simp only [wtl, stl, win, isJ, primW, primS, adv1, jW, jS, List.mem_append, List.mem_cons,
      List.not_mem_nil, or_false, Option.some.injEq, Prod.mk.injEq, exists_eq_left,
      reduceCtorEq, TS.dW7.injEq, false_or, or_true, true_or]
  all_goals first
    | (rcases h with h | h | h <;> subst h <;> split <;> simp_all)
    | (rcases h with h | h <;> subst h <;> split <;> simp_all)
    | (subst h; split <;> simp_all)
    | simp_all
    | skip
  all_goals first | omega | exact Decidable.em _ | exact (Decidable.em _).symm

theorem wtl_sub_refs (t : TS) (n : Nat) (h : n ∈ wtl t) : n ∈ refs t := by
  cases t <;> simp only [wtl, primW, adv1, jW, List.mem_append, List.mem_cons, Option.mem_toList,
      List.not_mem_nil, or_false] at h <;>
    simp only [refs, List.mem_cons, List.mem_append, Option.mem_toList, List.not_mem_nil,
      or_false] <;> (try split at h) <;> (try split at h) <;> simp_all <;>
    first | omega | (rcases h with h | h <;> simp [h])

theorem stl_sub_refs (t : TS) (n : Nat) (h : n ∈ stl t) : n ∈ refs t := by
  cases t <;> simp only [stl, primS, jS, List.mem_append, List.mem_cons,
      List.not_mem_nil, or_false] at h <;>
    simp only [refs, List.mem_cons, List.mem_append, Option.mem_toList, List.not_mem_nil,
      or_false] <;> (try split at h) <;> simp_all

theorem atl_sub_refs (t : TS) (n : Nat) (h : n ∈ atl t) : n ∈ refs t := by
  cases t <;> simp_all [atl, refs]

theorem refs_nil {t : TS} (h : refs t = []) : t = .done := by
  cases t <;> simp_all [refs]

theorem Inv.alive_of_ref {s : State} (h : Inv s) {i : Nat} {t : TS} (hi : s.threads[i]? = some t)
    {n : Nat} (hn : n ∈ refs t) : s.alive n :=
  h.refsA t (List.mem_of_getElem? hi) n hn

theorem count_pos_of_mem {l : List Nat} {n : Nat} (h : n ∈ l) : 0 < l.count n :=
  List.count_pos_iff.2 h

theorem Inv.wsum_pos {s : State} (h : Inv s) {i : Nat} {t : TS} (hi : s.threads[i]? = some t)
    {n : Nat} (hn : n ∈ wtl t) : 0 < wsum s.threads n := by
  have := tsum_ge wtl s.threads i t n hi
  have := count_pos_of_mem hn
  rw [wsum_eq]; omega

theorem Inv.ssum_pos {s : State} (h : Inv s) {i : Nat} {t : TS} (hi : s.threads[i]? = some t)
    {n : Nat} (hn : n ∈ stl t) : 0 < ssum s.threads n := by
  have := tsum_ge stl s.threads i t n hi
  have := count_pos_of_mem hn
  rw [ssum_eq]; omega

/-- A node with a strong unit owned by somebody has a live strong count, hence owns a weak unit. -/
theorem Inv.grp_of_stl {s : State} (h : Inv s) {i : Nat} {t : TS} (hi : s.threads[i]? = some t)
    {n : Nat} (hn : n ∈ stl t) : grp (s.nodes n).strong = 1 ∧ ∃ k, (s.nodes n).strong = some (k+1) := by
  have hal := h.alive_of_ref hi (stl_sub_refs t n hn)
  have hp := h.ssum_pos hi hn
  cases hs : (s.nodes n).strong with
  | none =>
    exact absurd hn ((h.dropped n hal hs).1 t (List.mem_of_getElem? hi)).1
  | some k =>
    have := h.strongC n k hal hs
    cases k with
    | zero => omega
    | succ k => exact ⟨rfl, k, rfl⟩

theorem Inv.wcnt_pos_of_stl {s : State} (h : Inv s) {i : Nat} {t : TS} (hi : s.threads[i]? = some t)
    {n : Nat} (hn : n ∈ stl t) : 1 ≤ (s.nodes n).wcnt := by
  have hal := h.alive_of_ref hi (stl_sub_refs t n hn)
  have := h.weakC n hal
  have := (h.grp_of_stl hi hn).1
  omega

theorem Inv.wcnt_pos_of_wtl {s : State} (h : Inv s) {i : Nat} {t : TS} (hi : s.threads[i]? = some t)
    {n : Nat} (hn : n ∈ wtl t) : 1 ≤ (s.nodes n).wcnt := by
  have hal := h.alive_of_ref hi (wtl_sub_refs t n hn)
  have := h.weakC n hal
  have := h.wsum_pos hi hn
  omega

/-- The janitor's start node is owned (weakly or strongly) by the janitor thread. -/
theorem jstart_owned {t : TS} (hJ : isJ t = true) : jstart t ∈ wtl t ∨ jstart t ∈ stl t := by
  cases t <;> simp [isJ] at hJ <;> simp only [jstart, wtl, stl, jW, jS, List.mem_append] <;>
    split <;> simp

theorem jstart_mem_refs {t : TS} (hJ : isJ t = true) : jstart t ∈ refs t := by
  cases t <;> simp [isJ] at hJ <;> simp [jstart, refs]

/-- While some thread is about to free the last node, every other thread is finished. -/
theorem Inv.dw7_alone {s : State} (h : Inv s) {i j : Nat} {x : Nat} {u : TS}
    (hi : s.threads[i]? = some (.dW7 x)) (hj : s.threads[j]? = some u) (hne : j ≠ i) :
    refs u = [] := by
  have hl := h.loc i _ hi
  simp only [TInv] at hl
  obtain ⟨hw0, honly, huniq⟩ := hl
  cases hr : refs u with
  | nil => rfl
  | cons n rest =>
    exfalso
    have hn : n ∈ refs u := by rw [hr]; simp
    have hna := h.alive_of_ref hj hn
    have hnx := honly n hna
    subst hnx
    rcases refs_just u n hn with hw | hs | ⟨y, hy⟩ | hJ | h7
    · have := h.wcnt_pos_of_wtl hj hw; omega
    · have := h.wcnt_pos_of_stl hj hs; omega
    · obtain ⟨k, a, y', v', rfl⟩ : ∃ k a y' v', u = .aIncWeak k a y' v' := by
        cases u <;> simp [win] at hy ⊢
      simp [win] at hy; obtain ⟨rfl, rfl⟩ := hy
      have hl := h.loc j _ hj; simp only [TInv] at hl
      have hya : s.alive y' := h.alive_of_ref hj (by simp [refs])
      have := honly _ hya; omega
    · have hsa := h.alive_of_ref hj (jstart_mem_refs hJ)
      have := honly _ hsa
      rcases jstart_owned hJ with hw | hs
      · rw [this] at hw; have := h.wcnt_pos_of_wtl hj hw; omega
      · rw [this] at hs; have := h.wcnt_pos_of_stl hj hs; omega
    · subst h7; exact huniq j hne hj

theorem hO_gen {s s' : State} {me : Nat} {t t' : TS} (h : Inv s)
    (hme : s.threads[me]? = some t)
    (hT : s'.threads = s.threads.set me t') (hM : s'.mutex = s.mutex)
    (hal : ∀ n, (s'.nodes n).alive = (s.nodes n).alive)
    (hnx : ∀ n, (s'.nodes n).next = (s.nodes n).next)
    (hpv : ∀ n, (s'.nodes n).prev = (s.nodes n).prev)
    (hhp : ∀ n, (s'.nodes n).hp = (s.nodes n).hp)
    (hchg : ∀ n, ((s'.nodes n).wcnt ≠ (s.nodes n).wcnt ∨ (s'.nodes n).strong ≠ (s.nodes n).strong) →
        n ∈ wtl t ∨ n ∈ stl t ∨ ∃ x, win t = some (x, n))
    (hcreep : ∀ i k st r0 cur right must rdF seen z cnt, i ≠ me →
        s.threads[i]? = some (.jX4 k st r0 cur right must rdF seen z cnt) →
        TInv s i (.jX4 k st r0 cur right must rdF seen z cnt) →
        (z ∈ wtl t' ∨ z ∈ stl t' ∨ ∃ x, win t' = some (x, z)) →
        z ∈ wtl t ∨ z ∈ stl t ∨ ∃ x, win t = some (x, z))
    (hnd : t ≠ .done) :
    ∀ i ti, i ≠ me → s.threads[i]? = some ti → TInv s i ti → TInv s' i ti := by
  intro i ti hne hti hinv
  have hinv0 := hinv
  apply tinv_frame hal hnx hpv hM _ _ _ hinv
  · intro k st r0 cur right must rdF seen z cnt hti' hw hg hex
    subst hti'
    have hz := hex me t (Ne.symm hne) hme
    have hsame : (s'.nodes z).wcnt = (s.nodes z).wcnt ∧ (s'.nodes z).strong = (s.nodes z).strong := by
      by_cases e1 : (s'.nodes z).wcnt = (s.nodes z).wcnt
      · by_cases e2 : (s'.nodes z).strong = (s.nodes z).strong
        · exact ⟨e1, e2⟩
        · rcases hchg z (Or.inr e2) with h1 | h1 | ⟨x, h1⟩
          · exact absurd h1 hz.1
          · exact absurd h1 hz.2.1
          · exact absurd h1 (hz.2.2 x)
      · rcases hchg z (Or.inl e1) with h1 | h1 | ⟨x, h1⟩
        · exact absurd h1 hz.1
        · exact absurd h1 hz.2.1
        · exact absurd h1 (hz.2.2 x)
    refine ⟨by rw [hsame.1]; exact hw, by rw [hsame.2]; exact hg, ?_⟩
    intro j u hj hu
    rw [hT] at hu
    rcases getElem?_set_eq hme hu with ⟨rfl, rfl⟩ | ⟨hjne, hu⟩
    · refine ⟨fun hc => ?_, fun hc => ?_, fun x hc => ?_⟩
      · rcases hcreep i k st r0 cur right must rdF seen z cnt hne hti hinv0 (Or.inl hc) with h1 | h1 | ⟨y, h1⟩
        · exact hz.1 h1
        · exact hz.2.1 h1
        · exact hz.2.2 y h1
      · rcases hcreep i k st r0 cur right must rdF seen z cnt hne hti hinv0 (Or.inr (Or.inl hc)) with h1 | h1 | ⟨y, h1⟩
        · exact hz.1 h1
        · exact hz.2.1 h1
        · exact hz.2.2 y h1
      · rcases hcreep i k st r0 cur right must rdF seen z cnt hne hti hinv0 (Or.inr (Or.inr ⟨x, hc⟩)) with h1 | h1 | ⟨y, h1⟩
        · exact hz.1 h1
        · exact hz.2.1 h1
        · exact hz.2.2 y h1
    · exact hex j u hj hu
  · intro k st r0 right rdF seen _ hh; rw [hhp]; exact hh
  · intro x hti' _ _
    subst hti'
    have := h.dw7_alone hti hme (Ne.symm hne)
    exact absurd (refs_nil this) hnd

theorem hO_default {s s' : State} {me : Nat} {t t' : TS} (h : Inv s)
    (hme : s.threads[me]? = some t)
    (hT : s'.threads = s.threads.set me t') (hM : s'.mutex = s.mutex)
    (hal : ∀ n, (s'.nodes n).alive = (s.nodes n).alive)
    (hnx : ∀ n, (s'.nodes n).next = (s.nodes n).next)
    (hpv : ∀ n, (s'.nodes n).prev = (s.nodes n).prev)
    (hhp : ∀ n, (s'.nodes n).hp = (s.nodes n).hp)
    (hchg : ∀ n, ((s'.nodes n).wcnt ≠ (s.nodes n).wcnt ∨ (s'.nodes n).strong ≠ (s.nodes n).strong) →
        n ∈ wtl t ∨ n ∈ stl t ∨ ∃ x, win t = some (x, n))
    (hcreep : ∀ z, (z ∈ wtl t' ∨ z ∈ stl t' ∨ ∃ x, win t' = some (x, z)) →
        z ∈ wtl t ∨ z ∈ stl t ∨ ∃ x, win t = some (x, z))
    (hno7 : ∀ x, t' ≠ .dW7 x) (hnd : t ≠ .done) :
    ∀ i ti, i ≠ me → s.threads[i]? = some ti → TInv s i ti → TInv s' i ti :=
  hO_gen h hme hT hM hal hnx hpv hhp hchg (fun _ _ _ _ _ _ _ _ _ z _ _ _ _ => hcreep z) hnd

theorem hO_default' {s s' : State} {me : Nat} {t t' : TS} (h : Inv s)
    (hme : s.threads[me]? = some t)
    (hT : s'.threads = s.threads.set me t') (hM : s'.mutex = s.mutex)
    (hal : ∀ n, (s'.nodes n).alive = (s.nodes n).alive)
    (hnx : ∀ n, (s'.nodes n).next = (s.nodes n).next)
    (hpv : ∀ n, (s'.nodes n).prev = (s.nodes n).prev)
    (hhp : ∀ n, (s'.nodes n).hp = (s.nodes n).hp)
    (hchg : ∀ n, ((s'.nodes n).wcnt ≠ (s.nodes n).wcnt ∨ (s'.nodes n).strong ≠ (s.nodes n).strong) →
        n ∈ wtl t ∨ n ∈ stl t ∨ ∃ x, win t = some (x, n))
    (hcreep : ∀ z, (z ∈ wtl t' ∨ z ∈ stl t' ∨ ∃ x, win t' = some (x, z)) →
        z ∈ wtl t ∨ z ∈ stl t ∨ ∃ x, win t = some (x, z))
    (hnd : t ≠ .done) :
    ∀ i ti, i ≠ me → s.threads[i]? = some ti → TInv s i ti → TInv s' i ti :=
  hO_gen h hme hT hM hal hnx hpv hhp hchg (fun _ _ _ _ _ _ _ _ _ z _ _ _ _ => hcreep z) hnd

theorem inv_frame_setT {s X : State} {me : Nat} {t t' : TS} (h : Inv s)
    (hme : s.threads[me]? = some t) (F : FrameHyps s (X.setT me t') me t t') :
    Inv (X.setT me t') := inv_frame_step h hme F

end Reclamation
