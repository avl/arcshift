import Reclamation.Model

/-!
# Ghost accounting and the inductive invariant

For every thread state we define which reference counts it "owns":

* `wtl t` – the weak-count units owned by `t` (a list, with multiplicity),
* `stl t` – the strong-count units owned by `t`,
* `atl t` – the `advance_count` units owned by `t`,

and `refs t`, the nodes that `t` may dereference in its future steps.
-/

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

namespace Reclamation
open State

def primW (k : Kont) (a : Nat) : List Nat := if k = .dropWeak then [a] else []
def primS (k : Kont) (a : Nat) : List Nat := if k = .dropWeak then [] else [a]
def jW (k : JK) (s : Nat) : List Nat := if k = .dropWeak then [s] else []
def jS (k : JK) (s : Nat) : List Nat := if k = .dropWeak then [] else [s]
def adv1 (a i : Nat) : List Nat := if i = a then [] else [i]

/-- weak-count units owned by a thread -/
def wtl : TS → List Nat
  | .idle _ => []
  | .done => []
  | .aLoad k a i => primW k a ++ adv1 a i
  | .aIncAdv k a i => primW k a ++ adv1 a i
  | .aReload k a i => primW k a ++ adv1 a i
  | .aIncWeak k a i _ => primW k a ++ adv1 a i
  | .aDecAdv k a i v => primW k a ++ adv1 a i ++ [v]
  | .aDecWeak k a i v => primW k a ++ adv1 a i ++ [v]
  | .sLoad _ _ b => [b]
  | .sIncWeak _ _ b => [b]
  | .sCas _ _ b _ pre => if pre then [b, b] else [b]
  | .sUndo _ _ b _ => [b, b]
  | .sReload _ _ b => [b]
  | .sFailDecStrong _ _ b => [b]
  | .sFailDecWeak _ _ b => [b, b]
  | .sDecWeakB _ _ b => [b]
  | .sDecStrongA _ _ _ => []
  | .sDecWeakA _ a _ => [a]
  | .wDecWeakA a b => [a, b]
  | .jAcq k s => jW k s
  | .jF1 k s _ _ _ _ => jW k s
  | .jF2 k s _ _ _ _ => jW k s
  | .jF3 k s _ _ _ _ _ => jW k s
  | .jF4 k s _ _ _ _ _ => jW k s
  | .jX2 k s _ _ _ _ _ _ x cnt => jW k s ++ (if 0 < cnt then x.toList else [])
  | .jX4 k s _ _ _ _ _ _ z cnt => jW k s ++ (if 0 < cnt then [z] else [])
  | .jR1 k s _ _ _ _ np => jW k s ++ np.toList
  | .jR2 k s _ _ _ _ np => jW k s ++ np.toList
  | .jR3 k s _ _ _ _ => jW k s
  | .jE k s _ _ _ _ _ _ => jW k s
  | .jEnd k s _ => jW k s
  | .dW2 s _ => [s]
  | .dW3 s _ _ => [s]
  | .dW4 s _ _ => [s]
  | .dW5 s _ => [s]
  | .dW6 s _ => [s]
  | .dW7 _ => []
  | .uU1 _ => []
  | .uU2 _ => []
  | .uU3 i => [i]
  | .uU3f i => [i]
  | .uU4 _ _ => []
  | .uU5 _ _ => []
  | .uU7 i _ => [i]
  | .pP1 _ => []

/-- strong-count units owned by a thread -/
def stl : TS → List Nat
  | .idle h => [h]
  | .done => []
  | .aLoad k a _ => primS k a
  | .aIncAdv k a _ => primS k a
  | .aReload k a _ => primS k a
  | .aIncWeak k a _ _ => primS k a
  | .aDecAdv k a _ _ => primS k a
  | .aDecWeak k a _ _ => primS k a
  | .sLoad _ a _ => [a]
  | .sIncWeak _ a _ => [a]
  | .sCas _ a _ _ _ => [a]
  | .sUndo _ a _ _ => [a]
  | .sReload _ a b => [a, b]
  | .sFailDecStrong _ a b => [a, b]
  | .sFailDecWeak _ a _ => [a]
  | .sDecWeakB _ a b => [a, b]
  | .sDecStrongA _ a b => [a, b]
  | .sDecWeakA _ _ b => [b]
  | .wDecWeakA _ _ => []
  | .jAcq k s => jS k s
  | .jF1 k s _ _ _ _ => jS k s
  | .jF2 k s _ _ _ _ => jS k s
  | .jF3 k s _ _ _ _ _ => jS k s
  | .jF4 k s _ _ _ _ _ => jS k s
  | .jX2 k s _ _ _ _ _ _ _ _ => jS k s
  | .jX4 k s _ _ _ _ _ _ _ _ => jS k s
  | .jR1 k s _ _ _ _ _ => jS k s
  | .jR2 k s _ _ _ _ _ => jS k s
  | .jR3 k s _ _ _ _ => jS k s
  | .jE k s _ _ _ _ _ _ => jS k s
  | .jEnd k s _ => jS k s
  | .dW2 _ _ => []
  | .dW3 _ _ _ => []
  | .dW4 _ _ _ => []
  | .dW5 _ _ => []
  | .dW6 _ _ => []
  | .dW7 _ => []
  | .uU1 i => [i]
  | .uU2 i => [i]
  | .uU3 i => [i]
  | .uU3f i => [i]
  | .uU4 i v => [i, v]
  | .uU5 i v => [i, v]
  | .uU7 _ v => [v]
  | .pP1 r => [r]

