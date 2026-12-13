import Reclamation.Helpers

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

namespace Reclamation
open State

structure CounterOK (f : Node → Node) : Prop where
  al : ∀ x, (f x).alive = x.alive
  nx : ∀ x, (f x).next = x.next
  pv : ∀ x, (f x).prev = x.prev
  hp : ∀ x, (f x).hp = x.hp
  st : ∀ x, (f x).strong = none → x.strong = none

theorem CounterOK.incW : CounterOK Node.incW := ⟨fun _ => rfl, fun _ => rfl, fun _ => rfl, fun _ => rfl, fun _ h => h⟩
theorem CounterOK.decW : CounterOK Node.decW := ⟨fun _ => rfl, fun _ => rfl, fun _ => rfl, fun _ => rfl, fun _ h => h⟩
theorem CounterOK.incA : CounterOK Node.incA := ⟨fun _ => rfl, fun _ => rfl, fun _ => rfl, fun _ => rfl, fun _ h => h⟩
theorem CounterOK.decA : CounterOK Node.decA := ⟨fun _ => rfl, fun _ => rfl, fun _ => rfl, fun _ => rfl, fun _ h => h⟩
theorem CounterOK.setS (k : Nat) : CounterOK (·.setS (some k)) :=
  ⟨fun _ => rfl, fun _ => rfl, fun _ => rfl, fun _ => rfl, fun _ h => by simp [Node.setS] at h⟩
theorem CounterOK.setHn : CounterOK (fun x => { x with hn := true }) :=
  ⟨fun _ => rfl, fun _ => rfl, fun _ => rfl, fun _ => rfl, fun _ h => h⟩

