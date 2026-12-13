import Reclamation.Grow

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

namespace Reclamation
open State

theorem getElem?_append1 {l : List TS} {x u : TS} {j : Nat} (h : (l ++ [x])[j]? = some u) :
    l[j]? = some u ∨ (j = l.length ∧ u = x) := by
  rcases Nat.lt_or_ge j l.length with hj | hj
  · left; rw [List.getElem?_append_left hj] at h; exact h
  · right; rw [List.getElem?_append_right hj] at h
    rcases Nat.lt_or_ge (j - l.length) 1 with h1 | h1
    · have : j - l.length = 0 := by omega
      rw [this] at h; simp at h; exact ⟨by omega, h.symm⟩
    · rw [List.getElem?_eq_none (by simp; omega)] at h; cases h

theorem getElem?_append1_old {l : List TS} {x u : TS} {j : Nat} (h : l[j]? = some u) :
    (l ++ [x])[j]? = some u := by
  have hj : j < l.length := by
    rcases Nat.lt_or_ge j l.length with hj | hj
    · exact hj
    · rw [List.getElem?_eq_none hj] at h; cases h
  rw [List.getElem?_append_left hj]; exact h

theorem step_clone {s : State} {me c hh : Nat} (h : Inv s) (hme : s.threads[me]? = some (.idle hh))
    (hc : 3 ≤ c) : Inv (tstep s me (.idle hh) c) := by
  have hx : s.alive hh := h.alive_of_ref hme (by simp [refs])
  simp only [tstep, hx, ite_true]
  obtain ⟨c', rfl⟩ : ∃ c', c = c' + 3 := ⟨c - 3, by omega⟩
  simp only
  cases hs : (s.nodes hh).strong with
  | none => exact absurd ((h.dropped hh hx hs).1 _ (List.mem_of_getElem? hme)).1 (by simp [stl])
  | some x =>
    simp only
    have hsx := h.strongC hh x hx hs
    have hst1 := tsum_ge stl s.threads me _ hh hme; rw [← ssum_eq] at hst1
    simp [stl] at hst1
    have hx1 : 1 ≤ x := by omega
    let s' : State := { s.modN hh (·.setS (some (x + 1))) with threads := s.threads ++ [.idle hh] }
    show Inv s'
    have fa : ∀ y : Node, (y.setS (some (x + 1))).alive = y.alive := fun _ => rfl
    have hal : ∀ n, s'.alive n ↔ s.alive n := by intro n; by_cases e : n = hh <;> simp [s', State.alive, e, Node.setS]
    have hsame : ∀ n, (s'.nodes n).next = (s.nodes n).next ∧ (s'.nodes n).prev = (s.nodes n).prev ∧
        (s'.nodes n).hp = (s.nodes n).hp ∧ (s'.nodes n).wcnt = (s.nodes n).wcnt ∧
        (s'.nodes n).adv = (s.nodes n).adv ∧ (s'.nodes n).alive = (s.nodes n).alive := by
      intro n; by_cases e : n = hh <;> simp [s', e, Node.setS]
    have hstr : ∀ n, n ≠ hh → (s'.nodes n).strong = (s.nodes n).strong := by
      intro n e; simp [s', e]
    have hstrh : (s'.nodes hh).strong = some (x + 1) := by simp [s', Node.setS]
    have hT : s'.threads = s.threads ++ [.idle hh] := rfl
    have hlink : ∀ n, link s' n = link s n :=
      link_congr (fun n => (hsame n).2.2.2.2.2) (fun n => (hsame n).2.1)
    have hjx : ∀ n, jexc s n → jexc s' n := by
      rintro n ⟨j, tj, hj, htj, hex⟩
      exact ⟨j, tj, hj, by rw [hT]; exact getElem?_append1_old htj, hex⟩
    constructor
    · exact h.noErr
    · intro n hn ha; rw [hal] at ha; exact h.fresh n hn ha
    · intro n q hn hq; rw [hal] at hn ⊢; rw [(hsame n).1] at hq; exact h.nextR n q hn hq
    · intro n m hn hq hm; rw [hal] at hn hm; rw [(hsame n).1] at hq; exact h.nextN n m hn hq hm
    · intro n p hn hp; rw [hal] at hn; rw [(hsame n).2.1] at hp
      obtain ⟨a, g, hal'⟩ := h.prevS n p hn hp
      refine ⟨a, fun q h1 h2 hq => g q h1 h2 ((hal q).1 hq), ?_⟩
      rcases hal' with hal' | hal'
      · exact Or.inl ((hal p).2 hal')
      · exact Or.inr (hjx n hal')
    · intro n m hn hp hm hh'; rw [hal] at hn hh'; rw [(hsame n).2.1] at hp; exact h.prevN n m hn hp hm hh'
    · intro n m hn hp hm hh'; rw [hal] at hn hh'; rw [(hsame n).2.2.1] at hp; exact h.hpF n m hn hp hm hh'
    · intro n hn; rw [hal] at hn
      have hw := h.weakC n hn
      rw [hlink, (hsame n).2.2.2.1, hT, wsum_eq, tsum_append]; rw [wsum_eq] at hw
      by_cases e : n = hh
      · subst e; rw [hstrh]; rw [hs] at hw
        have : grp (some x) = 1 := by obtain ⟨y, rfl⟩ : ∃ y, x = y + 1 := ⟨x - 1, by omega⟩; rfl
        rw [this] at hw; simp [wtl, grp]; omega
      · rw [hstr n e]; simp [wtl]; omega
    · intro n k hn hk; rw [hal] at hn
      rw [hT, ssum_eq, tsum_append]
      by_cases e : n = hh
      · subst e; rw [hstrh] at hk; simp at hk; subst hk
        have := hsx; rw [ssum_eq] at this; simp [stl]; omega
      · rw [hstr n e] at hk; have := h.strongC n k hn hk; rw [ssum_eq] at this
        simp [stl, Ne.symm e]; omega
    · intro n hn; rw [hal] at hn; rw [(hsame n).2.2.2.2.1, hT, asum_eq, tsum_append]
      have := h.advC n hn; rw [asum_eq] at this; simp [atl]; omega
    · intro n hn hd; rw [hal] at hn
      have e : n ≠ hh := by intro e; subst e; rw [hstrh] at hd; cases hd
      rw [hstr n e] at hd
      obtain ⟨h1, h2⟩ := h.dropped n hn hd
      rw [hT, (hsame n).1]
      refine ⟨fun u hu => ?_, fun hnx u hu => ?_⟩
      · rcases List.mem_append.1 hu with hu | hu
        · exact h1 u hu
        · simp at hu; subst hu; simp [stl, ctgt]; exact e
      · have := h2 hnx _ (List.mem_of_getElem? hme); simp [stl] at this
    · intro u hu n hn; rw [hT] at hu; rw [hal]
      rcases List.mem_append.1 hu with hu | hu
      · exact h.refsA u hu n hn
      · simp at hu; subst hu; simp [refs] at hn; subst hn; exact hx
    · intro j hj
      obtain ⟨tj, htj, hJ⟩ := h.mutexI j hj
      exact ⟨tj, by rw [hT]; exact getElem?_append1_old htj, hJ⟩
    · intro j tj htj hJ; rw [hT] at htj
      rcases getElem?_append1 htj with htj | ⟨_, rfl⟩
      · exact h.mutexC j tj htj hJ
      · simp [isJ] at hJ
    · intro i ti hti; rw [hT] at hti
      rcases getElem?_append1 hti with hti | ⟨_, rfl⟩
      · have hinv := h.loc i ti hti
        have hne : i ≠ me ∨ ti = .idle hh := by
          by_cases e : i = me
          · subst e; rw [hme] at hti; simp at hti; exact Or.inr hti.symm
          · exact Or.inl e
        apply tinv_frame (s := s) (s' := s') (fun n => (hsame n).2.2.2.2.2) (fun n => (hsame n).1)
          (fun n => (hsame n).2.1) rfl _ _ _ hinv
        · intro k st r0 cur right must rdF seen z cnt hti' hw hg hex
          subst hti'
          have hzh : z ≠ hh := by
            have := hex me _ (by rcases hne with hne | hne; exact Ne.symm hne; cases hne) hme
            simpa [stl] using this.2.1
          refine ⟨by rw [(hsame z).2.2.2.1]; exact hw, by rw [hstr z hzh]; exact hg, ?_⟩
          intro j u hj hu; rw [hT] at hu
          rcases getElem?_append1 hu with hu | ⟨_, rfl⟩
          · exact hex j u hj hu
          · simp [wtl, stl, win]; exact hzh
        · intro k st r0 right rdF seen _ hh'; rw [(hsame right).2.2.1]; exact hh'
        · intro y hti' _ _; subst hti'
          rcases hne with hne | hne
          · have := h.dw7_alone hti hme (Ne.symm hne); simp [refs] at this
          · cases hne
      · trivial
    · intro j tj i ti x' v hj htj hti hw hv; rw [hT] at htj hti
      rcases getElem?_append1 htj with htj | ⟨_, rfl⟩
      · rcases getElem?_append1 hti with hti | ⟨_, rfl⟩
        · exact h.winP j tj i ti x' v hj htj hti hw hv
        · simp [win] at hw
      · obtain ⟨tj', htj', hJ⟩ := h.mutexI j hj
        rw [List.getElem?_eq_none (by omega)] at htj'; cases htj'
    · intro j tj st low i ti htj hsc hti n hn; rw [hT] at htj hti
      rcases getElem?_append1 htj with htj | ⟨_, rfl⟩
      · rcases getElem?_append1 hti with hti | ⟨_, rfl⟩
        · exact h.scan j tj st low i ti htj hsc hti n hn
        · exact h.scan j tj st low me _ htj hsc hme n hn
      · simp [scanInfo] at hsc

end Reclamation
