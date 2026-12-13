import Reclamation.StepsD

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

namespace Reclamation
open State

theorem step_idle_op {s : State} {me c hh : Nat} (h : Inv s) (hme : s.threads[me]? = some (.idle hh))
    (hc : c ≤ 2) : Inv (tstep s me (.idle hh) c) := by
  have hx : s.alive hh := h.alive_of_ref hme (by simp [refs])
  simp only [tstep, hx, ite_true]
  rcases (by omega : c = 0 ∨ c = 1 ∨ c = 2) with rfl | rfl | rfl
  all_goals (simp only; refine inv_simple h hme ?_; constructor)
  all_goals sauto

theorem step_jR1_some {s : State} {me c : Nat} {k : JK} {st r0 right : Nat} {rdF : Option Nat}
    {seen : Bool} {z : Nat} (h : Inv s)
    (hme : s.threads[me]? = some (.jR1 k st r0 right rdF seen (some z))) :
    Inv (tstep s me (.jR1 k st r0 right rdF seen (some z)) c) := by
  have hra : s.alive right := h.alive_of_ref hme (by simp [refs])
  obtain ⟨hd, hg, hz⟩ := h.loc me _ hme
  have hm := hd.1
  simp only [tstep, hra, ite_true]
  refine inv_jlocal h hme ⟨rfl, rfl, fun _ => Nat.le_refl _, rfl, ?_, rfl, ?_, ?_, ?_, ?_⟩
  · intro n hn; exact h.alive_of_ref hme (by simpa [refs] using hn)
  · apply tinv_setT (by simp) (by simp)
    exact ⟨hd, hg, hz, fun hh => by cases hh⟩
  · jcreep
  · exact winJ_of h hme hm rfl (fun _ _ _ _ _ _ _ _ _ _ hp => hp)
  · apply scJ_of h hme
    intro st' low hsc
    refine ⟨low, ?_, fun n _ h1 h2 => absurd h2 (by omega)⟩
    cases seen <;> simp [scanInfo] at hsc ⊢; exact hsc

end Reclamation
