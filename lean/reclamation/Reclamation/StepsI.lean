import Reclamation.StepsH

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

namespace Reclamation
open State

theorem delOK_congr {s s' : State} {me st r0 right : Nat} (hM : s'.mutex = s.mutex)
    (hal : ∀ n, s'.alive n ↔ s.alive n) (hnx : ∀ n, (s'.nodes n).next = (s.nodes n).next)
    (hst : s.alive r0 → (s'.nodes st).prev = (s.nodes st).prev)
    (h : delOK s me st r0 right) : delOK s' me st r0 right := by
  obtain ⟨h1, h2, h3, h4, h5, h6⟩ := h
  refine ⟨by rw [hM]; exact h1, h2, h3, fun q hq hqr => by rw [hnx]; exact h4 q ((hal q).1 hq) hqr,
    fun hr => by rw [hst ((hal r0).1 hr)]; exact h5 ((hal r0).1 hr), fun q hq => h6 q ((hal q).1 hq)⟩

theorem step_jR1_none {s : State} {me c : Nat} {k : JK} {st r0 right : Nat} {rdF : Option Nat}
    {seen : Bool} (h : Inv s)
    (hme : s.threads[me]? = some (.jR1 k st r0 right rdF seen none)) :
    Inv (tstep s me (.jR1 k st r0 right rdF seen none) c) := by
  have hra : s.alive right := h.alive_of_ref hme (by simp [refs])
  obtain ⟨hd, ⟨⟨p, hrp, hpd⟩, hgn⟩, hz⟩ := h.loc me _ hme
  have hm := hd.1
  have hmeT : ∀ (i : Nat) (u : TS), s.threads[i]? = some u → isJ u = true → i = me := by
    intro i u hu hJ; have := h.mutexC i u hu hJ; rw [hm] at this; simp at this; exact this.symm
  simp only [tstep, hra, ite_true]
  have fa : ∀ x : Node, ({ x with hp := false } : Node).alive = x.alive := fun _ => rfl
  have fn : ∀ x : Node, ({ x with hp := false } : Node).next = x.next := fun _ => rfl
  have fp : ∀ x : Node, ({ x with hp := false } : Node).prev = x.prev := fun _ => rfl
  have fw : ∀ x : Node, ({ x with hp := false } : Node).wcnt = x.wcnt := fun _ => rfl
  have fs : ∀ x : Node, ({ x with hp := false } : Node).strong = x.strong := fun _ => rfl
  have fv : ∀ x : Node, ({ x with hp := false } : Node).adv = x.adv := fun _ => rfl
  have hlink : ∀ n, link ((s.modN right (fun x => { x with hp := false })).setT me
      (.jR2 k st r0 right rdF seen none)) n = link s n :=
    link_congr (fun n => by by_cases e : n = right <;> simp [e]) (fun n => mN_prev fp)
  refine inv_gen (t' := .jR2 k st r0 right rdF seen none) h hme ⟨by simp [h.noErr], by simp,
    by simp, ?fresh, ?nextR, ?nextN, ?prevS, ?prevN, ?hpF, ?hW, ?hS, ?hA, ?hDr, ?hR, ?hRo, rfl, ?hL,
    ?hO, ?hWinJ, ?hWinT, ?hScJ, ?hScT, ?hScS⟩
  case fresh => intro n hn ha; rw [mN_alive fa] at ha; exact h.fresh n (by simpa using hn) ha
  case nextR =>
    intro n q hn hq; rw [mN_alive fa] at hn ⊢; rw [mN_next fn] at hq; exact h.nextR n q hn hq
  case nextN =>
    intro n m hn hq hm'; rw [mN_alive fa] at hn hm'; rw [mN_next fn] at hq; exact h.nextN n m hn hq hm'
  case prevS =>
    intro n q hn hq; rw [mN_alive fa] at hn; rw [mN_prev fp] at hq
    obtain ⟨a, g, hal⟩ := h.prevS n q hn hq
    refine ⟨a, fun r h1 h2 hr' => g r h1 h2 ((mN_alive fa).1 hr'), ?_⟩
    rcases hal with hal | ⟨j, tj, hj, htj, hx⟩
    · exact Or.inl ((mN_alive fa).2 hal)
    · right; rw [hm] at hj; simp at hj; subst hj; rw [hme] at htj; simp at htj; subst htj
      simp [excRight] at hx; subst hx
      exact ⟨me, _, by simpa using hm, by rw [setT_threads, modN_threads]; exact getElem?_set_self hme,
        by simp [excRight]⟩
  case prevN =>
    intro n m hn hq hm' hh; rw [mN_alive fa] at hn hh; rw [mN_prev fp] at hq
    exact h.prevN n m hn hq hm' hh
  case hpF =>
    intro n m hn hq hm' hh; rw [mN_alive fa] at hn hh
    by_cases e : n = right
    · subst e; exact hgn m hm' hh
    · rw [mN_ne e] at hq; exact h.hpF n m hn hq hm' hh
  case hW =>
    intro n hn; rw [mN_alive fa] at hn; rw [hlink, mN_strong fs, mN_wcnt fw]
    have := h.weakC n hn
    show _ + _ + _ + (jW k st ++ []).count n ≤ _ + (jW k st ++ []).count n; omega
  case hS =>
    intro n kk hn hk; rw [mN_alive fa] at hn; rw [mN_strong fs] at hk
    have := h.strongC n kk hn hk
    show _ + (jS k st).count n ≤ _ + (jS k st).count n; omega
  case hA =>
    intro n hn; rw [mN_alive fa] at hn; rw [mN_adv fv]
    have := h.advC n hn; simp [atl]; omega
  case hDr =>
    intro n hn hd'; rw [mN_alive fa] at hn; rw [mN_strong fs] at hd'; rw [mN_next fn]
    obtain ⟨h1, h2⟩ := h.dropped n hn hd'
    simp only [setT_threads, modN_threads]
    refine ⟨fun u hu => ?_, fun hnx u hu => ?_⟩
    · rcases mem_set_cases hu with hu | rfl
      · exact h1 u hu
      · have := h1 _ (List.mem_of_getElem? hme); simpa [stl, ctgt] using this
    · rcases mem_set_cases hu with hu | rfl
      · exact h2 hnx u hu
      · have := h2 hnx _ (List.mem_of_getElem? hme); simpa [stl] using this
  case hR => intro n hn; rw [mN_alive fa]; exact h.alive_of_ref hme (by simpa [refs] using hn)
  case hRo => intro i u _ hu n hn; rw [mN_alive fa]; exact h.alive_of_ref hu hn
  case hL =>
    refine ⟨delOK_congr (by simp) (fun n => mN_alive fa) (fun n => mN_next fn)
      (fun _ => mN_prev fp) hd, ⟨⟨p, by rw [mN_prev fp]; exact hrp, by rw [mN_alive fa]; exact hpd⟩,
      fun q hq hh => hgn q hq ((mN_alive fa).1 hh)⟩, hz, fun _ => by rw [mN_eq]⟩
  case hO =>
    intro i ti hne hti hinv
    have hJ : isJ ti = false := by
      cases hh : isJ ti
      · rfl
      · exact absurd (hmeT i ti hti hh) hne
    have h7 : ∀ x, ti ≠ .dW7 x := by
      intro x hx; subst hx
      have := h.dw7_alone hti hme (Ne.symm hne); simp [refs] at this
    exact tinv_nonJ hJ h7 (fun n _ hn => by rw [mN_next fn]; exact hn) (fun n hn => h.alive_of_ref hti hn) hinv
  case hWinJ =>
    intro _ i ti x v hne hti hw hv
    have := h.winP me _ i ti x v hm hme hti hw hv
    exact this
  case hWinT => intro j tj x v _ _ _ hw; simp [win] at hw
  case hScJ =>
    intro st' low hsc i ti hne hti n hn
    exact h.scan me _ st' low i ti hme (by cases seen <;> simp [scanInfo] at hsc ⊢; exact hsc) hti n hn
  case hScT => exact scT_of h hme (fun n hn => by simpa [stl] using hn) rfl rfl
  case hScS => intro st' low hsc n hn; exact Or.inl (J_stl_scan rfl hsc n hn)

theorem step_jR2 {s : State} {me c : Nat} {k : JK} {st r0 right : Nat} {rdF : Option Nat}
    {seen : Bool} {np : Option Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.jR2 k st r0 right rdF seen np)) :
    Inv (tstep s me (.jR2 k st r0 right rdF seen np) c) := by
  have hra : s.alive right := h.alive_of_ref hme (by simp [refs])
  have hsta : s.alive st := h.alive_of_ref hme (by simp [refs])
  obtain ⟨hd, ⟨⟨p, hrp, hpd⟩, hgo⟩, hz, hhp⟩ := h.loc me _ hme
  have hm := hd.1
  have hrs := hd.2.2.1
  have hmeT : ∀ (i : Nat) (u : TS), s.threads[i]? = some u → isJ u = true → i = me := by
    intro i u hu hJ; have := h.mutexC i u hu hJ; rw [hm] at this; simp at this; exact this.symm
  -- old `jexc` can only concern `right`
  have hjx : ∀ n, jexc s n → n = right := by
    rintro n ⟨j, tj, hj, htj, hx⟩
    rw [hm] at hj; simp at hj; subst hj; rw [hme] at htj; simp at htj; subst htj
    simp [excRight] at hx; exact hx.symm
  simp only [tstep, hra, ite_true]
  -- generic facts for any new `prev` value
  have fa : ∀ (o : Option Nat) (x : Node), ({ x with prev := o } : Node).alive = x.alive := fun _ _ => rfl
  have fn : ∀ (o : Option Nat) (x : Node), ({ x with prev := o } : Node).next = x.next := fun _ _ => rfl
  have fh : ∀ (o : Option Nat) (x : Node), ({ x with prev := o } : Node).hp = x.hp := fun _ _ => rfl
  have fw : ∀ (o : Option Nat) (x : Node), ({ x with prev := o } : Node).wcnt = x.wcnt := fun _ _ => rfl
  have fs : ∀ (o : Option Nat) (x : Node), ({ x with prev := o } : Node).strong = x.strong := fun _ _ => rfl
  have fv : ∀ (o : Option Nat) (x : Node), ({ x with prev := o } : Node).adv = x.adv := fun _ _ => rfl
  -- link of an alive node other than the new target is unchanged
  have hlinkS : ∀ (o : Option Nat) (t' : TS) n, s.alive n → o ≠ some n →
      link ((s.modN right (fun x => { x with prev := o })).setT me t') n = link s n := by
    intro o t' n hn ho
    unfold link
    have : linked ((s.modN right (fun x => { x with prev := o })).setT me t') n ↔ linked s n := by
      constructor
      · rintro ⟨m, hm', hp'⟩
        rw [mN_alive (fa o)] at hm'
        by_cases e : m = right
        · subst e; rw [mN_eq] at hp'; exact absurd hp' ho
        · rw [mN_ne e] at hp'; exact ⟨m, hm', hp'⟩
      · rintro ⟨m, hm', hp'⟩
        by_cases e : m = right
        · subst e; rw [hrp] at hp'; simp at hp'; subst hp'; exact absurd hn hpd
        · exact ⟨m, (mN_alive (fa o)).2 hm', by rw [mN_ne e]; exact hp'⟩
    by_cases hl : linked s n
    · rw [if_pos (this.2 hl), if_pos hl]
    · rw [if_neg (fun hh => hl (this.1 hh)), if_neg hl]
  have hcommon : ∀ (o : Option Nat) (t' : TS), isJ t' = true → stl t' = jS k st →
      (∀ n, s.alive n → ¬ s.alive n) ∨ True := fun _ _ _ _ => Or.inr trivial
  cases np with
  | none =>
    have hlink : ∀ n, s.alive n → link ((s.modN right (fun x => { x with prev := none })).setT me
        (.jEnd k st seen)) n = link s n := fun n hn => hlinkS none _ n hn (by simp)
    refine inv_gen (t' := .jEnd k st seen) h hme ⟨by simp [h.noErr], by simp, by simp, ?fresh,
      ?nextR, ?nextN, ?prevS, ?prevN, ?hpF, ?hW, ?hS, ?hA, ?hDr, ?hR, ?hRo, rfl, ?hL, ?hO, ?hWinJ,
      ?hWinT, ?hScJ, ?hScT, ?hScS⟩
    case fresh => intro n hn ha; rw [mN_alive (fa _)] at ha; exact h.fresh n (by simpa using hn) ha
    case nextR =>
      intro n q hn hq; rw [mN_alive (fa _)] at hn ⊢; rw [mN_next (fn _)] at hq; exact h.nextR n q hn hq
    case nextN =>
      intro n m hn hq hm'; rw [mN_alive (fa _)] at hn hm'; rw [mN_next (fn _)] at hq
      exact h.nextN n m hn hq hm'
    case prevS =>
      intro n q hn hq; rw [mN_alive (fa _)] at hn
      by_cases e : n = right
      · subst e; rw [mN_eq] at hq; simp at hq
      · rw [mN_ne e] at hq
        obtain ⟨a, g, hal⟩ := h.prevS n q hn hq
        refine ⟨a, fun r h1 h2 hr' => g r h1 h2 ((mN_alive (fa _)).1 hr'), Or.inl ?_⟩
        rcases hal with hal | hal
        · exact (mN_alive (fa _)).2 hal
        · exact absurd (hjx n hal) e
    case prevN =>
      intro n m hn hq hm' hh; rw [mN_alive (fa _)] at hn hh
      by_cases e : n = right
      · subst e; exact hgo m hm' hh
      · rw [mN_ne e] at hq; exact h.prevN n m hn hq hm' hh
    case hpF =>
      intro n m hn hq hm' hh; rw [mN_alive (fa _)] at hn hh; rw [mN_hp (fh _)] at hq
      exact h.hpF n m hn hq hm' hh
    case hW =>
      intro n hn; rw [mN_alive (fa _)] at hn; rw [hlink n hn, mN_strong (fs _), mN_wcnt (fw _)]
      have := h.weakC n hn
      show _ + _ + _ + (jW k st).count n ≤ _ + (jW k st ++ []).count n; simp; omega
    case hS =>
      intro n kk hn hk; rw [mN_alive (fa _)] at hn; rw [mN_strong (fs _)] at hk
      have := h.strongC n kk hn hk
      show _ + (jS k st).count n ≤ _ + (jS k st).count n; omega
    case hA =>
      intro n hn; rw [mN_alive (fa _)] at hn; rw [mN_adv (fv _)]
      have := h.advC n hn; simp [atl]; omega
    case hDr =>
      intro n hn hd'; rw [mN_alive (fa _)] at hn; rw [mN_strong (fs _)] at hd'; rw [mN_next (fn _)]
      obtain ⟨h1, h2⟩ := h.dropped n hn hd'
      simp only [setT_threads, modN_threads]
      refine ⟨fun u hu => ?_, fun hnx u hu => ?_⟩
      · rcases mem_set_cases hu with hu | rfl
        · exact h1 u hu
        · have := h1 _ (List.mem_of_getElem? hme); simpa [stl, ctgt] using this
      · rcases mem_set_cases hu with hu | rfl
        · exact h2 hnx u hu
        · have := h2 hnx _ (List.mem_of_getElem? hme); simpa [stl] using this
    case hR => intro n hn; rw [mN_alive (fa _)]; simp [refs] at hn; subst hn; exact hsta
    case hRo => intro i u _ hu n hn; rw [mN_alive (fa _)]; exact h.alive_of_ref hu hn
    case hL => show _ = _; simpa using hm
    case hO =>
      intro i ti hne hti hinv
      have hJ : isJ ti = false := by
        cases hh : isJ ti
        · rfl
        · exact absurd (hmeT i ti hti hh) hne
      have h7 : ∀ x, ti ≠ .dW7 x := by
        intro x hx; subst hx
        have := h.dw7_alone hti hme (Ne.symm hne); simp [refs] at this
      exact tinv_nonJ hJ h7 (fun n _ hn => by rw [mN_next (fn _)]; exact hn) (fun n hn => h.alive_of_ref hti hn) hinv
    case hWinJ => intro _ i ti x v _ _ _ _; simp [protect]
    case hWinT => intro j tj x v _ _ _ hw; simp [win] at hw
    case hScJ =>
      intro st' low hsc i ti hne hti n hn
      exact h.scan me _ st' low i ti hme (by cases seen <;> simp [scanInfo] at hsc ⊢; exact hsc) hti n hn
    case hScT => exact scT_of h hme (fun n hn => by simpa [stl] using hn) rfl rfl
    case hScS => intro st' low hsc n hn; exact Or.inl (J_stl_scan rfl hsc n hn)
  | some q =>
    obtain ⟨hqa, hqr, hgq⟩ := hgo
    have hlq0 : link s q = 0 := by
      apply link_zero; intro m hm' hp'
      obtain ⟨a, g, _⟩ := h.prevS m q hm' hp'
      rcases Nat.lt_trichotomy m right with h1 | h1 | h1
      · exact hgq m a h1 hm'
      · subst h1; rw [hrp] at hp'; simp at hp'; subst hp'; exact hpd hqa
      · exact g right hqr h1 hra
    have hlq1 : link ((s.modN right (fun x => { x with prev := some q })).setT me
        (.jR3 k st r0 q rdF seen)) q = 1 := link_one ((mN_alive (fa _)).2 hra) (by rw [mN_eq])
    refine inv_gen (t' := .jR3 k st r0 q rdF seen) h hme ⟨by simp [h.noErr], by simp, by simp, ?fresh,
      ?nextR, ?nextN, ?prevS, ?prevN, ?hpF, ?hW, ?hS, ?hA, ?hDr, ?hR, ?hRo, rfl, ?hL, ?hO, ?hWinJ,
      ?hWinT, ?hScJ, ?hScT, ?hScS⟩
    case fresh => intro n hn ha; rw [mN_alive (fa _)] at ha; exact h.fresh n (by simpa using hn) ha
    case nextR =>
      intro n q' hn hq; rw [mN_alive (fa _)] at hn ⊢; rw [mN_next (fn _)] at hq; exact h.nextR n q' hn hq
    case nextN =>
      intro n m hn hq hm'; rw [mN_alive (fa _)] at hn hm'; rw [mN_next (fn _)] at hq
      exact h.nextN n m hn hq hm'
    case prevS =>
      intro n q' hn hq; rw [mN_alive (fa _)] at hn
      by_cases e : n = right
      · subst e; rw [mN_eq] at hq; simp at hq; subst hq
        exact ⟨hqr, fun r h1 h2 hr' => hgq r h1 h2 ((mN_alive (fa _)).1 hr'),
          Or.inl ((mN_alive (fa _)).2 hqa)⟩
      · rw [mN_ne e] at hq
        obtain ⟨a, g, hal⟩ := h.prevS n q' hn hq
        refine ⟨a, fun r h1 h2 hr' => g r h1 h2 ((mN_alive (fa _)).1 hr'), Or.inl ?_⟩
        rcases hal with hal | hal
        · exact (mN_alive (fa _)).2 hal
        · exact absurd (hjx n hal) e
    case prevN =>
      intro n m hn hq hm' hh; rw [mN_alive (fa _)] at hn hh
      by_cases e : n = right
      · subst e; rw [mN_eq] at hq; simp at hq
      · rw [mN_ne e] at hq; exact h.prevN n m hn hq hm' hh
    case hpF =>
      intro n m hn hq hm' hh; rw [mN_alive (fa _)] at hn hh; rw [mN_hp (fh _)] at hq
      exact h.hpF n m hn hq hm' hh
    case hW =>
      intro n hn; rw [mN_alive (fa _)] at hn; rw [mN_strong (fs _), mN_wcnt (fw _)]
      have := h.weakC n hn
      by_cases e : n = q
      · subst e; rw [hlq1]; rw [hlq0] at this
        show _ + _ + _ + (jW k st).count n ≤ _ + (jW k st ++ [n]).count n; simp; omega
      · rw [hlinkS _ _ n hn (by simp; exact Ne.symm e)]
        show _ + _ + _ + (jW k st).count n ≤ _ + (jW k st ++ [q]).count n; simp; omega
    case hS =>
      intro n kk hn hk; rw [mN_alive (fa _)] at hn; rw [mN_strong (fs _)] at hk
      have := h.strongC n kk hn hk
      show _ + (jS k st).count n ≤ _ + (jS k st).count n; omega
    case hA =>
      intro n hn; rw [mN_alive (fa _)] at hn; rw [mN_adv (fv _)]
      have := h.advC n hn; simp [atl]; omega
    case hDr =>
      intro n hn hd'; rw [mN_alive (fa _)] at hn; rw [mN_strong (fs _)] at hd'; rw [mN_next (fn _)]
      obtain ⟨h1, h2⟩ := h.dropped n hn hd'
      simp only [setT_threads, modN_threads]
      refine ⟨fun u hu => ?_, fun hnx u hu => ?_⟩
      · rcases mem_set_cases hu with hu | rfl
        · exact h1 u hu
        · have := h1 _ (List.mem_of_getElem? hme); simpa [stl, ctgt] using this
      · rcases mem_set_cases hu with hu | rfl
        · exact h2 hnx u hu
        · have := h2 hnx _ (List.mem_of_getElem? hme); simpa [stl] using this
    case hR =>
      intro n hn; rw [mN_alive (fa _)]; simp [refs] at hn
      rcases hn with rfl | rfl
      · exact hsta
      · exact hqa
    case hRo => intro i u _ hu n hn; rw [mN_alive (fa _)]; exact h.alive_of_ref hu hn
    case hL =>
      refine ⟨⟨by simpa using hm, hd.2.1, by omega, ?_, ?_, ?_⟩, fun r hr => hz r q hr rfl⟩
      · intro m hm' hmr; rw [mN_alive (fa _)] at hm'; rw [mN_next (fn _)]; exact hd.2.2.2.1 m hm' hmr
      · intro hr0; rw [mN_alive (fa _)] at hr0
        by_cases e : st = right
        · subst e; have := hd.2.2.2.2.1 hr0; rw [hrp] at this; simp at this; subst this
          exact absurd hr0 hpd
        · rw [mN_ne e]; exact hd.2.2.2.2.1 hr0
      · intro m hm' hms; exact hd.2.2.2.2.2 m ((mN_alive (fa _)).1 hm') hms
    case hO =>
      intro i ti hne hti hinv
      have hJ : isJ ti = false := by
        cases hh : isJ ti
        · rfl
        · exact absurd (hmeT i ti hti hh) hne
      have h7 : ∀ x, ti ≠ .dW7 x := by
        intro x hx; subst hx
        have := h.dw7_alone hti hme (Ne.symm hne); simp [refs] at this
      exact tinv_nonJ hJ h7 (fun n _ hn => by rw [mN_next (fn _)]; exact hn) (fun n hn => h.alive_of_ref hti hn) hinv
    case hWinJ =>
      intro _ i ti x v hne hti hw hv
      have := h.winP me _ i ti x v hm hme hti hw hv
      exact this
    case hWinT => intro j tj x v _ _ _ hw; simp [win] at hw
    case hScJ =>
      intro st' low hsc i ti hne hti n hn
      exact h.scan me _ st' low i ti hme (by cases seen <;> simp [scanInfo] at hsc ⊢; exact hsc) hti n hn
    case hScT => exact scT_of h hme (fun n hn => by simpa [stl] using hn) rfl rfl
    case hScS => intro st' low hsc n hn; exact Or.inl (J_stl_scan rfl hsc n hn)

end Reclamation
