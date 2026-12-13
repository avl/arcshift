import Reclamation.Defs

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

namespace Reclamation
open State

/-! ## Sums over thread lists -/

def tsum (f : TS → List Nat) (l : List TS) (n : Nat) : Nat := (l.map fun t => (f t).count n).sum

theorem wsum_eq : wsum l n = tsum wtl l n := rfl
theorem ssum_eq : ssum l n = tsum stl l n := rfl
theorem asum_eq : asum l n = tsum atl l n := rfl

theorem tsum_set (f : TS → List Nat) (l : List TS) (i : Nat) (x : TS) (n : Nat)
    (hi : i < l.length) :
    tsum f (l.set i x) n + (f l[i]).count n = tsum f l n + (f x).count n := by
  induction l generalizing i with
  | nil => simp at hi
  | cons a l ih =>
    cases i with
    | zero => simp [tsum]; omega
    | succ i =>
      simp only [List.length_cons] at hi
      have := ih i (by omega)
      simp only [tsum, List.set_cons_succ, List.map_cons, List.sum_cons,
        List.getElem_cons_succ] at this ⊢
      omega

theorem tsum_set' (f : TS → List Nat) (l : List TS) (i : Nat) (x t : TS) (n : Nat)
    (h : l[i]? = some t) :
    tsum f (l.set i x) n + (f t).count n = tsum f l n + (f x).count n := by
  have hi : i < l.length := by
    rcases Nat.lt_or_ge i l.length with h' | h'
    · exact h'
    · simp [List.getElem?_eq_none h'] at h
  have : l[i] = t := by simp [List.getElem?_eq_getElem hi] at h; exact h
  subst this
  exact tsum_set f l i x n hi

theorem tsum_append (f : TS → List Nat) (l : List TS) (x : TS) (n : Nat) :
    tsum f (l ++ [x]) n = tsum f l n + (f x).count n := by
  simp [tsum]

theorem tsum_ge_mem (f : TS → List Nat) (l : List TS) (t : TS) (n : Nat) (h : t ∈ l) :
    (f t).count n ≤ tsum f l n := by
  induction l with
  | nil => simp at h
  | cons a l ih =>
    simp only [tsum, List.map_cons, List.sum_cons] at ih ⊢
    rcases List.mem_cons.1 h with h | h
    · subst h; omega
    · have := ih h; omega

theorem tsum_ge (f : TS → List Nat) (l : List TS) (i : Nat) (t : TS) (n : Nat)
    (h : l[i]? = some t) : (f t).count n ≤ tsum f l n :=
  tsum_ge_mem f l t n (List.mem_of_getElem? h)

theorem tsum_ge2 (f : TS → List Nat) (l : List TS) (i j : Nat) (t u : TS) (n : Nat)
    (hi : l[i]? = some t) (hj : l[j]? = some u) (hij : i ≠ j) :
    (f t).count n + (f u).count n ≤ tsum f l n := by
  induction l generalizing i j with
  | nil => simp at hi
  | cons a l ih =>
    simp only [tsum, List.map_cons, List.sum_cons] at ih ⊢
    cases i with
    | zero =>
      cases j with
      | zero => exact absurd rfl hij
      | succ j =>
        simp at hi hj; subst hi
        have := tsum_ge f l j u n hj; simp only [tsum] at this; omega
    | succ i =>
      cases j with
      | zero =>
        simp at hi hj; subst hj
        have := tsum_ge f l i t n hi; simp only [tsum] at this; omega
      | succ j =>
        simp at hi hj
        have := ih i j hi hj (by omega); omega

/-! ## State simp lemmas -/

@[simp] theorem setT_nodes (s : State) (me : Nat) (t : TS) : (s.setT me t).nodes = s.nodes := rfl
@[simp] theorem setT_nextId (s : State) (me : Nat) (t : TS) : (s.setT me t).nextId = s.nextId := rfl
@[simp] theorem setT_threads (s : State) (me : Nat) (t : TS) :
    (s.setT me t).threads = s.threads.set me t := rfl
@[simp] theorem setT_mutex (s : State) (me : Nat) (t : TS) : (s.setT me t).mutex = s.mutex := rfl
@[simp] theorem setT_err (s : State) (me : Nat) (t : TS) : (s.setT me t).err = s.err := rfl
@[simp] theorem modN_nodes (s : State) (n : Nat) (f : Node → Node) (m : Nat) :
    (s.modN n f).nodes m = if m = n then f (s.nodes n) else s.nodes m := by
  simp [State.modN]; split <;> simp_all
@[simp] theorem modN_nextId (s : State) (n : Nat) (f : Node → Node) :
    (s.modN n f).nextId = s.nextId := rfl
@[simp] theorem modN_threads (s : State) (n : Nat) (f : Node → Node) :
    (s.modN n f).threads = s.threads := rfl
@[simp] theorem modN_mutex (s : State) (n : Nat) (f : Node → Node) :
    (s.modN n f).mutex = s.mutex := rfl
@[simp] theorem modN_err (s : State) (n : Nat) (f : Node → Node) : (s.modN n f).err = s.err := rfl
@[simp] theorem fault_nodes (s : State) : s.fault.nodes = s.nodes := rfl
@[simp] theorem fault_nextId (s : State) : s.fault.nextId = s.nextId := rfl
@[simp] theorem fault_threads (s : State) : s.fault.threads = s.threads := rfl
@[simp] theorem fault_mutex (s : State) : s.fault.mutex = s.mutex := rfl
@[simp] theorem fault_err (s : State) : s.fault.err = true := rfl

end Reclamation

namespace Reclamation
open State

theorem getElem?_set_eq {l : List TS} {me i : Nat} {t t' u : TS}
    (hme : l[me]? = some t) (h : (l.set me t')[i]? = some u) :
    (i = me ∧ u = t') ∨ (i ≠ me ∧ l[i]? = some u) := by
  rw [List.getElem?_set] at h
  by_cases hi : me = i
  · subst hi
    have : me < l.length := by
      rcases Nat.lt_or_ge me l.length with h' | h'
      · exact h'
      · simp [List.getElem?_eq_none h'] at hme
    simp [this] at h; exact Or.inl ⟨rfl, h.symm⟩
  · simp [hi] at h; exact Or.inr ⟨Ne.symm hi, h⟩

theorem getElem?_set_ne {l : List TS} {me i : Nat} {t' : TS} (h : i ≠ me) :
    (l.set me t')[i]? = l[i]? := by
  rw [List.getElem?_set]; simp [Ne.symm h]

theorem getElem?_set_self {l : List TS} {me : Nat} {t t' : TS} (hme : l[me]? = some t) :
    (l.set me t')[me]? = some t' := by
  have : me < l.length := by
    rcases Nat.lt_or_ge me l.length with h' | h'
    · exact h'
    · simp [List.getElem?_eq_none h'] at hme
  simp [List.getElem?_set, this]

theorem mem_set_cases {l : List TS} {me : Nat} {t' u : TS} (h : u ∈ l.set me t') :
    u ∈ l ∨ u = t' := List.mem_or_eq_of_mem_set h

theorem link_congr {s s' : State}
    (hal : ∀ n, (s'.nodes n).alive = (s.nodes n).alive)
    (hpv : ∀ n, (s'.nodes n).prev = (s.nodes n).prev) (n : Nat) : link s' n = link s n := by
  have : linked s' n ↔ linked s n := by
    simp [linked, State.alive, hal, hpv]
  unfold link; rw [show linked s' n = linked s n from propext this]

theorem link_le_one (s : State) (n : Nat) : link s n ≤ 1 := by
  unfold link; split <;> omega

theorem link_one {s : State} {n m : Nat} (hm : s.alive m) (hp : (s.nodes m).prev = some n) :
    link s n = 1 := by
  unfold link; rw [if_pos ⟨m, hm, hp⟩]

theorem link_zero {s : State} {n : Nat} (h : ∀ m, s.alive m → (s.nodes m).prev ≠ some n) :
    link s n = 0 := by
  unfold link; rw [if_neg]; rintro ⟨m, hm, hp⟩; exact h m hm hp

end Reclamation
