import Reclamation.StepsK

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

/-! `drop_weak` steps. -/

namespace Reclamation
open State

theorem Inv.jexc_gap {s : State} (h : Inv s) {m : Nat} (hj : jexc s m) :
    ∃ (j : Nat) (tj : TS) (o : Option Nat), s.threads[j]? = some tj ∧ isJ tj = true ∧
      gapOK s m o ∧ ∀ z, o = some z → z ∈ wtl tj := by
  obtain ⟨j, tj, _, htj, hex⟩ := hj
  have hl := h.loc j tj htj
  cases tj <;> simp [excRight] at hex
  case jX2 k st r0 cur right must rdF seen x cnt =>
    obtain ⟨hc, rfl⟩ := hex
    exact ⟨j, _, x, htj, rfl, hl.2.2.2.2.2 hc, fun z hz => by simp [wtl, hc, hz]⟩
  case jX4 k st r0 cur right must rdF seen z cnt =>
    obtain ⟨hc, rfl⟩ := hex
    exact ⟨j, _, some z, htj, rfl, hl.2.2.2.2.2.1 hc, fun z' hz => by simp at hz; simp [wtl, hc, hz]⟩
  case jR1 k st r0 right rdF seen np =>
    subst hex
    exact ⟨j, _, np, htj, rfl, hl.2.1, fun z hz => by simp [wtl, hz]⟩
  case jR2 k st r0 right rdF seen np =>
    subst hex
    exact ⟨j, _, np, htj, rfl, hl.2.1, fun z hz => by simp [wtl, hz]⟩

/-- If a thread holds the only weak unit of `x` and `x` has no predecessor, `x` is the only
live node. -/
theorem Inv.only_node {s : State} (h : Inv s) {me : Nat} {t : TS} (hme : s.threads[me]? = some t)
    (hnJ : isJ t = false) {x : Nat} (hx : s.alive x) (hxw : x ∈ wtl t) (hw1 : (s.nodes x).wcnt = 1)
    (hhp : (s.nodes x).hp = false) : ∀ m, s.alive m → m = x := by
  have hw := h.weakC x hx
  have hws := tsum_ge wtl s.threads me t x hme; rw [← wsum_eq] at hws
  have hcx := count_pos_of_mem hxw
  have hle : ∀ m, s.alive m → m ≤ x := by
    intro m
    induction m using Nat.strongRecOn with
    | _ m ih =>
      intro hm
      by_cases hmx : m ≤ x
      · exact hmx
      · exfalso
        cases hp : (s.nodes m).prev with
        | none => exact h.prevN m x hm hp (by omega) hx
        | some p =>
          obtain ⟨hpm, hgap, hpa⟩ := h.prevS m p hm hp
          have hxp : x ≤ p := by
            by_cases hh : x ≤ p
            · exact hh
            · exact absurd hx (hgap x (by omega) (by omega))
          rcases Nat.eq_or_lt_of_le hxp with hxp | hxp
          · subst hxp
            have := link_one hm hp; omega
          · rcases hpa with hpa | hj
            · have := ih p hpm hpa; omega
            · obtain ⟨j, tj, o, htj, hJj, ⟨_, hgo⟩, hzo⟩ := h.jexc_gap hj
              cases o with
              | none => exact hgo x (by omega) hx
              | some z =>
                obtain ⟨hza, hzm, hzg⟩ := hgo
                have hxz : x ≤ z := by
                  by_cases hh : x ≤ z
                  · exact hh
                  · exact absurd hx (hzg x (by omega) (by omega))
                rcases Nat.eq_or_lt_of_le hxz with hxz | hxz
                · subst hxz
                  have hjm : j ≠ me := by
                    intro hjm; subst hjm; rw [hme] at htj; simp at htj; subst htj
                    rw [hnJ] at hJj; cases hJj
                  have := tsum_ge2 wtl s.threads j me tj t x htj hme hjm
                  rw [← wsum_eq] at this
                  have := count_pos_of_mem (hzo x rfl); omega
                · have := ih z hzm hza; omega
  intro m hm
  have := hle m hm
  rcases Nat.eq_or_lt_of_le this with h1 | h1
  · exact h1
  · exact absurd hm (h.hpF x m hx hhp h1)

