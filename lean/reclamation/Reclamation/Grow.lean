import Reclamation.StepsI

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

/-! Publishing a new node (`uU3`) keeps the janitor's local invariants. -/

namespace Reclamation
open State

theorem tsum_zero (f : TS → List Nat) (l : List TS) (n : Nat) (h : ∀ u ∈ l, n ∉ f u) :
    tsum f l n = 0 := by
  induction l with
  | nil => rfl
  | cons a l ih =>
    simp only [tsum, List.map_cons, List.sum_cons] at ih ⊢
    rw [ih (fun u hu => h u (List.mem_cons_of_mem a hu)), List.count_eq_zero.2 (h a (by simp))]

/-- The shape of the update CAS: a new maximal node `v` appears, `i.next` goes from `none` to `v`. -/
structure Grow (s s' : State) (i v : Nat) : Prop where
  hal : ∀ n, s'.alive n ↔ s.alive n ∨ n = v
  hv  : ∀ n, s.alive n → n < v
  hpv : ∀ n, n ≠ v → (s'.nodes n).prev = (s.nodes n).prev
  hnx : ∀ n, n ≠ v → n ≠ i → (s'.nodes n).next = (s.nodes n).next
  hhp : ∀ n, n ≠ v → (s'.nodes n).hp = (s.nodes n).hp
  hwc : ∀ n, n ≠ v → (s'.nodes n).wcnt = (s.nodes n).wcnt
  hst : ∀ n, n ≠ v → (s'.nodes n).strong = (s.nodes n).strong
  hM  : s'.mutex = s.mutex
  hi  : (s.nodes i).next = none

section
variable {s s' : State} {i v : Nat} (G : Grow s s' i v)
include G

theorem Grow.next_ok {st q : Nat} (hfix : s.alive q → (s.nodes q).next = some st)
    (hq : s'.alive q) (hqv : q ≠ v) : (s'.nodes q).next = some st := by
  have hq' : s.alive q := by rcases (G.hal q).1 hq with h | h; exact h; exact absurd h hqv
  have := hfix hq'
  by_cases e : q = i
  · subst e; rw [G.hi] at this; cases this
  · rw [G.hnx q hqv e]; exact this

theorem Grow.delOK {me st r0 right : Nat} (hsta : s.alive st) (hd : delOK s me st r0 right) :
    delOK s' me st r0 right := by
  have hstv := G.hv st hsta
  obtain ⟨h1, h2, h3, h4, h5, h6⟩ := hd
  refine ⟨by rw [G.hM]; exact h1, h2, h3, ?_, ?_, ?_⟩
  · intro q hq hqr
    exact G.next_ok (fun hq' => h4 q hq' hqr) hq (by omega)
  · intro hr; rw [G.hpv st (by omega)]
    rcases (G.hal r0).1 hr with hr | hr
    · exact h5 hr
    · omega
  · intro q hq hqs
    rcases (G.hal q).1 hq with hq | hq
    · exact h6 q hq hqs
    · omega

theorem Grow.fixedFrom {st lo r0 : Nat} (hr0 : r0 < v) (hf : fixedFrom s st lo r0) :
    fixedFrom s' st lo r0 := by
  intro q hq h1 h2
  exact G.next_ok (fun hq' => hf q hq' h1 h2) hq (by omega)

theorem Grow.rdOK {c r0 : Nat} {rd : Option Nat} (hr : rdOK s c r0 rd) : rdOK s' c r0 rd := by
  intro r hrd; obtain ⟨a, b, c'⟩ := hr r hrd; exact ⟨a, b, (G.hal r).2 (Or.inl c')⟩

theorem Grow.gapOK (h : Inv s) {right : Nat} {x : Option Nat} (hra : s.alive right)
    (hg : gapOK s right x) : gapOK s' right x := by
  have hrv := G.hv right hra
  obtain ⟨⟨p, hp, hpd⟩, hm⟩ := hg
  have hpr := (h.prevS right p hra hp).1
  refine ⟨⟨p, by rw [G.hpv right (by omega)]; exact hp, ?_⟩, ?_⟩
  · intro hh; rcases (G.hal p).1 hh with hh | hh
    · exact hpd hh
    · omega
  · cases x with
    | none =>
      intro q hq hh; rcases (G.hal q).1 hh with hh | hh
      · exact hm q hq hh
      · omega
    | some z =>
      obtain ⟨hz, hzr, hg⟩ := hm
      refine ⟨(G.hal z).2 (Or.inl hz), hzr, fun q h1 h2 hh => ?_⟩
      rcases (G.hal q).1 hh with hh | hh
      · exact hg q h1 h2 hh
      · omega

end

theorem tinv_J_grow {s s' : State} {i v me j : Nat} {tj : TS} (h : Inv s) (G : Grow s s' i v)
    (hT : s'.threads = s.threads.set me (.uU4 i v)) (hme : s.threads[me]? = some (.uU3 i))
    (hj : j ≠ me) (htj : s.threads[j]? = some tj) (hJ : isJ tj = true)
    (hl : TInv s j tj) : TInv s' j tj := by
  have hr : ∀ n ∈ refs tj, s.alive n := fun n hn => h.alive_of_ref htj hn
  have hlt : ∀ n ∈ refs tj, n < v := fun n hn => G.hv n (hr n hn)
  have hne : ∀ n ∈ refs tj, n ≠ v := fun n hn => by have := hlt n hn; omega
  cases tj <;> simp [isJ] at hJ
  case jF1 k st r0 c rd seen | jF2 k st r0 c rd seen =>
    obtain ⟨⟨h1, h2, h3, h4⟩, hf, hrd⟩ := hl
    exact ⟨⟨by rw [G.hM]; exact h1, by rw [G.hpv st (hne st (by simp [refs]))]; exact h2, h3, h4⟩,
      G.fixedFrom (hlt r0 (by simp [refs])) hf, G.rdOK hrd⟩
  case jF3 k st r0 c p rd seen | jF4 k st r0 c p rd seen =>
    obtain ⟨⟨h1, h2, h3, h4⟩, hf, hrd, hp⟩ := hl
    exact ⟨⟨by rw [G.hM]; exact h1, by rw [G.hpv st (hne st (by simp [refs]))]; exact h2, h3, h4⟩,
      G.fixedFrom (hlt r0 (by simp [refs])) hf, G.rdOK hrd,
      by rw [G.hpv c (hne c (by simp [refs]))]; exact hp⟩
  case jX2 k st r0 cur right must rdF seen x cnt =>
    obtain ⟨hd, h1, h2, h3, h4, h5⟩ := hl
    refine ⟨G.delOK (hr st (by simp [refs])) hd, h1, h2, h3, fun hc => ?_,
      fun hc => G.gapOK h (hr right (by simp [refs])) (h5 hc)⟩
    obtain ⟨a, b⟩ := h4 hc; exact ⟨a, by rw [G.hpv right (hne right (by simp [refs]))]; exact b⟩
  case jX4 k st r0 cur right must rdF seen z cnt =>
    obtain ⟨hd, h1, h2, h3, h4, h5, h6, h7, h8⟩ := hl
    have hzv := hne z (by simp [refs])
    refine ⟨G.delOK (hr st (by simp [refs])) hd, h1, h2, h3, fun hc => ?_,
      fun hc => G.gapOK h (hr right (by simp [refs])) (h5 hc), by rw [G.hwc z hzv]; exact h6,
      by rw [G.hst z hzv]; exact h7, ?_⟩
    · obtain ⟨a, b⟩ := h4 hc; exact ⟨a, by rw [G.hpv right (hne right (by simp [refs]))]; exact b⟩
    · intro j' u hj' hu; rw [hT] at hu
      rcases getElem?_set_eq hme hu with ⟨_, rfl⟩ | ⟨_, hu⟩
      · have := h8 me _ (Ne.symm hj) hme
        refine ⟨by simp [wtl], ?_, by simp [win]⟩
        simp [stl] at this ⊢; exact ⟨this.2.1, hzv⟩
      · exact h8 j' u hj' hu
  case jR1 k st r0 right rdF seen np =>
    obtain ⟨hd, hg, h1⟩ := hl
    exact ⟨G.delOK (hr st (by simp [refs])) hd, G.gapOK h (hr right (by simp [refs])) hg, h1⟩
  case jR2 k st r0 right rdF seen np =>
    obtain ⟨hd, hg, h1, h2⟩ := hl
    exact ⟨G.delOK (hr st (by simp [refs])) hd, G.gapOK h (hr right (by simp [refs])) hg, h1,
      fun hn => by rw [G.hhp right (hne right (by simp [refs]))]; exact h2 hn⟩
  case jR3 k st r0 right rdF seen =>
    obtain ⟨hd, h1⟩ := hl
    exact ⟨G.delOK (hr st (by simp [refs])) hd, h1⟩
  case jE k st r0 cur right must rdF seen =>
    obtain ⟨hd, h1, h2, h3⟩ := hl
    refine ⟨G.delOK (hr st (by simp [refs])) hd,
      by rw [G.hpv right (hne right (by simp [refs]))]; exact h1, fun m hm => ?_, h3⟩
    obtain ⟨a, b, c⟩ := h2 m hm; exact ⟨a, (G.hal m).2 (Or.inl b), c⟩
  case jEnd k st seen =>
    show s'.mutex = some j; rw [G.hM]; exact hl

end Reclamation

namespace Reclamation
open State

theorem scanInfo_ref' {t : TS} {st low : Nat} (h : scanInfo t = some (st, low)) : st ∈ refs t := by
  cases t <;> simp [scanInfo] at h <;> (repeat' split at h) <;> simp_all [refs]

theorem step_uU3 {s : State} {me c i : Nat} (h : Inv s) (hme : s.threads[me]? = some (.uU3 i)) :
    Inv (tstep s me (.uU3 i) c) := by
  have hia : s.alive i := h.alive_of_ref hme (by simp [refs])
  simp only [tstep, hia, ite_true]
  split
  · rename_i hc
    obtain ⟨hinx, _⟩ := hc
    generalize hv : s.nextId = v
    have hvi : i < v := by
      by_cases hh : v ≤ i
      · exact absurd hia (h.fresh i (by omega))
      · omega
    have hvlt : ∀ n, s.alive n → n < v := by
      intro n hn; by_cases hh : v ≤ n
      · exact absurd hn (h.fresh n (by omega))
      · omega
    have hvd : ¬ s.alive v := fun hh => by have := hvlt v hh; omega
    have himax : ∀ n, s.alive n → n ≤ i := fun n hn => h.nextN i n hia hinx hn
    let N : Nat → Node := fun m => if m = v then newNode i
      else if m = i then { s.nodes i with next := some v } else s.nodes m
    have hNv : N v = newNode i := by simp [N]
    have hNi : N i = { s.nodes i with next := some v } := by simp [N] <;> omega
    have hNo : ∀ m, m ≠ v → m ≠ i → N m = s.nodes m := by intro m h1 h2; simp [N, h1, h2]
    let s' : State := { s with nodes := N, nextId := v + 1 }.setT me (.uU4 i v)
    show Inv s'
    have hal : ∀ n, s'.alive n ↔ s.alive n ∨ n = v := by
      intro n
      by_cases e1 : n = v
      · subst e1; simp [s', State.alive, hNv, newNode]
      · by_cases e2 : n = i
        · subst e2; simp [s', State.alive, hNi, e1]
        · simp [s', State.alive, hNo n e1 e2, e1]
    have hpv : ∀ n, n ≠ v → (s'.nodes n).prev = (s.nodes n).prev := by
      intro n e1; by_cases e2 : n = i
      · subst e2; simp [s', hNi]
      · simp [s', hNo n e1 e2]
    have fld : ∀ n, n ≠ v → (s'.nodes n).hp = (s.nodes n).hp ∧ (s'.nodes n).wcnt = (s.nodes n).wcnt ∧
        (s'.nodes n).strong = (s.nodes n).strong ∧ (s'.nodes n).adv = (s.nodes n).adv := by
      intro n e1; by_cases e2 : n = i
      · subst e2; simp [s', hNi]
      · simp [s', hNo n e1 e2]
    have hnx : ∀ n, n ≠ v → n ≠ i → (s'.nodes n).next = (s.nodes n).next := by
      intro n e1 e2; simp [s', hNo n e1 e2]
    have hnxi : (s'.nodes i).next = some v := by simp [s', hNi]
    have hnv : s'.nodes v = newNode i := by simp [s', hNv]
    have hT : s'.threads = s.threads.set me (.uU4 i v) := rfl
    have G : Grow s s' i v := ⟨hal, hvlt, hpv, hnx, fun n e => (fld n e).1, fun n e => (fld n e).2.1,
      fun n e => (fld n e).2.2.1, rfl, hinx⟩
    -- nobody points (via `prev`) to `i` or to `v` in `s`
    have hnoprev : ∀ m, s.alive m → (s.nodes m).prev ≠ some i := by
      intro m hm hp; have := (h.prevS m i hm hp).1; have := himax m hm; omega
    have hlink : ∀ n, s'.alive n → n ≠ i → link s' n = link s n := by
      intro n _ hni
      unfold link
      have : linked s' n ↔ linked s n := by
        constructor
        · rintro ⟨m, hm, hp⟩
          rcases (hal m).1 hm with hm | rfl
          · rw [hpv m (fun e => hvd (e ▸ hm))] at hp; exact ⟨m, hm, hp⟩
          · rw [hnv] at hp; simp [newNode] at hp; exact absurd hp.symm hni
        · rintro ⟨m, hm, hp⟩
          exact ⟨m, (hal m).2 (Or.inl hm), by rw [hpv m (fun e => hvd (e ▸ hm))]; exact hp⟩
      by_cases hl : linked s n
      · rw [if_pos (this.2 hl), if_pos hl]
      · rw [if_neg (fun hh => hl (this.1 hh)), if_neg hl]
    have hli0 : link s i = 0 := link_zero hnoprev
    have hli1 : link s' i = 1 := link_one ((hal v).2 (Or.inr rfl)) (by rw [hnv]; rfl)
    have hlv0 : link s' v = 0 := by
      apply link_zero; intro m hm hp
      rcases (hal m).1 hm with hm | rfl
      · rw [hpv m (fun e => hvd (e ▸ hm))] at hp
        have := (h.prevS m v hm hp).1; have := hvlt m hm; omega
      · rw [hnv] at hp; simp [newNode] at hp; omega
    have hnotv : ∀ (j : Nat) (u : TS), s.threads[j]? = some u → v ∉ refs u :=
      fun j u hu hh => hvd (h.alive_of_ref hu hh)
    have hzero : ∀ f : TS → List Nat, (∀ u, ∀ n ∈ f u, n ∈ refs u) → tsum f s.threads v = 0 := by
      intro f hf; apply tsum_zero; intro u hu hh
      obtain ⟨j, hj⟩ := List.mem_iff_getElem?.1 hu
      exact hnotv j u hj (hf u v hh)
    have hw0 := hzero wtl wtl_sub_refs
    have hs0 := hzero stl stl_sub_refs
    have ha0 := hzero atl atl_sub_refs
    have hmeJ := h.not_mutex_of_not_J hme rfl
    refine inv_gen (t' := .uU4 i v) h hme ⟨by simp [s', h.noErr], rfl, hT, ?fresh, ?nextR, ?nextN,
      ?prevS, ?prevN, ?hpF, ?hW, ?hS, ?hA, ?hDr, ?hR, ?hRo, rfl, ?hL, ?hO, ?hWinJ, ?hWinT, ?hScJ,
      ?hScT, ?hScS⟩
    case fresh =>
      intro n hn ha; rcases (hal n).1 ha with ha | rfl
      · exact h.fresh n (by simp [s'] at hn; omega) ha
      · simp [s'] at hn <;> omega
    case nextR =>
      intro n q hn hq; rw [hal] at hn ⊢
      rcases hn with hn | rfl
      · by_cases e : n = i
        · subst e; rw [hnxi] at hq; simp at hq; subst hq; exact ⟨hvi, Or.inr rfl⟩
        · rw [hnx n (fun e' => hvd (e' ▸ hn)) e] at hq
          obtain ⟨a, b⟩ := h.nextR n q hn hq; exact ⟨a, Or.inl b⟩
      · rw [hnv] at hq; simp [newNode] at hq
    case nextN =>
      intro n m hn hq hm; rw [hal] at hn hm
      rcases hn with hn | rfl
      · by_cases e : n = i
        · subst e; rw [hnxi] at hq; cases hq
        · rw [hnx n (fun e' => hvd (e' ▸ hn)) e] at hq
          have := h.nextN n i hn hq hia; have := himax n hn; omega
      · rcases hm with hm | rfl
        · have := hvlt m hm; omega
        · exact Nat.le_refl _
    case prevS =>
      intro n p hn hp; rw [hal] at hn
      rcases hn with hn | rfl
      · have hnv' : n ≠ v := fun e => hvd (e ▸ hn)
        rw [hpv n hnv'] at hp
        obtain ⟨a, g, hal'⟩ := h.prevS n p hn hp
        refine ⟨a, fun q h1 h2 hq => ?_, ?_⟩
        · rcases (hal q).1 hq with hq | rfl
          · exact g q h1 h2 hq
          · have := hvlt n hn; omega
        · rcases hal' with hal' | ⟨j, tj, hj, htj, hx⟩
          · exact Or.inl ((hal p).2 (Or.inl hal'))
          · right
            have hjm : j ≠ me := fun e => hmeJ (e ▸ hj)
            exact ⟨j, tj, hj, by rw [hT, getElem?_set_ne hjm]; exact htj, hx⟩
      · rw [hnv] at hp; simp [newNode] at hp; subst hp
        refine ⟨hvi, fun q h1 h2 hq => ?_, Or.inl ((hal _).2 (Or.inl hia))⟩
        rcases (hal q).1 hq with hq | rfl
        · have := himax q hq; omega
        · omega
    case prevN =>
      intro n m hn hp hm hh; rw [hal] at hn hh
      rcases hn with hn | rfl
      · rw [hpv n (fun e => hvd (e ▸ hn))] at hp
        rcases hh with hh | rfl
        · exact h.prevN n m hn hp hm hh
        · have := hvlt n hn; omega
      · rw [hnv] at hp; simp [newNode] at hp
    case hpF =>
      intro n m hn hp hm hh; rw [hal] at hn hh
      rcases hn with hn | rfl
      · rw [(fld n (fun e => hvd (e ▸ hn))).1] at hp
        rcases hh with hh | rfl
        · exact h.hpF n m hn hp hm hh
        · have := hvlt n hn; omega
      · rw [hnv] at hp; simp [newNode] at hp
    case hW =>
      intro n hn
      rcases (hal n).1 hn with hn' | rfl
      · have hnv' : n ≠ v := fun e => hvd (e ▸ hn')
        rw [(fld n hnv').2.2.1, (fld n hnv').2.1]
        have := h.weakC n hn'
        by_cases e : n = i
        · subst e; rw [hli1]; rw [hli0] at this; simp [wtl]; omega
        · rw [hlink n hn e]; simp [wtl]; omega
      · rw [hlv0, hnv]; rw [wsum_eq, hw0]; simp [wtl, newNode, grp]
    case hS =>
      intro n kk hn hk
      rcases (hal n).1 hn with hn' | rfl
      · have hnv' : n ≠ v := fun e => hvd (e ▸ hn')
        rw [(fld n hnv').2.2.1] at hk
        have := h.strongC n kk hn' hk
        have e : List.count n [i, v] = List.count n [i] := by
          simp [List.count_cons, Ne.symm hnv']
        show _ + List.count n [i, v] ≤ _ + List.count n [i]; omega
      · rw [hnv] at hk; simp [newNode] at hk; subst hk
        rw [ssum_eq, hs0]; simp [stl, List.count_cons, Nat.ne_of_lt hvi]
    case hA =>
      intro n hn
      rcases (hal n).1 hn with hn' | rfl
      · rw [(fld n (fun e => hvd (e ▸ hn'))).2.2.2]; have := h.advC n hn'; simp [atl]; omega
      · rw [asum_eq, ha0]; simp [atl]
    case hDr =>
      intro n hn hd
      rcases (hal n).1 hn with hn' | rfl
      · have hnv' : n ≠ v := fun e => hvd (e ▸ hn')
        rw [(fld n hnv').2.2.1] at hd
        obtain ⟨h1, h2⟩ := h.dropped n hn' hd
        have hni : n ≠ i := by
          intro e; subst e; exact (h1 _ (List.mem_of_getElem? hme)).1 (by simp [stl])
        rw [hT]
        refine ⟨fun u hu => ?_, fun hnx' u hu => ?_⟩
        · rcases mem_set_cases hu with hu | rfl
          · exact h1 u hu
          · simp [stl, ctgt]; exact ⟨hni, hnv'⟩
        · rw [hnx n hnv' hni] at hnx'
          have := h.nextN n i hn' hnx' hia; have := himax n hn'; omega
      · rw [hnv] at hd; simp [newNode] at hd
    case hR =>
      intro n hn; simp [refs] at hn; rw [hal]
      rcases hn with rfl | rfl
      · exact Or.inl hia
      · exact Or.inr rfl
    case hRo => intro j u _ hu n hn; rw [hal]; exact Or.inl (h.alive_of_ref hu hn)
    case hL => exact hvi
    case hO =>
      intro j tj hne htj hinv
      cases hJ : isJ tj
      · have h7 : ∀ x, tj ≠ .dW7 x := by
          intro x hx; subst hx
          have := h.dw7_alone htj hme (Ne.symm hne); simp [refs] at this
        refine tinv_nonJ hJ h7 (fun n hna hn' => ?_) (fun n hn => h.alive_of_ref htj hn) hinv
        by_cases e1 : n = v
        · subst e1; exact absurd hna hvd
        · by_cases e2 : n = i
          · subst e2; rw [hnxi]; simp
          · rw [hnx n e1 e2]; exact hn'
      · exact tinv_J_grow h G hT hme hne htj hJ hinv
    case hWinJ => intro hm; exact absurd hm hmeJ
    case hWinT => intro j tj x w _ _ _ hw; simp [win] at hw
    case hScJ => intro st low hs; simp [scanInfo] at hs
    case hScT =>
      intro j tj st low _ htj hsc n hn
      simp [stl] at hn
      rcases hn with rfl | rfl
      · rcases h.scan j tj st low me _ htj hsc hme n (by simp [stl]) with h1 | h1 | h1
        · exact Or.inl h1
        · exact Or.inr (Or.inl h1)
        · simp [etgt] at h1
      · left
        have := h.alive_of_ref htj (scanInfo_ref' hsc); have := hvlt st this; omega
    case hScS => intro st low hs; simp [scanInfo] at hs
  · refine inv_simple h hme ?_; constructor
    all_goals sauto

end Reclamation
