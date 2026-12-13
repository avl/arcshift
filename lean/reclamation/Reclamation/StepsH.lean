import Reclamation.StepsG

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

namespace Reclamation
open State

section mN
variable {s : State} {n0 me n : Nat} {t : TS} {f : Node → Node}

theorem mN_alive (hf : ∀ x, (f x).alive = x.alive) :
    ((s.modN n0 f).setT me t).alive n ↔ s.alive n := by
  by_cases e : n = n0 <;> simp [State.alive, e, hf]
theorem mN_prev (hf : ∀ x, (f x).prev = x.prev) :
    (((s.modN n0 f).setT me t).nodes n).prev = (s.nodes n).prev := by
  by_cases e : n = n0 <;> simp [e, hf]
theorem mN_next (hf : ∀ x, (f x).next = x.next) :
    (((s.modN n0 f).setT me t).nodes n).next = (s.nodes n).next := by
  by_cases e : n = n0 <;> simp [e, hf]
theorem mN_hp (hf : ∀ x, (f x).hp = x.hp) :
    (((s.modN n0 f).setT me t).nodes n).hp = (s.nodes n).hp := by
  by_cases e : n = n0 <;> simp [e, hf]
theorem mN_wcnt (hf : ∀ x, (f x).wcnt = x.wcnt) :
    (((s.modN n0 f).setT me t).nodes n).wcnt = (s.nodes n).wcnt := by
  by_cases e : n = n0 <;> simp [e, hf]
theorem mN_strong (hf : ∀ x, (f x).strong = x.strong) :
    (((s.modN n0 f).setT me t).nodes n).strong = (s.nodes n).strong := by
  by_cases e : n = n0 <;> simp [e, hf]
theorem mN_adv (hf : ∀ x, (f x).adv = x.adv) :
    (((s.modN n0 f).setT me t).nodes n).adv = (s.nodes n).adv := by
  by_cases e : n = n0 <;> simp [e, hf]
theorem mN_ne (e : n ≠ n0) : ((s.modN n0 f).setT me t).nodes n = s.nodes n := by simp [e]
theorem mN_eq : ((s.modN n0 f).setT me t).nodes n0 = f (s.nodes n0) := by simp

end mN

theorem Inv.win_alive_x {s : State} (h : Inv s) {i : Nat} {ti : TS} (hti : s.threads[i]? = some ti)
    {x v : Nat} (hw : win ti = some (x, v)) : s.alive x :=
  h.alive_of_ref hti (by cases ti <;> simp_all [win, refs])

theorem Inv.no_jexc {s : State} (h : Inv s) {me : Nat} {t : TS} (hm : s.mutex = some me)
    (hme : s.threads[me]? = some t) (hx : excRight t = none) (n : Nat) : ¬ jexc s n := by
  rintro ⟨j, tj, hj, htj, hex⟩
  rw [hm] at hj; simp at hj; subst hj; rw [hme] at htj; simp at htj; subst htj
  rw [hx] at hex; cases hex

