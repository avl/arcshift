import Reclamation.Gen

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

/-! The janitor frees a node (`jX4`). -/

namespace Reclamation
open State

theorem Inv.prev_unique {s : State} (h : Inv s) {m1 m2 p : Nat} (h1 : s.alive m1) (h2 : s.alive m2)
    (hp1 : (s.nodes m1).prev = some p) (hp2 : (s.nodes m2).prev = some p) : m1 = m2 := by
  obtain ⟨a1, g1, _⟩ := h.prevS m1 p h1 hp1
  obtain ⟨a2, g2, _⟩ := h.prevS m2 p h2 hp2
  rcases Nat.lt_trichotomy m1 m2 with h3 | h3 | h3
  · exact absurd h1 (g2 m1 a1 h3)
  · exact h3
  · exact absurd h2 (g1 m2 a2 h3)

/-- Thread-local invariants of non-janitor threads only look at `next` (and `dW7` facts). -/
theorem tinv_nonJ {s s' : State} {i : Nat} {ti : TS} (hJ : isJ ti = false)
    (h7 : ∀ x, ti ≠ .dW7 x)
    (hnx : ∀ n, s.alive n → (s.nodes n).next ≠ none → (s'.nodes n).next ≠ none)
    (hR : ∀ n ∈ refs ti, s.alive n)
    (h : TInv s i ti) : TInv s' i ti := by
  cases ti <;> simp [isJ] at hJ <;> simp only [TInv] at h ⊢ <;>
    first | exact h | trivial | exact absurd rfl (h7 _) |
      exact ⟨h.1, hnx _ (hR _ (by simp [refs])) h.2⟩

@[simp] theorem free_alive (x : Node) : (Node.free x).alive = false := rfl
@[simp] theorem free_next (x : Node) : (Node.free x).next = x.next := rfl
@[simp] theorem free_prev (x : Node) : (Node.free x).prev = x.prev := rfl
@[simp] theorem free_hp (x : Node) : (Node.free x).hp = x.hp := rfl
@[simp] theorem free_wcnt (x : Node) : (Node.free x).wcnt = x.wcnt := rfl
@[simp] theorem free_strong (x : Node) : (Node.free x).strong = x.strong := rfl
@[simp] theorem free_adv (x : Node) : (Node.free x).adv = x.adv := rfl

theorem alive_free {s : State} {z n : Nat} {me : Nat} {t : TS} :
    ((s.modN z Node.free).setT me t).alive n ↔ s.alive n ∧ n ≠ z := by
  simp only [State.alive, setT_nodes, modN_nodes]
  by_cases e : n = z <;> simp [e]

theorem nodes_free_ne {s : State} {z n : Nat} {me : Nat} {t : TS} (e : n ≠ z) :
    ((s.modN z Node.free).setT me t).nodes n = s.nodes n := by
  simp [e]

theorem link_free_le {s : State} {z n me : Nat} {t : TS} :
    link ((s.modN z Node.free).setT me t) n ≤ link s n := by
  unfold link
  by_cases h1 : linked ((s.modN z Node.free).setT me t) n
  · obtain ⟨m, hm, hp⟩ := h1
    have hm' := alive_free.1 hm
    rw [nodes_free_ne hm'.2] at hp
    rw [if_pos ⟨m, hm, by rw [nodes_free_ne hm'.2]; exact hp⟩, if_pos ⟨m, hm'.1, hp⟩]
    exact Nat.le_refl _
  · rw [if_neg h1]; exact Nat.zero_le _

theorem step_jX4 {s : State} {me c : Nat} {k : JK} {st r0 cu right : Nat} {must rdF : Option Nat}
    {seen : Bool} {z cnt : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.jX4 k st r0 cu right must rdF seen z cnt)) :
    Inv (tstep s me (.jX4 k st r0 cu right must rdF seen z cnt) c) := by
  have hz : s.alive z := h.alive_of_ref hme (by simp [refs])
  have hra : s.alive right := h.alive_of_ref hme (by simp [refs])
  have hsta : s.alive st := h.alive_of_ref hme (by simp [refs])
  obtain ⟨hd, hmust, hrdF, hzc, h0, hpos, hw1, hg0, hex⟩ := h.loc me _ hme
  have hm := hd.1
  have hzr : z < right ∧ (∀ q, z < q → q < right → ¬ s.alive q) ∧
      ∃ p, (s.nodes right).prev = some p ∧ (p = z ∨ ¬ s.alive p) := by
    rcases Nat.eq_zero_or_pos cnt with c0 | c0
    · obtain ⟨e, hrp⟩ := h0 c0
      rw [← e] at hrp
      obtain ⟨a, g, _⟩ := h.prevS right z hra hrp
      exact ⟨a, g, z, hrp, Or.inl rfl⟩
    · obtain ⟨⟨p, hp, hpd⟩, hza, hzr, hg⟩ := hpos c0
      exact ⟨hzr, hg, p, hp, Or.inr hpd⟩
  obtain ⟨hzr, hgapr, p0, hrp0, hp0⟩ := hzr
  have hrs := hd.2.2.1
  have hrz : right ≠ z := by omega
  have hsz : st ≠ z := by omega
  have hptr : ∀ n, s.alive n → (s.nodes n).prev = some z → n = right := by
    intro n hn hp
    obtain ⟨a, g, _⟩ := h.prevS n z hn hp
    rcases Nat.lt_trichotomy n right with h1 | h1 | h1
    · exact absurd hn (hgapr n a h1)
    · exact h1
    · exact absurd hra (g right hzr h1)
  have hzp : ∀ zp, (s.nodes z).prev = some zp → s.alive zp := by
    intro zp hp
    rcases (h.prevS z zp hz hp).2.2 with h1 | ⟨j, tj, hj, htj, hx⟩
    · exact h1
    · rw [hm] at hj; simp at hj; subst hj; rw [hme] at htj; simp at htj; subst htj
      simp [excRight] at hx; omega
  have hnxz : ∀ n, s.alive n → (s.nodes n).next ≠ some z := by
    intro n hn hnx
    obtain ⟨hnz, _⟩ := h.nextR n z hn hnx
    have hzr0 : z ≤ r0 := hd.2.2.2.2.2 z hz (by omega)
    have := hd.2.2.2.1 n hn (by omega)
    rw [this] at hnx; simp at hnx; omega
  have hmeT : ∀ (i : Nat) (u : TS), s.threads[i]? = some u → isJ u = true → i = me := by
    intro i u hu hJ; have := h.mutexC i u hu hJ; rw [hm] at this; simp at this; exact this.symm
  simp only [tstep, hz, ite_true]
  refine inv_gen (t' := .jX2 k st r0 cu right must rdF seen (s.nodes z).prev (cnt + 1)) h hme
    ⟨by simp [h.noErr], by simp, by simp, ?fresh, ?nextR, ?nextN, ?prevS, ?prevN,
    ?hpF, ?hW, ?hS, ?hA, ?hDr, ?hR, ?hRo, rfl, ?hL, ?hO, ?hWinJ, ?hWinT, ?hScJ, ?hScT, ?hScS⟩
  case fresh =>
    intro n hn; rw [alive_free]; intro ha; exact h.fresh n (by simpa using hn) ha.1
  case nextR =>
    intro n q hn hq; rw [alive_free] at hn ⊢; rw [nodes_free_ne hn.2] at hq
    obtain ⟨a, b⟩ := h.nextR n q hn.1 hq
    exact ⟨a, b, fun e => by subst e; exact hnxz n hn.1 hq⟩
  case nextN =>
    intro n m hn hq hm'; rw [alive_free] at hn hm'; rw [nodes_free_ne hn.2] at hq
    exact h.nextN n m hn.1 hq hm'.1
  case prevS =>
    intro n p hn hp; rw [alive_free] at hn; rw [nodes_free_ne hn.2] at hp
    obtain ⟨a, g, hal⟩ := h.prevS n p hn.1 hp
    refine ⟨a, fun q h1 h2 hq => g q h1 h2 (alive_free.1 hq).1, ?_⟩
    by_cases hpz : p = z
    · subst hpz; right
      have := hptr n hn.1 hp; subst this
      exact ⟨me, _, by simpa using hm, by rw [setT_threads, modN_threads]; exact getElem?_set_self hme,
        by simp [excRight]⟩
    · rcases hal with hal | ⟨j, tj, hj, htj, hx⟩
      · left; rw [alive_free]; exact ⟨hal, hpz⟩
      · right; rw [hm] at hj; simp at hj; subst hj; rw [hme] at htj; simp at htj; subst htj
        simp [excRight] at hx
        exact ⟨me, _, by simpa using hm, by rw [setT_threads, modN_threads]; exact getElem?_set_self hme,
          by simp [excRight, hx.2]⟩
  case prevN =>
    intro n m hn hp hm' hh; rw [alive_free] at hn hh; rw [nodes_free_ne hn.2] at hp
    exact h.prevN n m hn.1 hp hm' hh.1
  case hpF =>
    intro n m hn hp hm' hh; rw [alive_free] at hn hh; rw [nodes_free_ne hn.2] at hp
    exact h.hpF n m hn.1 hp hm' hh.1
  case hW =>
    intro n hn; rw [alive_free] at hn; obtain ⟨hn, hnz⟩ := hn
    rw [nodes_free_ne hnz]
    have hw := h.weakC n hn
    have hl := @link_free_le s z n me (.jX2 k st r0 cu right must rdF seen (s.nodes z).prev (cnt + 1))
    by_cases hzn : (s.nodes z).prev = some n
    · have l1 := link_one hz hzn
      have l0 : link ((s.modN z Node.free).setT me
          (.jX2 k st r0 cu right must rdF seen (s.nodes z).prev (cnt + 1))) n = 0 := by
        apply link_zero; intro m hm hp
        have hm' := alive_free.1 hm
        rw [nodes_free_ne hm'.2] at hp
        exact hm'.2 (h.prev_unique hm'.1 hz hp hzn)
      rw [l0]
      have : List.count n (if 0 < cnt then [z] else []) = 0 := by
        split <;> simp [Ne.symm hnz]
      simp only [wtl, hzn, List.count_append]
      simp
      omega
    · have : List.count n (Option.toList (s.nodes z).prev) = 0 := by
        rw [List.count_eq_zero]
        cases hq : (s.nodes z).prev with
        | none => simp
        | some v => simp; intro e; subst e; exact hzn hq
      have : List.count n (if 0 < cnt then [z] else []) = 0 := by
        split <;> simp [Ne.symm hnz]
      simp only [wtl, List.count_append]
      have : 0 < cnt + 1 := by omega
      simp only [this, if_true]
      omega
  case hS =>
    intro n kk hn hk; rw [alive_free] at hn; rw [nodes_free_ne hn.2] at hk
    have := h.strongC n kk hn.1 hk
    show ssum s.threads n + (jS k st).count n ≤ kk + (jS k st).count n
    omega
  case hA =>
    intro n hn; rw [alive_free] at hn; rw [nodes_free_ne hn.2]
    have := h.advC n hn.1; simp [atl]; omega
  case hDr =>
    intro n hn hdn; rw [alive_free] at hn; rw [nodes_free_ne hn.2] at hdn ⊢
    obtain ⟨h1, h2⟩ := h.dropped n hn.1 hdn
    simp only [setT_threads, modN_threads]
    refine ⟨fun u hu => ?_, fun hnx u hu => ?_⟩
    · rcases mem_set_cases hu with hu | rfl
      · exact h1 u hu
      · have := h1 _ (List.mem_of_getElem? hme); simpa [stl, ctgt] using this
    · rcases mem_set_cases hu with hu | rfl
      · exact h2 hnx u hu
      · have := h2 hnx _ (List.mem_of_getElem? hme); simpa [stl] using this
  case hR =>
    intro n hn; rw [alive_free]
    simp [refs] at hn
    rcases hn with rfl | rfl | hn
    · exact ⟨hsta, hsz⟩
    · exact ⟨hra, hrz⟩
    · exact ⟨hzp n hn, by have := (h.prevS z n hz hn).1; omega⟩
  case hRo =>
    intro i u hne hu n hn; rw [alive_free]
    refine ⟨h.alive_of_ref hu hn, ?_⟩
    rintro rfl
    obtain ⟨e1, e2, e3⟩ := hex i u hne hu
    rcases refs_just u n hn with h1 | h1 | ⟨x, h1⟩ | h1 | h1
    · exact e1 h1
    · exact e2 h1
    · exact e3 x h1
    · exact hne (hmeT i u hu h1)
    · subst h1; have := h.dw7_alone hu hme (Ne.symm hne); simp [refs] at this
  case hL =>
    refine ⟨⟨by simpa using hm, hd.2.1, hd.2.2.1, ?_, ?_, ?_⟩, hmust, hrdF, ?_, ?_, ?_⟩
    · intro q hq hqr; rw [alive_free] at hq; rw [nodes_free_ne hq.2]; exact hd.2.2.2.1 q hq.1 hqr
    · intro hr0; rw [alive_free] at hr0; rw [nodes_free_ne hsz]; exact hd.2.2.2.2.1 hr0.1
    · intro q hq hqs; exact hd.2.2.2.2.2 q (alive_free.1 hq).1 hqs
    · intro z' hz'; have := (h.prevS z z' hz hz').1; omega
    · intro hc; omega
    · intro _
      refine ⟨⟨p0, by rw [nodes_free_ne hrz]; exact hrp0, ?_⟩, ?_⟩
      · rw [alive_free]; rcases hp0 with rfl | hd'
        · simp
        · exact fun hh => hd' hh.1
      · cases hq : (s.nodes z).prev with
        | none =>
          intro q hqr hqa; rw [alive_free] at hqa
          rcases Nat.lt_trichotomy q z with h1 | h1 | h1
          · exact h.prevN z q hz hq h1 hqa.1
          · exact hqa.2 h1
          · exact hgapr q h1 hqr hqa.1
        | some zp =>
          obtain ⟨a, g, _⟩ := h.prevS z zp hz hq
          refine ⟨alive_free.2 ⟨hzp zp hq, by omega⟩, by omega, ?_⟩
          intro q h1 h2 hqa; rw [alive_free] at hqa
          rcases Nat.lt_trichotomy q z with h3 | h3 | h3
          · exact g q h1 h3 hqa.1
          · exact hqa.2 h3
          · exact hgapr q h3 h2 hqa.1
  case hO =>
    intro i ti hne hti hinv
    have hJ : isJ ti = false := by
      cases hh : isJ ti
      · rfl
      · exact absurd (hmeT i ti hti hh) hne
    have h7 : ∀ x, ti ≠ .dW7 x := by
      intro x hx; subst hx
      have := h.dw7_alone hti hme (Ne.symm hne); simp [refs] at this
    exact tinv_nonJ hJ h7 (fun n _ => by by_cases e : n = z <;> simp [e]) (fun n hn => h.alive_of_ref hti hn) hinv
  case hWinJ =>
    intro _ i ti x v hne hti hw hv
    have := h.winP me _ i ti x v hm hme hti hw hv
    exact this
  case hWinT =>
    intro j tj x v _ _ _ hw; simp [win] at hw
  case hScJ =>
    intro st' low hsc i ti hne hti n hn
    exact h.scan me _ st' low i ti hme (by cases seen <;> simp [scanInfo] at hsc ⊢; exact hsc) hti n hn
  case hScT =>
    exact scT_of h hme (fun n hn => by simpa [stl] using hn) rfl rfl
  case hScS =>
    intro st' low hsc n hn; exact Or.inl (J_stl_scan rfl hsc n hn)

end Reclamation
