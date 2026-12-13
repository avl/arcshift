import Reclamation.Lemmas

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

namespace Reclamation
open State

/-- Thread-local invariants only depend on node structure, except for a few counter facts
(of `jX4`, `jR2`, `dW7`) and the thread list (in `jX4` and `dW7`). -/
theorem tinv_frame {s s' : State} {i : Nat} {ti : TS}
    (hal : ∀ n, (s'.nodes n).alive = (s.nodes n).alive)
    (hnx : ∀ n, (s'.nodes n).next = (s.nodes n).next)
    (hpv : ∀ n, (s'.nodes n).prev = (s.nodes n).prev)
    (hM : s'.mutex = s.mutex)
    (hx4 : ∀ k st r0 cur right must rdF seen z cnt,
      ti = .jX4 k st r0 cur right must rdF seen z cnt →
      (s.nodes z).wcnt ≤ 1 → grp (s.nodes z).strong = 0 → excl s i z →
      (s'.nodes z).wcnt ≤ 1 ∧ grp (s'.nodes z).strong = 0 ∧ excl s' i z)
    (hr2 : ∀ k st r0 right rdF seen,
      ti = .jR2 k st r0 right rdF seen none → (s.nodes right).hp = false →
      (s'.nodes right).hp = false)
    (hw7 : ∀ x, ti = .dW7 x → (s.nodes x).wcnt = 0 →
      (∀ j : Nat, j ≠ i → s.threads[j]? ≠ some (.dW7 x)) →
      (s'.nodes x).wcnt = 0 ∧ ∀ j : Nat, j ≠ i → s'.threads[j]? ≠ some (.dW7 x))
    (h : TInv s i ti) : TInv s' i ti := by
  have hA : ∀ n, s'.alive n ↔ s.alive n := by intro n; simp [State.alive, hal]
  cases ti <;> simp only [TInv, fOK, fixedFrom, rdOK, delOK, gapOK, State.alive, hal, hnx, hpv,
    hM] at h ⊢ <;> try exact h
  case jX4 k st r0 cur right must rdF seen z cnt =>
    obtain ⟨h1, h2, h3, h4, h5, h6, h7, h8, h9⟩ := h
    have := hx4 k st r0 cur right must rdF seen z cnt rfl h7 h8 h9
    exact ⟨h1, h2, h3, h4, h5, h6, this.1, this.2.1, this.2.2⟩
  case jR2 k st r0 right rdF seen np =>
    obtain ⟨h1, h2, h3, h4⟩ := h
    refine ⟨h1, h2, h3, ?_⟩
    intro hnp; subst hnp
    exact hr2 k st r0 right rdF seen rfl (h4 rfl)
  case dW7 x =>
    obtain ⟨h1, h2, h3⟩ := h
    have := hw7 x rfl h1 h3
    exact ⟨this.1, h2, this.2⟩

end Reclamation