/-- Local steps of non-janitor threads with no strong refs, whose scan (if any) is inherited. -/
structure DWHyps (s : State) (me : Nat) (t t' : TS) : Prop where
  hW  : ∀ n, (wtl t').count n ≤ (wtl t).count n
  hstl : stl t' = []
  hatl : atl t' = []
  hct : ctgt t' = none
  hR  : ∀ n ∈ refs t', s.alive n
  hJ  : isJ t = false
  hJ' : isJ t' = false
  hL  : TInv (s.setT me t') me t'
  hcreep : ∀ z, (z ∈ wtl t' ∨ z ∈ stl t' ∨ ∃ x, win t' = some (x, z)) →
        z ∈ wtl t ∨ z ∈ stl t ∨ ∃ x, win t = some (x, z)
  hnd  : t ≠ .done
  hwn  : win t' = none
  hsc  : ∀ st low, scanInfo t' = some (st, low) → scanInfo t = some (st, low)

theorem inv_dw {s : State} {me : Nat} {t t' : TS}
    (h : Inv s) (hme : s.threads[me]? = some t) (C : DWHyps s me t t') :
    Inv (s.setT me t') := by
  have hmeJ := h.not_mutex_of_not_J hme C.hJ
  refine inv_local h hme ⟨C.hW, ?_, ?_, ?_, ?_, ?_, C.hR, by rw [C.hJ, C.hJ'],
    fun hm => absurd hm hmeJ, C.hL,
    hO_default' h hme (by simp) (by simp) (fun _ => rfl) (fun _ => rfl) (fun _ => rfl) (fun _ => rfl)
      (by intro n hc; simp at hc) C.hcreep C.hnd,
    fun hm => absurd hm hmeJ, ?_, ?_, ?_, ?_⟩
  · intro n; rw [C.hstl]; exact Nat.zero_le _
  · intro n; rw [C.hatl]; exact Nat.zero_le _
  · intro n hn; rw [C.hstl] at hn; cases hn
  · intro n _ _ hc; rw [C.hct] at hc; cases hc
  · intro _; exact C.hstl
  · intro j tj x v _ _ _ hw; rw [C.hwn] at hw; cases hw
  · intro st low hsc i ti _ hti n hn
    exact h.scan me t st low i ti hme (C.hsc st low hsc) hti n hn
  · intro j tj st low _ _ _ n hn; rw [C.hstl] at hn; cases hn
  · intro st low _ n hn; rw [C.hstl] at hn; cases hn

theorem step_dW2 {s : State} {me c x : Nat} {st : Status} (h : Inv s)
    (hme : s.threads[me]? = some (.dW2 x st)) : Inv (tstep s me (.dW2 x st) c) := by
  have hx : s.alive x := h.alive_of_ref hme (by simp [refs])
  simp only [tstep, hx, ite_true]
  refine inv_dw h hme ⟨fun _ => Nat.le_refl _, rfl, rfl, rfl, ?_, rfl, rfl, trivial, ?_, by simp,
    rfl, ?_⟩
  · intro n hn; simp [refs] at hn; subst hn; exact hx
  · intro z hz; rcases hz with hz | hz | ⟨y, hz⟩
    · exact Or.inl hz
    · simp [stl] at hz
    · simp [win] at hz
  · intro a b hs; cases st <;> simp [scanInfo] at hs ⊢; exact hs

theorem step_dW3 {s : State} {me c x : Nat} {st : Status} {prior : WeakWord} (h : Inv s)
    (hme : s.threads[me]? = some (.dW3 x st prior)) : Inv (tstep s me (.dW3 x st prior) c) := by
  have hx : s.alive x := h.alive_of_ref hme (by simp [refs])
  simp only [tstep, hx, ite_true]
  split
  · refine inv_dw h hme ⟨fun _ => by simp [wtl, primW, adv1], by simp [stl, primS], rfl, rfl, ?_,
      rfl, rfl, by simp [TInv], ?_, by simp, rfl, fun _ _ hs => by simp [scanInfo] at hs⟩
    · intro n hn; simp [refs] at hn; subst hn; exact hx
    · intro z hz; rcases hz with hz | hz | ⟨y, hz⟩
      · exact Or.inl (by simpa [wtl, primW, adv1] using hz)
      · simp [stl, primS] at hz
      · simp [win] at hz
  · refine inv_dw h hme ⟨fun _ => Nat.le_refl _, rfl, rfl, rfl, ?_, rfl, rfl, trivial, ?_, by simp,
      rfl, ?_⟩
    · intro n hn; simp [refs] at hn; subst hn; exact hx
    · intro z hz; rcases hz with hz | hz | ⟨y, hz⟩
      · exact Or.inl hz
      · simp [stl] at hz
      · simp [win] at hz
    · intro a b hs; cases st <;> simp [scanInfo] at hs ⊢; exact hs

theorem step_dW4 {s : State} {me c x : Nat} {st : Status} {prior : WeakWord} (h : Inv s)
    (hme : s.threads[me]? = some (.dW4 x st prior)) : Inv (tstep s me (.dW4 x st prior) c) := by
  have hx : s.alive x := h.alive_of_ref hme (by simp [refs])
  simp only [tstep, hx, ite_true]
  split
  · rename_i hc
    obtain ⟨_, rfl⟩ := hc
    refine inv_dw h hme ⟨fun _ => Nat.le_refl _, rfl, rfl, rfl, ?_, rfl, rfl, trivial, ?_, by simp,
      rfl, ?_⟩
    · intro n hn; simp [refs] at hn; subst hn; exact hx
    · intro z hz; rcases hz with hz | hz | ⟨y, hz⟩
      · exact Or.inl hz
      · simp [stl] at hz
      · simp [win] at hz
    · intro a b hs; simp [scanInfo] at hs ⊢; exact hs
  · refine inv_dw h hme ⟨fun _ => Nat.le_refl _, rfl, rfl, rfl, ?_, rfl, rfl, trivial, ?_, by simp,
      rfl, fun _ _ hs => by simp [scanInfo] at hs⟩
    · intro n hn; simp [refs] at hn; subst hn; exact hx
    · intro z hz; rcases hz with hz | hz | ⟨y, hz⟩
      · exact Or.inl hz
      · simp [stl] at hz
      · simp [win] at hz

theorem step_dW6 {s : State} {me c x : Nat} {prior : WeakWord} (h : Inv s)
    (hme : s.threads[me]? = some (.dW6 x prior)) : Inv (tstep s me (.dW6 x prior) c) := by
  have hx : s.alive x := h.alive_of_ref hme (by simp [refs])
  have hw := h.weakC x hx; have hs := h.strongC x; have hadv := h.advC x hx
  have hwt := tsum_ge wtl s.threads me _ x hme; rw [← wsum_eq] at hwt
  simp only [tstep, hx, ite_true]
  split
  · rename_i hww
    split
    · rename_i hc
      obtain ⟨hc1, hc2⟩ := hc
      have hw1 : (s.nodes x).wcnt = 1 := by
        have := congrArg WeakWord.cnt hww; simp [Node.ww] at this; omega
      have hhp : (s.nodes x).hp = false := by
        have := congrArg WeakWord.hp hww; simp [Node.ww] at this; rw [this]; exact hc2
      have honly := h.only_node hme rfl hx (by simp [wtl]) hw1 hhp
      refine inv_counter CounterOK.decW h hme ?_; constructor
      case hL =>
        refine ⟨by simp [Node.decW, hw1], ?_, ?_⟩
        · intro m hm; simp [State.alive, Node.decW, Node.free] at hm
          exact honly m (by by_cases e : m = x <;> simp_all [State.alive])
        · intro j hj hj7
          simp only [modN_threads, setT_threads, getElem?_set_ne hj] at hj7
          have := h.dw7_alone hj7 hme (Ne.symm hj)
          simp [refs] at this
      all_goals sauto
    · refine inv_counter CounterOK.decW h hme ?_; constructor
      all_goals sauto
  · refine inv_dw h hme ⟨fun _ => by simp [wtl, primW, adv1], by simp [stl, primS], rfl, rfl, ?_,
      rfl, rfl, by simp [TInv], ?_, by simp, rfl, fun _ _ hs => by simp [scanInfo] at hs⟩
    · intro n hn; simp [refs] at hn; subst hn; exact hx
    · intro z hz; rcases hz with hz | hz | ⟨y, hz⟩
      · exact Or.inl (by simpa [wtl, primW, adv1] using hz)
      · simp [stl, primS] at hz
      · simp [win] at hz

theorem step_done {s : State} {me c : Nat} (h : Inv s) : Inv (tstep s me .done c) := h

theorem Inv.ctgt_info {s : State} (h : Inv s) {i : Nat} {u : TS} (hu : s.threads[i]? = some u)
    {b : Nat} (hc : ctgt u = some b) : ∃ a, a ∈ stl u ∧ a < b ∧ etgt u = none := by
  have hl := h.loc i u hu
  cases u <;> simp [ctgt] at hc <;> subst hc <;> simp only [TInv] at hl <;>
    (refine ⟨_, ?_, (by first | exact hl.2 | exact hl.2.1), rfl⟩; simp [stl])

theorem Inv.etgt_info {s : State} (h : Inv s) {i : Nat} {u : TS} (hu : s.threads[i]? = some u)
    {b : Nat} (hc : etgt u = some b) : ∃ a, a ∈ stl u ∧ a < b := by
  have hl := h.loc i u hu
  cases u <;> simp [etgt] at hc <;> subst hc <;> simp only [TInv] at hl <;>
    (refine ⟨_, ?_, hl.2⟩; simp [stl])

theorem step_dW5 {s : State} {me c x : Nat} {prior : WeakWord} (h : Inv s)
    (hme : s.threads[me]? = some (.dW5 x prior)) : Inv (tstep s me (.dW5 x prior) c) := by
  have hx : s.alive x := h.alive_of_ref hme (by simp [refs])
  have hw := h.weakC x hx; have hadv := h.advC x hx
  simp only [tstep, hx, ite_true]
  split
  · rename_i hs0
    have hsx := h.strongC x 0 hx hs0
    have hnot : ∀ (i : Nat) (u : TS), s.threads[i]? = some u → x ∉ stl u := by
      intro i u hu hxu
      have := tsum_ge stl s.threads i u x hu; rw [← ssum_eq] at this
      have := count_pos_of_mem hxu; omega
    have hscan := fun (i : Nat) (u : TS) (hu : s.threads[i]? = some u) => h.scan me _ x 0 i u hme rfl hu
    refine inv_counterG (f := (·.setS none)) ⟨fun _ => rfl, fun _ => rfl, fun _ => rfl, fun _ => rfl⟩
      h hme ?_ ?_
    · constructor
      all_goals sauto
    · intro _; right
      refine ⟨?_, ?_⟩
      · intro u hu
        rcases mem_set_cases hu with hu | hu
        · obtain ⟨i, hi⟩ := List.mem_iff_getElem?.1 hu
          refine ⟨hnot i u hi, fun hc => ?_⟩
          obtain ⟨a, ha, hab, he⟩ := h.ctgt_info hi hc
          rcases hscan i u hi a ha with h1 | h1 | h1
          · omega
          · omega
          · rw [he] at h1; cases h1
        · subst hu; simp [stl, ctgt]
      · intro hnx u hu
        rcases mem_set_cases hu with hu | hu
        · obtain ⟨i, hi⟩ := List.mem_iff_getElem?.1 hu
          have hbig : ∀ n ∈ stl u, x ≤ n → False := by
            intro n hn hxn
            have hna := h.alive_of_ref hi (stl_sub_refs _ _ hn)
            have := h.nextN x n hx hnx hna
            have : n = x := by omega
            subst this; exact hnot i u hi hn
          cases hl : stl u with
          | nil => rfl
          | cons n rest =>
            exfalso
            have hn : n ∈ stl u := by rw [hl]; simp
            rcases hscan i u hi n hn with h1 | h1 | h1
            · exact hbig n hn h1
            · omega
            · obtain ⟨a, ha, hab⟩ := h.etgt_info hi h1
              rcases hscan i u hi a ha with h2 | h2 | h2
              · exact hbig a ha h2
              · omega
              · rw [h1] at h2; simp at h2; omega
        · subst hu; simp [stl]
  · refine inv_dw h hme ⟨fun _ => Nat.le_refl _, rfl, rfl, rfl, ?_, rfl, rfl, trivial, ?_, by simp,
      rfl, fun _ _ hs => by simp [scanInfo] at hs⟩
    · intro n hn; simp [refs] at hn; subst hn; exact hx
    · intro z hz; rcases hz with hz | hz | ⟨y, hz⟩
      · exact Or.inl hz
      · simp [stl] at hz
      · simp [win] at hz

end Reclamation