/-- Steps of a non-janitor thread that only change counters of one node `n0` it owns. -/
structure CounterHyps (s : State) (me n0 : Nat) (f : Node → Node) (t t' : TS) : Prop where
  hown : n0 ∈ wtl t ∨ n0 ∈ stl t ∨ ∃ x, win t = some (x, n0)
  hW'  : ∀ n, n ≠ n0 → (wtl t').count n ≤ (wtl t).count n
  hS'  : ∀ n, n ≠ n0 → (stl t').count n ≤ (stl t).count n
  hA'  : ∀ n, n ≠ n0 → (atl t').count n ≤ (atl t).count n
  hW0  : link s n0 + grp (f (s.nodes n0)).strong + wsum s.threads n0 + (wtl t').count n0 ≤
           (f (s.nodes n0)).wcnt + (wtl t).count n0
  hS0  : ∀ k, (f (s.nodes n0)).strong = some k →
           ssum s.threads n0 + (stl t').count n0 ≤ k + (stl t).count n0
  hA0  : asum s.threads n0 + (atl t').count n0 ≤ (f (s.nodes n0)).adv + (atl t).count n0
  hsN  : ∀ n, n ∈ stl t' → n ∈ stl t ∨ (n = n0 ∧ (f (s.nodes n0)).strong ≠ none)
  hcN  : ∀ n, ctgt t' = some n → ctgt t = some n
  hsE  : stl t = [] → stl t' = []
  hR   : ∀ n ∈ refs t', s.alive n
  hJ   : isJ t = false
  hJ'  : isJ t' = false
  hL   : TInv ((s.modN n0 f).setT me t') me t'
  hcreep : ∀ z, (z ∈ wtl t' ∨ z ∈ stl t' ∨ ∃ x, win t' = some (x, z)) →
        z ∈ wtl t ∨ z ∈ stl t ∨ ∃ x, win t = some (x, z)
  hno7 : True
  hnd  : t ≠ .done
  hwn  : win t' = none
  hsn  : scanInfo t' = none
  hScT0 : ∀ n ∈ stl t', etgt t' = some n ∨ (n ∈ stl t ∧ etgt t ≠ some n)

structure CounterOK' (f : Node → Node) : Prop where
  al : ∀ x, (f x).alive = x.alive
  nx : ∀ x, (f x).next = x.next
  pv : ∀ x, (f x).prev = x.prev
  hp : ∀ x, (f x).hp = x.hp

theorem inv_counterG {s : State} {me n0 : Nat} {t t' : TS} {f : Node → Node} (hf : CounterOK' f)
    (h : Inv s) (hme : s.threads[me]? = some t) (C : CounterHyps s me n0 f t t')
    (hDrop : (f (s.nodes n0)).strong = none → (s.nodes n0).strong = none ∨
      ((∀ u ∈ s.threads.set me t', n0 ∉ stl u ∧ ctgt u ≠ some n0) ∧
       ((s.nodes n0).next = none → ∀ u ∈ s.threads.set me t', stl u = []))) :
    Inv ((s.modN n0 f).setT me t') := by
  have hnd : ∀ n, n ≠ n0 → ((s.modN n0 f).setT me t').nodes n = s.nodes n := by
    intro n hn; simp [hn]
  have hn0 : ((s.modN n0 f).setT me t').nodes n0 = f (s.nodes n0) := by simp
  have hal : ∀ n, (((s.modN n0 f).setT me t').nodes n).alive = (s.nodes n).alive := by
    intro n; by_cases hn : n = n0
    · subst hn; rw [hn0, hf.al]
    · rw [hnd n hn]
  have hnx : ∀ n, (((s.modN n0 f).setT me t').nodes n).next = (s.nodes n).next := by
    intro n; by_cases hn : n = n0
    · subst hn; rw [hn0, hf.nx]
    · rw [hnd n hn]
  have hpv : ∀ n, (((s.modN n0 f).setT me t').nodes n).prev = (s.nodes n).prev := by
    intro n; by_cases hn : n = n0
    · subst hn; rw [hn0, hf.pv]
    · rw [hnd n hn]
  have hhp : ∀ n, (((s.modN n0 f).setT me t').nodes n).hp = (s.nodes n).hp := by
    intro n; by_cases hn : n = n0
    · subst hn; rw [hn0, hf.hp]
    · rw [hnd n hn]
  have hT : ((s.modN n0 f).setT me t').threads = s.threads.set me t' := by simp
  have hmeJ : s.mutex ≠ some me := by
    intro hm; obtain ⟨tj, htj, hJ⟩ := h.mutexI me hm
    rw [hme] at htj; cases htj; rw [C.hJ] at hJ; cases hJ
  refine inv_frame_step h hme ⟨by simp [h.noErr], by simp, by simp, hT, hal, hnx, hpv, ?_, ?_, ?_,
    ?_, ?_, C.hR, by rw [C.hJ, C.hJ'], fun hm => absurd hm hmeJ, C.hL, ?_,
    fun hm => absurd hm hmeJ, ?_, ?_, ?_, ?_⟩
  · intro n m _ hp hh _; rw [hhp] at hp; rw [hp] at hh; cases hh
  · intro n hn
    by_cases e : n = n0
    · subst e; rw [hn0]; exact C.hW0
    · rw [hnd n e]; have := h.weakC n hn; have := C.hW' n e; omega
  · intro n k hn hk
    by_cases e : n = n0
    · subst e; rw [hn0] at hk; exact C.hS0 k hk
    · rw [hnd n e] at hk; have := h.strongC n k hn hk; have := C.hS' n e; omega
  · intro n hn
    by_cases e : n = n0
    · subst e; rw [hn0]; exact C.hA0
    · rw [hnd n e]; have := h.advC n hn; have := C.hA' n e; omega
  · intro n hn hd
    by_cases e : n = n0 ∧ (s.nodes n0).strong ≠ none
    · obtain ⟨rfl, hne⟩ := e
      rw [hn0] at hd
      rcases hDrop hd with h0 | hD
      · exact absurd h0 hne
      · rw [hT]; exact hD
    have hd0 : (s.nodes n).strong = none := by
      by_cases e2 : n = n0
      · subst e2
        by_cases hh : (s.nodes n).strong = none
        · exact hh
        · exact absurd ⟨rfl, hh⟩ e
      · rw [hnd n e2] at hd; exact hd
    obtain ⟨h1, h2⟩ := h.dropped n hn hd0
    have ht := h1 t (List.mem_of_getElem? hme)
    refine ⟨?_, ?_⟩
    · intro u hu; rw [hT] at hu
      rcases mem_set_cases hu with hu | hu
      · exact h1 u hu
      · subst hu
        refine ⟨fun hc => ?_, fun hc => ?_⟩
        · rcases C.hsN n hc with hc | hc
          · exact ht.1 hc
          · obtain ⟨rfl, hc⟩ := hc; rw [hn0] at hd; exact hc hd
        · exact ht.2 (C.hcN n hc)
    · intro hnx0 u hu; rw [hT] at hu
      rcases mem_set_cases hu with hu | hu
      · exact h2 hnx0 u hu
      · subst hu; exact C.hsE (h2 hnx0 t (List.mem_of_getElem? hme))
  · exact hO_default' h hme hT (by simp) hal hnx hpv hhp
      (by intro n hc
          by_cases e : n = n0
          · subst e; exact C.hown
          · rw [hnd n e] at hc; simp at hc)
      C.hcreep C.hnd
  · intro j tj x v _ _ _ hw; rw [C.hwn] at hw; cases hw
  · intro st low hsc; rw [C.hsn] at hsc; cases hsc
  · intro j tj st low hjne htj hsc n hn
    rcases C.hScT0 n hn with he | ⟨hn', he⟩
    · exact Or.inr (Or.inr he)
    · rcases h.scan j tj st low me t htj hsc hme n hn' with h1 | h1 | h1
      · exact Or.inl h1
      · exact Or.inr (Or.inl h1)
      · exact absurd h1 he
  · intro st low hsc; rw [C.hsn] at hsc; cases hsc

theorem inv_counter {s : State} {me n0 : Nat} {t t' : TS} {f : Node → Node} (hf : CounterOK f)
    (h : Inv s) (hme : s.threads[me]? = some t) (C : CounterHyps s me n0 f t t') :
    Inv ((s.modN n0 f).setT me t') :=
  inv_counterG ⟨hf.al, hf.nx, hf.pv, hf.hp⟩ h hme C (fun hn => Or.inl (hf.st _ hn))

end Reclamation

namespace Reclamation
open State

structure LocalHyps (s : State) (me : Nat) (t t' : TS) : Prop where
  hW  : ∀ n, (wtl t').count n ≤ (wtl t).count n
  hS  : ∀ n, (stl t').count n ≤ (stl t).count n
  hA  : ∀ n, (atl t').count n ≤ (atl t).count n
  hsN : ∀ n, n ∈ stl t' → n ∈ stl t
  hcN : ∀ n, s.alive n → (s.nodes n).strong = none → ctgt t' = some n → ctgt t = some n
  hsE : stl t = [] → stl t' = []
  hR  : ∀ n ∈ refs t', s.alive n
  hJ  : isJ t' = isJ t
  hE  : s.mutex = some me → excRight t' = excRight t
  hL  : TInv (s.setT me t') me t'
  hO  : ∀ i ti, i ≠ me → s.threads[i]? = some ti → TInv s i ti → TInv (s.setT me t') i ti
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

theorem inv_local {s : State} {me : Nat} {t t' : TS}
    (h : Inv s) (hme : s.threads[me]? = some t) (L : LocalHyps s me t t') :
    Inv (s.setT me t') := by
  have hT : (s.setT me t').threads = s.threads.set me t' := by simp
  refine inv_frame_step h hme ⟨by simp [h.noErr], by simp, by simp, hT, fun _ => rfl,
    fun _ => rfl, fun _ => rfl, ?_, ?_, ?_, ?_, ?_, L.hR, L.hJ, L.hE, L.hL, L.hO, L.hWinJ, L.hWinT,
    L.hScJ, L.hScT, L.hScS⟩
  · intro n m _ hp hh _; simp at hp; rw [hp] at hh; cases hh
  · intro n hn; have := h.weakC n hn; have := L.hW n; simp; omega
  · intro n k hn hk; simp at hk; have := h.strongC n k hn hk; have := L.hS n; omega
  · intro n hn; have := h.advC n hn; have := L.hA n; simp; omega
  · intro n hn hd; simp at hd
    obtain ⟨h1, h2⟩ := h.dropped n hn hd
    have ht := h1 t (List.mem_of_getElem? hme)
    refine ⟨?_, ?_⟩
    · intro u hu; rw [hT] at hu
      rcases mem_set_cases hu with hu | hu
      · exact h1 u hu
      · subst hu
        exact ⟨fun hc => ht.1 (L.hsN n hc), fun hc => ht.2 (L.hcN n hn hd hc)⟩
    · intro hnx0 u hu; rw [hT] at hu
      rcases mem_set_cases hu with hu | hu
      · exact h2 hnx0 u hu
      · subst hu; exact L.hsE (h2 hnx0 t (List.mem_of_getElem? hme))

theorem hO_local {s : State} {me : Nat} {t t' : TS} (h : Inv s)
    (hme : s.threads[me]? = some t)
    (hcreep : ∀ z, (z ∈ wtl t' ∨ z ∈ stl t' ∨ ∃ x, win t' = some (x, z)) →
        z ∈ wtl t ∨ z ∈ stl t ∨ ∃ x, win t = some (x, z))
    (hno7 : ∀ x, t' ≠ .dW7 x) (hnd : t ≠ .done) :
    ∀ i ti, i ≠ me → s.threads[i]? = some ti → TInv s i ti → TInv (s.setT me t') i ti :=
  hO_default h hme (by simp) (by simp) (fun _ => rfl) (fun _ => rfl) (fun _ => rfl) (fun _ => rfl)
    (by intro n hc; simp at hc) hcreep hno7 hnd

theorem Inv.not_mutex_of_not_J {s : State} (h : Inv s) {me : Nat} {t : TS}
    (hme : s.threads[me]? = some t) (hJ : isJ t = false) : s.mutex ≠ some me := by
  intro hm; obtain ⟨tj, htj, hJ'⟩ := h.mutexI me hm
  rw [hme] at htj; cases htj; rw [hJ] at hJ'; cases hJ'

end Reclamation

namespace Reclamation
open State

/-- Local steps of a non-janitor, non-scanning thread. -/
structure SimpleHyps (s : State) (me : Nat) (t t' : TS) : Prop where
  hW  : ∀ n, (wtl t').count n ≤ (wtl t).count n
  hS  : ∀ n, (stl t').count n ≤ (stl t).count n
  hA  : ∀ n, (atl t').count n ≤ (atl t).count n
  hsN : ∀ n, n ∈ stl t' → n ∈ stl t
  hcN : ∀ n, s.alive n → (s.nodes n).strong = none → ctgt t' = some n → ctgt t = some n
  hsE : stl t = [] → stl t' = []
  hR  : ∀ n ∈ refs t', s.alive n
  hJ  : isJ t = false
  hJ' : isJ t' = false
  hL  : TInv (s.setT me t') me t'
  hcreep : ∀ z, (z ∈ wtl t' ∨ z ∈ stl t' ∨ ∃ x, win t' = some (x, z)) →
        z ∈ wtl t ∨ z ∈ stl t ∨ ∃ x, win t = some (x, z)
  hno7 : ∀ x, t' ≠ .dW7 x
  hnd  : t ≠ .done
  hwn  : win t' = none
  hsn  : scanInfo t' = none
  hScT0 : ∀ n ∈ stl t', etgt t' = some n ∨ (n ∈ stl t ∧ etgt t ≠ some n)

theorem inv_simple {s : State} {me : Nat} {t t' : TS}
    (h : Inv s) (hme : s.threads[me]? = some t) (C : SimpleHyps s me t t') :
    Inv (s.setT me t') := by
  have hmeJ := h.not_mutex_of_not_J hme C.hJ
  refine inv_local h hme ⟨C.hW, C.hS, C.hA, C.hsN, C.hcN, C.hsE, C.hR, by rw [C.hJ, C.hJ'],
    fun hm => absurd hm hmeJ, C.hL, hO_local h hme C.hcreep C.hno7 C.hnd,
    fun hm => absurd hm hmeJ, ?_, ?_, ?_, ?_⟩
  · intro j tj x v _ _ _ hw; rw [C.hwn] at hw; cases hw
  · intro st low hsc; rw [C.hsn] at hsc; cases hsc
  · intro j tj st low hjne htj hsc n hn
    rcases C.hScT0 n hn with he | ⟨hn', he⟩
    · exact Or.inr (Or.inr he)
    · rcases h.scan j tj st low me t htj hsc hme n hn' with h1 | h1 | h1
      · exact Or.inl h1
      · exact Or.inr (Or.inl h1)
      · exact absurd h1 he
  · intro st low hsc; rw [C.hsn] at hsc; cases hsc

theorem grp_some (x : Nat) : grp (some x) = if x = 0 then 0 else 1 := by
  cases x <;> simp [grp]
theorem grp_none : grp none = 0 := rfl

syntax "sauto" : tactic
macro_rules
  | `(tactic| sauto) => `(tactic| (
    all_goals (try intro n)
    all_goals (try simp only [wtl, stl, atl, refs, isJ, win, scanInfo, etgt, ctgt, excRight, TInv,
      Node.incA, Node.decA, Node.incW, Node.decW, Node.setS, List.mem_cons, List.not_mem_nil,
      or_false, ne_eq, reduceCtorEq, not_false_eq_true, List.count_nil, List.count_cons,
      modN_nodes, setT_nodes, ite_true, List.mem_append, retAdv, grp_some, grp_none] at *)
    all_goals (try simp only [primW, primS, adv1, jW, jS] at *)
    all_goals ((repeat' split) <;> (try simp_all [List.count_cons, List.count_append, List.count_nil, grp_some, grp_none]) <;>
      (try ((repeat' split) <;> omega)) <;>
      first
        | (intro hh; subst hh; assumption)
        | (intro hh; rcases hh with hh | hh <;> subst hh <;> assumption)
        | (intro hh; rcases hh with hh | hh | hh <;> subst hh <;> assumption)
        | (intro hh; rcases hh with hh | hh | hh | hh <;> subst hh <;> assumption)
        | skip)))

end Reclamation
