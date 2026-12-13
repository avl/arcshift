import Reclamation.StepsF

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

namespace Reclamation
open State

theorem step_dW7 {s : State} {me c x : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.dW7 x)) : Inv (tstep s me (.dW7 x) c) := by
  have hx : s.alive x := h.alive_of_ref hme (by simp [refs])
  obtain ⟨hw0, honly, huniq⟩ := h.loc me _ hme
  have hnone : ∀ n, ((s.modN x Node.free).setT me .done).alive n → False := by
    intro n hn; rw [alive_free] at hn; exact hn.2 (honly n hn.1)
  have hdone : ∀ i u, i ≠ me → s.threads[i]? = some u → u = .done := by
    intro i u hne hu; exact refs_nil (h.dw7_alone hme hu hne)
  simp only [tstep, hx, ite_true]
  refine inv_gen (t' := .done) h hme ⟨by simp [h.noErr], by simp, by simp, ?_, ?_, ?_, ?_, ?_, ?_,
    ?_, ?_, ?_, ?_, ?_, ?_, rfl, trivial, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro n _ hn; exact hnone n hn
  · intro n q hn; exact absurd hn (hnone n)
  · intro n m hn; exact absurd hn (hnone n)
  · intro n p hn; exact absurd hn (hnone n)
  · intro n m hn; exact absurd hn (hnone n)
  · intro n m hn; exact absurd hn (hnone n)
  · intro n hn; exact absurd hn (hnone n)
  · intro n k hn; exact absurd hn (hnone n)
  · intro n hn; exact absurd hn (hnone n)
  · intro n hn; exact absurd hn (hnone n)
  · intro n hn; simp [refs] at hn
  · intro i u hne hu n hn; rw [hdone i u hne hu] at hn; simp [refs] at hn
  · intro i ti hne hti _; rw [hdone i ti hne hti]; trivial
  · intro hm; have := h.not_mutex_of_not_J hme rfl; exact absurd hm this
  · intro j tj x v _ _ _ hw; simp [win] at hw
  · intro st low hs; simp [scanInfo] at hs
  · intro j tj st low _ _ _ n hn; simp [stl] at hn
  · intro st low hs; simp [scanInfo] at hs

end Reclamation
