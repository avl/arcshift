import Reclamation.StepsB

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

namespace Reclamation
open State

theorem scanInfo_ref {t : TS} {st low : Nat} (h : scanInfo t = some (st, low)) : st ∈ refs t := by
  cases t <;> simp [scanInfo] at h <;> (repeat' split at h) <;> simp_all [refs]

theorem step_sReload {s : State} {me c : Nat} {k : Kont} {a b : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.sReload k a b)) :
    Inv (tstep s me (.sReload k a b) c) := by
  have ha : s.alive a := h.alive_of_ref hme (by simp [refs])
  have hb : s.alive b := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  simp only [tstep, hb, ite_true]
  split
  · refine inv_simple h hme ?_; constructor
    sauto
  · rename_i hnx
    have hmeJ := h.not_mutex_of_not_J hme rfl
    refine inv_local h hme ⟨?hW, ?hS, ?hA, ?hsN, ?hcN, ?hsE, ?hR, rfl, fun hm => absurd hm hmeJ,
      ?hL, hO_local h hme ?hc ?h7 ?hd, fun hm => absurd hm hmeJ, ?hWinT, ?hScJ, ?hScT, ?hScS⟩
    case hScT =>
      intro j tj st low _ htj hsc n hn
      simp only [stl, List.mem_cons, List.not_mem_nil, or_false] at hn
      rcases hn with rfl | rfl
      · rcases h.scan j tj st low me _ htj hsc hme n (by simp [stl]) with h1 | h1 | h1
        · exact Or.inl h1
        · exact Or.inr (Or.inl h1)
        · simp [etgt] at h1; omega
      · have hst := h.alive_of_ref htj (scanInfo_ref hsc)
        exact Or.inl (h.nextN _ _ hb hnx hst)
    all_goals sauto

/-- During the delete phase no window can point strictly below the janitor's start. -/
theorem del_nowin {s : State} (h : Inv s) {me st r0 right i v : Nat}
    (hd : delOK s me st r0 right) (hi : s.alive i) (hv : (s.nodes i).next = some v)
    (hvst : v < st) : False := by
  obtain ⟨_, _, _, hA, _, hF⟩ := hd
  obtain ⟨hiv, hva⟩ := h.nextR i v hi hv
  have hir := hF i hi (by omega)
  rcases Nat.lt_or_ge i r0 with h1 | h1
  · rw [hA i hi h1] at hv; simp at hv; omega
  · have := hF v hva hvst; omega

/-- During the first loop, a window pointing strictly below the start lies left of the
fixed region. -/
theorem f_nowin {s : State} (h : Inv s) {st r0 lo i v : Nat} (hsta : s.alive st)
    (hp : (s.nodes st).prev = some r0) (hfx : fixedFrom s st lo r0)
    (hi : s.alive i) (hv : (s.nodes i).next = some v) (hvst : v < st) : i < lo := by
  obtain ⟨hiv, hva⟩ := h.nextR i v hi hv
  obtain ⟨hr0, hgap, _⟩ := h.prevS st r0 hsta hp
  by_cases hl : i < lo
  · exact hl
  · exfalso
    rcases Nat.lt_trichotomy i r0 with h1 | h1 | h1
    · rw [hfx i hi (by omega) h1] at hv; simp at hv; omega
    · exact hgap v (by omega) hvst hva
    · exact hgap i h1 (by omega) hi

theorem Inv.win_protect {s : State} (h : Inv s) {j : Nat} {tj : TS} (hj : s.mutex = some j)
    (htj : s.threads[j]? = some tj) {i v : Nat} (hi : s.alive i)
    (hv : (s.nodes i).next = some v) (hvst : v < jstart tj) : protect tj i v := by
  obtain ⟨tj', htj', hJ⟩ := h.mutexI j hj
  rw [htj] at htj'; simp at htj'; subst htj'
  have hst := h.alive_of_ref htj (jstart_mem_refs hJ)
  have hl := h.loc j _ htj
  cases tj <;> simp [isJ] at hJ <;> simp only [TInv, fOK, protect, jstart] at hl hst hvst ⊢
  all_goals first
    | trivial
    | (left; exact f_nowin h hst hl.1.2.1 hl.2.1 hi hv hvst)
    | (left; exact Nat.le_of_lt (f_nowin h hst hl.1.2.1 hl.2.1 hi hv hvst))
    | (exfalso; exact del_nowin h hl.1 hi hv hvst)

theorem Inv.jx4_lt {s : State} (h : Inv s) {j : Nat} {k : JK} {st r0 cur right : Nat}
    {must rdF : Option Nat} {seen : Bool} {z cnt : Nat}
    (hj : s.threads[j]? = some (.jX4 k st r0 cur right must rdF seen z cnt))
    (hl : TInv s j (.jX4 k st r0 cur right must rdF seen z cnt)) : z < st := by
  have hra : s.alive right := h.alive_of_ref hj (by simp [refs])
  obtain ⟨hd, _, _, hzc, h0, hpos, _⟩ := hl
  have hrs := hd.2.2.1
  rcases Nat.eq_zero_or_pos cnt with c0 | c0
  · obtain ⟨rfl, hp⟩ := h0 c0
    have := (h.prevS right z hra hp).1; omega
  · have := (hpos c0).2.2.1; omega

theorem step_aReload {s : State} {me c : Nat} {k : Kont} {a i : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.aReload k a i)) :
    Inv (tstep s me (.aReload k a i) c) := by
  have ha : s.alive a := h.alive_of_ref hme (by simp [refs])
  have hi : s.alive i := h.alive_of_ref hme (by simp [refs])
  have hl := h.loc me _ hme; simp only [TInv] at hl
  simp only [tstep, hi, ite_true]
  split
  · rename_i v hv
    obtain ⟨hiv, hva⟩ := h.nextR i v hi hv
    have hmeJ := h.not_mutex_of_not_J hme rfl
    refine inv_local h hme ⟨?hW, ?hS, ?hA, ?hsN, ?hcN, ?hsE, ?hR, rfl, fun hm => absurd hm hmeJ,
      ?hL, hO_gen (t' := .aIncWeak k a i v) h hme (by simp) (by simp) (fun _ => rfl) (fun _ => rfl) (fun _ => rfl)
        (fun _ => rfl) (by simp) ?hcreep (by simp),
      fun hm => absurd hm hmeJ, ?hWinT, ?hScJ, ?hScT, ?hScS⟩
    case hcreep =>
      intro i' k' st r0 cur right must rdF seen z cnt hne hti hinv hz
      rcases hz with hz | hz | ⟨x, hz⟩
      · exact Or.inl (by simpa [wtl] using hz)
      · exact Or.inr (Or.inl (by simpa [stl] using hz))
      · simp only [win, Option.some.injEq, Prod.mk.injEq] at hz
        obtain ⟨_, hvz⟩ := hz; subst hvz
        exact absurd (del_nowin h hinv.1 hi hv (h.jx4_lt hti hinv)) id
    case hWinT =>
      intro j tj x w hjne hj htj hw hlt
      simp only [win, Option.some.injEq, Prod.mk.injEq] at hw
      obtain ⟨rfl, rfl⟩ := hw
      exact h.win_protect hj htj hi hv hlt
    case hScT =>
      intro j tj st low _ htj hsc n hn
      rcases h.scan j tj st low me _ htj hsc hme n (by simpa [stl] using hn) with h1 | h1 | h1
      · exact Or.inl h1
      · exact Or.inr (Or.inl h1)
      · simp [etgt] at h1
    all_goals sauto
  · exact absurd (by assumption) hl.2

end Reclamation