/-- `advance_count` units owned by a thread -/
def atl : TS → List Nat
  | .aReload _ _ i => [i]
  | .aIncWeak _ _ i _ => [i]
  | .aDecAdv _ _ i _ => [i]
  | _ => []

/-- Nodes the thread may dereference. -/
def refs : TS → List Nat
  | .idle h => [h]
  | .done => []
  | .aLoad _ a i => [a, i]
  | .aIncAdv _ a i => [a, i]
  | .aReload _ a i => [a, i]
  | .aIncWeak _ a i v => [a, i, v]
  | .aDecAdv _ a i v => [a, i, v]
  | .aDecWeak _ a i v => [a, i, v]
  | .sLoad _ a b => [a, b]
  | .sIncWeak _ a b => [a, b]
  | .sCas _ a b _ _ => [a, b]
  | .sUndo _ a b _ => [a, b]
  | .sReload _ a b => [a, b]
  | .sFailDecStrong _ a b => [a, b]
  | .sFailDecWeak _ a b => [a, b]
  | .sDecWeakB _ a b => [a, b]
  | .sDecStrongA _ a b => [a, b]
  | .sDecWeakA _ a b => [a, b]
  | .wDecWeakA a b => [a, b]
  | .jAcq _ s => [s]
  | .jF1 _ s r0 c _ _ => [s, r0, c]
  | .jF2 _ s r0 c _ _ => [s, r0, c]
  | .jF3 _ s r0 c p _ _ => [s, r0, c, p]
  | .jF4 _ s r0 c p _ _ => [s, r0, c, p]
  | .jX2 _ s _ _ right _ _ _ x _ => [s, right] ++ x.toList
  | .jX4 _ s _ _ right _ _ _ z _ => [s, right, z]
  | .jR1 _ s _ right _ _ np => [s, right] ++ np.toList
  | .jR2 _ s _ right _ _ np => [s, right] ++ np.toList
  | .jR3 _ s _ right _ _ => [s, right]
  | .jE _ s _ cur right _ _ _ => [s, cur, right]
  | .jEnd _ s _ => [s]
  | .dW2 s _ => [s]
  | .dW3 s _ _ => [s]
  | .dW4 s _ _ => [s]
  | .dW5 s _ => [s]
  | .dW6 s _ => [s]
  | .dW7 s => [s]
  | .uU1 i => [i]
  | .uU2 i => [i]
  | .uU3 i => [i]
  | .uU3f i => [i]
  | .uU4 i v => [i, v]
  | .uU5 i v => [i, v]
  | .uU7 i v => [i, v]
  | .pP1 r => [r]

/-- Is this the state of a janitor past its lock acquisition? -/
def isJ : TS → Bool
  | .jF1 .. | .jF2 .. | .jF3 .. | .jF4 .. | .jX2 .. | .jX4 .. | .jR1 .. | .jR2 ..
  | .jR3 .. | .jE .. | .jEnd .. => true
  | _ => false

/-- The janitor's start node. -/
def jstart : TS → Nat
  | .jF1 _ s .. | .jF2 _ s .. | .jF3 _ s .. | .jF4 _ s .. | .jX2 _ s .. | .jX4 _ s ..
  | .jR1 _ s .. | .jR2 _ s .. | .jR3 _ s .. | .jE _ s .. | .jEnd _ s .. => s
  | _ => 0