theorem step_jF3 {s : State} {me c : Nat} {k : JK} {st r0 cu p : Nat} {rd : Option Nat}
    {seen : Bool} (h : Inv s) (hme : s.threads[me]? = some (.jF3 k st r0 cu p rd seen)) :
    Inv (tstep s me (.jF3 k st r0 cu p rd seen) c) := by
  have hpa : s.alive p := h.alive_of_ref hme (by simp [refs])
  have hcu : s.alive cu := h.alive_of_ref hme (by simp [refs])
  have hsta : s.alive st := h.alive_of_ref hme (by simp [refs])
  obtain ⟨⟨hm, hsp, hc, hr⟩, hfx, hrd, hpp⟩ := h.loc me _ hme
  obtain ⟨hpc, hgap, _⟩ := h.prevS cu p hcu hpp
  have hnoex := h.no_jexc hm hme rfl
  have hmeT : ∀ (i : Nat) (u : TS), s.threads[i]? = some u → isJ u = true → i = me := by
    intro i u hu hJ; have := h.mutexC i u hu hJ; rw [hm] at this; simp at this; exact this.symm
  simp only [tstep, hpa, ite_true]
  have fa : ∀ x : Node, ({ x with next := some st } : Node).alive = x.alive := fun _ => rfl
  have fp : ∀ x : Node, ({ x with next := some st } : Node).prev = x.prev := fun _ => rfl
  have fh : ∀ x : Node, ({ x with next := some st } : Node).hp = x.hp := fun _ => rfl
  have fw : ∀ x : Node, ({ x with next := some st } : Node).wcnt = x.wcnt := fun _ => rfl
  have fs : ∀ x : Node, ({ x with next := some st } : Node).strong = x.strong := fun _ => rfl
  have fv : ∀ x : Node, ({ x with next := some st } : Node).adv = x.adv := fun _ => rfl
  have hlink : ∀ n, link ((s.modN p (fun x => { x with next := some st })).setT me
      (.jF4 k st r0 cu p rd seen)) n = link s n :=
    link_congr (fun n => by by_cases e : n = p <;> simp [e]) (fun n => mN_prev fp)
  refine inv_gen (t' := .jF4 k st r0 cu p rd seen) h hme ⟨by simp [h.noErr], by simp, by simp,
    ?fresh, ?nextR, ?nextN, ?prevS, ?prevN, ?hpF, ?hW, ?hS, ?hA, ?hDr, ?hR, ?hRo, rfl, ?hL, ?hO,
    ?hWinJ, ?hWinT, ?hScJ, ?hScT, ?hScS⟩
  case fresh => intro n hn ha; rw [mN_alive fa] at ha; exact h.fresh n (by simpa using hn) ha
  case nextR =>
    intro n q hn hq; rw [mN_alive fa] at hn ⊢
    by_cases e : n = p
    · subst e; rw [mN_eq] at hq; simp at hq; subst hq; exact ⟨by omega, hsta⟩
    · rw [mN_ne e] at hq; exact h.nextR n q hn hq
  case nextN =>
    intro n m hn hq hm'; rw [mN_alive fa] at hn hm'
    by_cases e : n = p
    · subst e; rw [mN_eq] at hq; simp at hq
    · rw [mN_ne e] at hq; exact h.nextN n m hn hq hm'
  case prevS =>
    intro n q hn hq; rw [mN_alive fa] at hn; rw [mN_prev fp] at hq
    obtain ⟨a, g, hal⟩ := h.prevS n q hn hq
    refine ⟨a, fun r h1 h2 hr' => g r h1 h2 ((mN_alive fa).1 hr'), Or.inl ?_⟩
    rw [mN_alive fa]
    rcases hal with hal | hal
    · exact hal
    · exact absurd hal (hnoex n)
  case prevN =>
    intro n m hn hq hm' hh; rw [mN_alive fa] at hn hh; rw [mN_prev fp] at hq
    exact h.prevN n m hn hq hm' hh
  case hpF =>
    intro n m hn hq hm' hh; rw [mN_alive fa] at hn hh; rw [mN_hp fh] at hq
    exact h.hpF n m hn hq hm' hh
  case hW =>
    intro n hn; rw [mN_alive fa] at hn; rw [hlink, mN_strong fs, mN_wcnt fw]
    have := h.weakC n hn
    show _ + _ + _ + (jW k st).count n ≤ _ + (jW k st).count n; omega
  case hS =>
    intro n kk hn hk; rw [mN_alive fa] at hn; rw [mN_strong fs] at hk
    have := h.strongC n kk hn hk
    show _ + (jS k st).count n ≤ _ + (jS k st).count n; omega
  case hA =>
    intro n hn; rw [mN_alive fa] at hn; rw [mN_adv fv]
    have := h.advC n hn; simp [atl]; omega
  case hDr =>
    intro n hn hd; rw [mN_alive fa] at hn; rw [mN_strong fs] at hd
    obtain ⟨h1, h2⟩ := h.dropped n hn hd
    simp only [setT_threads, modN_threads]
    refine ⟨fun u hu => ?_, fun hnx u hu => ?_⟩
    · rcases mem_set_cases hu with hu | rfl
      · exact h1 u hu
      · have := h1 _ (List.mem_of_getElem? hme); simpa [stl, ctgt] using this
    · have hnx' : (s.nodes n).next = none := by
        by_cases e : n = p
        · subst e; rw [mN_eq] at hnx; simp at hnx
        · rwa [mN_ne e] at hnx
      rcases mem_set_cases hu with hu | rfl
      · exact h2 hnx' u hu
      · have := h2 hnx' _ (List.mem_of_getElem? hme); simpa [stl] using this
  case hR =>
    intro n hn; rw [mN_alive fa]; exact h.alive_of_ref hme (by simpa [refs] using hn)
  case hRo =>
    intro i u _ hu n hn; rw [mN_alive fa]; exact h.alive_of_ref hu hn
  case hL =>
    refine ⟨⟨by simpa using hm, by rw [mN_prev fp]; exact hsp, hc, hr⟩, ?_, ?_, by rw [mN_prev fp]; exact hpp⟩
    · intro q hq h1 h2; rw [mN_alive fa] at hq
      by_cases e : q = p
      · subst e; rw [mN_eq]
      · rw [mN_ne e]
        by_cases h3 : q < cu
        · exact absurd hq (hgap q (by omega) h3)
        · exact hfx q hq (by omega) h2
    · intro r hr'; have := hrd r hr'; exact ⟨this.1, this.2.1, (mN_alive fa).2 this.2.2⟩
  case hO =>
    intro i ti hne hti hinv
    have hJ : isJ ti = false := by
      cases hh : isJ ti
      · rfl
      · exact absurd (hmeT i ti hti hh) hne
    have h7 : ∀ x, ti ≠ .dW7 x := by
      intro x hx; subst hx
      have := h.dw7_alone hti hme (Ne.symm hne); simp [refs] at this
    refine tinv_nonJ hJ h7 (fun n _ hn => ?_) (fun n hn => h.alive_of_ref hti hn) hinv
    by_cases e : n = p
    · subst e; rw [mN_eq]; simp
    · rw [mN_ne e]; exact hn
  case hWinJ =>
    intro _ i ti x v hne hti hw hv
    have hx : s.alive x := h.win_alive_x hti hw
    have := h.winP me _ i ti x v hm hme hti hw hv
    simp only [protect] at this ⊢
    rcases this with h1 | h1
    · left
      by_cases h2 : x ≤ p
      · exact h2
      · exact absurd hx (hgap x (by omega) h1)
    · exact Or.inr h1
  case hWinT => intro j tj x v _ _ _ hw; simp [win] at hw
  case hScJ =>
    intro st' low hsc i ti hne hti n hn
    exact h.scan me _ st' low i ti hme (by cases seen <;> simp [scanInfo] at hsc ⊢; exact hsc) hti n hn
  case hScT => exact scT_of h hme (fun n hn => by simpa [stl] using hn) rfl rfl
  case hScS => intro st' low hsc n hn; exact Or.inl (J_stl_scan rfl hsc n hn)

end Reclamation