/-- A janitor whose `right` node currently has a `prev` pointer to a freed node. -/
def excRight : TS → Option Nat
  | .jX2 _ _ _ _ right _ _ _ _ cnt => if 0 < cnt then some right else none
  | .jX4 _ _ _ _ right _ _ _ _ cnt => if 0 < cnt then some right else none
  | .jR1 _ _ _ right _ _ _ => some right
  | .jR2 _ _ _ right _ _ _ => some right
  | _ => none

/-- A thread about to CAS the strong count of `b` (inside `do_advance_strong`'s closure). -/
def ctgt : TS → Option Nat
  | .sLoad _ _ b | .sIncWeak _ _ b | .sCas _ _ b _ _ | .sUndo _ _ b _ => some b
  | _ => none

/-- A thread holding a strong ref on `b` that it is about to give back (the "new next
appeared" race). -/
def etgt : TS → Option Nat
  | .sReload _ _ b | .sFailDecStrong _ _ b => some b
  | _ => none

/-- A thread between `next.load()` (after `advance_count.fetch_add`) and
`next.weak_count.fetch_add`: `(item, next)`. -/
def win : TS → Option (Nat × Nat)
  | .aIncWeak _ _ i v => some (i, v)
  | _ => none

/-- What the active janitor guarantees to a thread in its `advance_count` window. -/
def protect : TS → Nat → Nat → Prop
  | .jF1 _ _ _ c rd _, x, v => x < c ∨ ∃ r, rd = some r ∧ r ≤ v
  | .jF2 _ _ _ c rd _, x, v => x < c ∨ ∃ r, rd = some r ∧ r ≤ v
  | .jF3 _ _ _ c _ rd _, x, v => x < c ∨ ∃ r, rd = some r ∧ r ≤ v
  | .jF4 _ _ _ _ p rd _, x, v => x ≤ p ∨ ∃ r, rd = some r ∧ r ≤ v
  | .jX2 _ _ _ _ _ _ rdF _ _ _, _, v => ∃ r, rdF = some r ∧ r ≤ v
  | .jX4 _ _ _ _ _ _ rdF _ _ _, _, v => ∃ r, rdF = some r ∧ r ≤ v
  | .jR1 _ _ _ _ rdF _ _, _, v => ∃ r, rdF = some r ∧ r ≤ v
  | .jR2 _ _ _ _ rdF _ _, _, v => ∃ r, rdF = some r ∧ r ≤ v
  | .jR3 _ _ _ _ rdF _, _, v => ∃ r, rdF = some r ∧ r ≤ v
  | .jE _ _ _ _ _ _ rdF _, _, v => ∃ r, rdF = some r ∧ r ≤ v
  | _, _, _ => True

/-- The strong-ref scan of a janitor (that has seen no strong refs yet), or of `do_drop_weak`
after its janitor reported `NoStrongRefsExist`: `(start, low)` means every strong ref is
at a node `≥ start` or `< low` (or is about to be given back). -/
def scanInfo : TS → Option (Nat × Nat)
  | .jF1 _ s _ c _ false => some (s, c + 1)
  | .jF2 _ s _ c _ false => some (s, c)
  | .jF3 _ s _ c _ _ false => some (s, c)
  | .jF4 _ s _ c _ _ false => some (s, c)
  | .jX2 _ s _ _ _ _ _ false _ _ => some (s, 0)
  | .jX4 _ s _ _ _ _ _ false _ _ => some (s, 0)
  | .jR1 _ s _ _ _ false _ => some (s, 0)
  | .jR2 _ s _ _ _ false _ => some (s, 0)
  | .jR3 _ s _ _ _ false => some (s, 0)
  | .jE _ s _ _ _ _ _ false => some (s, 0)
  | .jEnd _ s false => some (s, 0)
  | .dW2 s .noStrong => some (s, 0)
  | .dW3 s .noStrong _ => some (s, 0)
  | .dW4 s .noStrong _ => some (s, 0)
  | .dW5 s _ => some (s, 0)
  | _ => none

/-- `1` if the strong count is a live count `> 0` (it then owns one weak unit). -/
def grp : Option Nat → Nat
  | some (_ + 1) => 1
  | _ => 0

def wsum (l : List TS) (n : Nat) : Nat := (l.map fun t => (wtl t).count n).sum
def ssum (l : List TS) (n : Nat) : Nat := (l.map fun t => (stl t).count n).sum
def asum (l : List TS) (n : Nat) : Nat := (l.map fun t => (atl t).count n).sum

/-- Some live node's `prev` points at `n` (and so owns one weak unit of `n`). -/
def linked (s : State) (n : Nat) : Prop := ∃ m, s.alive m ∧ (s.nodes m).prev = some n

open Classical in
noncomputable def link (s : State) (n : Nat) : Nat := if linked s n then 1 else 0

def jexc (s : State) (n : Nat) : Prop :=
  ∃ (j : Nat) (t : TS), s.mutex = some j ∧ s.threads[j]? = some t ∧ excRight t = some n

def fixedFrom (s : State) (st lo r0 : Nat) : Prop :=
  ∀ q, s.alive q → lo ≤ q → q < r0 → (s.nodes q).next = some st

def rdOK (s : State) (c r0 : Nat) (rd : Option Nat) : Prop :=
  ∀ r, rd = some r → c < r ∧ r ≤ r0 ∧ s.alive r

def fOK (s : State) (me st r0 c : Nat) : Prop :=
  s.mutex = some me ∧ (s.nodes st).prev = some r0 ∧ c ≤ r0 ∧ r0 < st

def delOK (s : State) (me st r0 right : Nat) : Prop :=
  s.mutex = some me ∧ r0 < st ∧ right ≤ st ∧
  (∀ q, s.alive q → q < r0 → (s.nodes q).next = some st) ∧
  (s.alive r0 → (s.nodes st).prev = some r0) ∧
  (∀ q, s.alive q → q < st → q ≤ r0)

def gapOK (s : State) (right : Nat) (x : Option Nat) : Prop :=
  (∃ p, (s.nodes right).prev = some p ∧ ¬ s.alive p) ∧
  match x with
  | none => ∀ q, q < right → ¬ s.alive q
  | some z => s.alive z ∧ z < right ∧ ∀ q, z < q → q < right → ¬ s.alive q

/-- No other thread owns anything of, or is about to take a weak ref on, node `z`. -/
def excl (s : State) (me z : Nat) : Prop :=
  ∀ (j : Nat) (t : TS), j ≠ me → s.threads[j]? = some t →
    z ∉ wtl t ∧ z ∉ stl t ∧ ∀ x, win t ≠ some (x, z)

/-- Thread-local invariant of thread `me` in state `t`. -/
def TInv (s : State) (me : Nat) : TS → Prop
  | .aLoad _ a i => a ≤ i
  | .aIncAdv _ a i => a ≤ i ∧ (s.nodes i).next ≠ none
  | .aReload _ a i => a ≤ i ∧ (s.nodes i).next ≠ none
  | .aIncWeak _ a i v => a ≤ i ∧ i < v
  | .aDecAdv _ a i v => a ≤ i ∧ i < v
  | .aDecWeak _ a i v => a < i ∧ i < v
  | .sLoad k a b => k ≠ .dropWeak ∧ a < b
  | .sIncWeak k a b => k ≠ .dropWeak ∧ a < b
  | .sCas k a b bs pre => k ≠ .dropWeak ∧ a < b ∧ (pre = true ↔ bs = 0)
  | .sUndo k a b _ => k ≠ .dropWeak ∧ a < b
  | .sReload k a b => k ≠ .dropWeak ∧ a < b
  | .sFailDecStrong k a b => k ≠ .dropWeak ∧ a < b
  | .sFailDecWeak k a b => k ≠ .dropWeak ∧ a < b
  | .sDecWeakB k a b => k ≠ .dropWeak ∧ a < b
  | .sDecStrongA k a b => k ≠ .dropWeak ∧ a < b
  | .sDecWeakA k a b => k ≠ .dropWeak ∧ a < b
  | .wDecWeakA a b => a < b
  | .jF1 _ st r0 c rd _ => fOK s me st r0 c ∧ fixedFrom s st c r0 ∧ rdOK s c r0 rd
  | .jF2 _ st r0 c rd _ => fOK s me st r0 c ∧ fixedFrom s st c r0 ∧ rdOK s c r0 rd
  | .jF3 _ st r0 c p rd _ =>
      fOK s me st r0 c ∧ fixedFrom s st c r0 ∧ rdOK s c r0 rd ∧ (s.nodes c).prev = some p
  | .jF4 _ st r0 c p rd _ =>
      fOK s me st r0 c ∧ fixedFrom s st p r0 ∧ rdOK s c r0 rd ∧ (s.nodes c).prev = some p
  | .jX2 _ st r0 cur right must rdF _ x cnt =>
      delOK s me st r0 right ∧ must = none ∧ (∀ r, rdF = some r → cur < r) ∧
      (∀ z, x = some z → z ≤ cur) ∧
      (cnt = 0 → x = some cur ∧ (s.nodes right).prev = some cur) ∧
      (0 < cnt → gapOK s right x)
  | .jX4 _ st r0 cur right must rdF _ z cnt =>
      delOK s me st r0 right ∧ must = none ∧ (∀ r, rdF = some r → cur < r) ∧ z ≤ cur ∧
      (cnt = 0 → z = cur ∧ (s.nodes right).prev = some cur) ∧
      (0 < cnt → gapOK s right (some z)) ∧
      (s.nodes z).wcnt ≤ 1 ∧ grp (s.nodes z).strong = 0 ∧ excl s me z
  | .jR1 _ st r0 right rdF _ np =>
      delOK s me st r0 right ∧ gapOK s right np ∧ (∀ r z, rdF = some r → np = some z → z < r)
  | .jR2 _ st r0 right rdF _ np =>
      delOK s me st r0 right ∧ gapOK s right np ∧ (∀ r z, rdF = some r → np = some z → z < r) ∧
      (np = none → (s.nodes right).hp = false)
  | .jR3 _ st r0 right rdF _ => delOK s me st r0 right ∧ (∀ r, rdF = some r → right < r)
  | .jE _ st r0 cur right must rdF _ =>
      delOK s me st r0 right ∧ (s.nodes right).prev = some cur ∧
      (∀ m, must = some m → rdF = some m ∧ s.alive m ∧ m < cur) ∧
      (must = none → ∀ r, rdF = some r → cur ≤ r)
  | .jEnd _ _ _ => s.mutex = some me
  | .dW7 x => (s.nodes x).wcnt = 0 ∧ (∀ m, s.alive m → m = x) ∧
              ∀ j : Nat, j ≠ me → s.threads[j]? ≠ some (.dW7 x)
  | .uU4 i v => i < v
  | .uU5 i v => i < v
  | .uU7 i v => i < v
  | _ => True

structure Inv (s : State) : Prop where
  noErr   : s.err = false
  fresh   : ∀ n, s.nextId ≤ n → ¬ s.alive n
  nextR   : ∀ n q, s.alive n → (s.nodes n).next = some q → n < q ∧ s.alive q
  nextN   : ∀ n m, s.alive n → (s.nodes n).next = none → s.alive m → m ≤ n
  prevS   : ∀ n p, s.alive n → (s.nodes n).prev = some p →
              p < n ∧ (∀ q, p < q → q < n → ¬ s.alive q) ∧ (s.alive p ∨ jexc s n)
  prevN   : ∀ n m, s.alive n → (s.nodes n).prev = none → m < n → ¬ s.alive m
  hpF     : ∀ n m, s.alive n → (s.nodes n).hp = false → m < n → ¬ s.alive m
  weakC   : ∀ n, s.alive n →
              link s n + grp (s.nodes n).strong + wsum s.threads n ≤ (s.nodes n).wcnt
  strongC : ∀ n k, s.alive n → (s.nodes n).strong = some k → ssum s.threads n ≤ k
  advC    : ∀ n, s.alive n → asum s.threads n ≤ (s.nodes n).adv
  dropped : ∀ n, s.alive n → (s.nodes n).strong = none →
              (∀ t ∈ s.threads, n ∉ stl t ∧ ctgt t ≠ some n) ∧
              ((s.nodes n).next = none → ∀ t ∈ s.threads, stl t = [])
  refsA   : ∀ t ∈ s.threads, ∀ n ∈ refs t, s.alive n
  mutexI  : ∀ j, s.mutex = some j → ∃ t, s.threads[j]? = some t ∧ isJ t = true
  mutexC  : ∀ (j : Nat) (t : TS), s.threads[j]? = some t → isJ t = true → s.mutex = some j
  loc     : ∀ (i : Nat) (t : TS), s.threads[i]? = some t → TInv s i t
  winP    : ∀ (j : Nat) (tj : TS) (i : Nat) (t : TS) (x v : Nat), s.mutex = some j → s.threads[j]? = some tj →
              s.threads[i]? = some t → win t = some (x, v) → v < jstart tj → protect tj x v
  scan    : ∀ (j : Nat) (tj : TS) (st low i : Nat) (t : TS), s.threads[j]? = some tj → scanInfo tj = some (st, low) →
              s.threads[i]? = some t → ∀ n ∈ stl t, st ≤ n ∨ n < low ∨ etgt t = some n

end Reclamation
