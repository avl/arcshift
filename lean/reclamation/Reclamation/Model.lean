/-
# An operational model of ArcShift's memory reclamation

This file defines an interleaving (sequentially consistent) state machine that mirrors the
reclamation-relevant parts of `arcshift/src/lib.rs`, one atomic memory operation per step.
See `Reclamation.lean` for the main theorem and for the list of modelling decisions.

Nodes (`ItemHolder`s) of the single chain are identified by natural numbers, allocated in
chain order: a node is given its id when it is published by the successful `compare_exchange`
in `do_update` (before that it is private to the updating thread, so allocating it earlier
would not change anything observable). Node 0 is the node created by `ArcShift::new`.
-/

set_option linter.deprecated false
set_option linter.unusedSimpArgs false
set_option linter.unusedVariables false

namespace Reclamation

/-- The state of one `ItemHolder`, restricted to the fields that matter for reclamation.
The payload is not modelled. -/
structure Node where
  /-- allocated and not yet deallocated -/
  alive  : Bool := false
  /-- undecorated `next` pointer -/
  next   : Option Nat := none
  /-- `prev` pointer -/
  prev   : Option Nat := none
  /-- `strong_count`; `none` is the `STRONG_DROPPED` sentinel -/
  strong : Option Nat := some 0
  /-- `weak_count`, the count part -/
  wcnt   : Nat := 0
  /-- `weak_count`, the `WEAK_HAVE_PREV` bit -/
  hp     : Bool := false
  /-- `weak_count`, the `WEAK_HAVE_NEXT` bit -/
  hn     : Bool := false
  /-- `advance_count` -/
  adv    : Nat := 0
deriving DecidableEq, Repr

/-- The full `weak_count` word, as compared by `compare_exchange`. -/
structure WeakWord where
  cnt : Nat
  hp  : Bool
  hn  : Bool
deriving DecidableEq, Repr

def Node.ww (n : Node) : WeakWord := ⟨n.wcnt, n.hp, n.hn⟩

/-- What a thread does with the result of `do_advance_impl`. -/
inductive Kont where
  /-- `reload`/`get`, and the janitor loop at the end of `do_update`:
      janitor on the result, then (unless re-run is requested) return -/
  | reload
  /-- `do_update`: continue with the check of `next` -/
  | update
  /-- `do_drop_strong`: decrement the strong count of the result -/
  | dropStrong
  /-- `do_drop_weak`: weak advance, then janitor -/
  | dropWeak
deriving DecidableEq, Repr

/-- What a thread does with the result of `do_janitor_task`. -/
inductive JK where
  | reload
  | dropWeak
deriving DecidableEq, Repr

/-- `NodeStrongStatus` -/
inductive Status where
  | found
  | noStrong
  | indet
deriving DecidableEq, Repr

/-- Thread program states. Each constructor is a program point *before* the atomic operation
it is named after. Comments name the corresponding code. -/
inductive TS where
  /-- Owns an `ArcShift` handle pointing at `h`, and is between operations. -/
  | idle (h : Nat)
  /-- Finished; owns nothing. -/
  | done
  -- `do_advance_impl(a, ..)`, currently at `item_ptr = i`
  /-- `item.next.load()`  (atomic advance load next) -/
  | aLoad    (k : Kont) (a i : Nat)
  /-- `item.advance_count.fetch_add(1)` -/
  | aIncAdv  (k : Kont) (a i : Nat)
  /-- `item.next.load()`  (atomic advance reload next) -/
  | aReload  (k : Kont) (a i : Nat)
  /-- `next.weak_count.fetch_add(1)` -/
  | aIncWeak (k : Kont) (a i v : Nat)
  /-- `item.advance_count.fetch_sub(1)` -/
  | aDecAdv  (k : Kont) (a i v : Nat)
  /-- `item.weak_count.fetch_sub(1)` (only when `item != start`) -/
  | aDecWeak (k : Kont) (a i v : Nat)
  -- the closure of `do_advance_strong`, called with `a` = start, `b` = new rightmost
  /-- `b.strong_count.load()` -/
  | sLoad    (k : Kont) (a b : Nat)
  /-- `b.weak_count.fetch_add(1)` (when `b_strong == 0`) -/
  | sIncWeak (k : Kont) (a b : Nat)
  /-- `b.strong_count.compare_exchange(bs, bs+1)`; `pre` records that the weak count
      was incremented first (exactly when `bs == 0`) -/
  | sCas     (k : Kont) (a b bs : Nat) (pre : Bool)
  /-- CAS failed with value `e` after a pre-increment: `b.weak_count.fetch_sub(1)` -/
  | sUndo    (k : Kont) (a b e : Nat)
  /-- `b.next.load()` after the successful CAS -/
  | sReload  (k : Kont) (a b : Nat)
  /-- race: `b.strong_count.fetch_sub(1)` -/
  | sFailDecStrong (k : Kont) (a b : Nat)
  /-- race, and strong count reached 0: `b.weak_count.fetch_sub(1)` -/
  | sFailDecWeak   (k : Kont) (a b : Nat)
  /-- `b.weak_count.fetch_sub(1)` (release the advance's weak ref) -/
  | sDecWeakB      (k : Kont) (a b : Nat)
  /-- `a.strong_count.fetch_sub(1)` -/
  | sDecStrongA    (k : Kont) (a b : Nat)
  /-- `do_drop_payload_if_possible(a)` then `a.weak_count.fetch_sub(1)` -/
  | sDecWeakA      (k : Kont) (a b : Nat)
  /-- the closure of `do_advance_weak`: `a.weak_count.fetch_sub(1)` -/
  | wDecWeakA (a b : Nat)
  -- `do_janitor_task(s)`
  /-- Lock acquisition (see the modelling notes): lock `s` and all nodes to its left,
      then `s.prev.load()`. -/
  | jAcq (k : JK) (s : Nat)
  /-- first janitor loop, at `cur_ptr = c`: `cur.strong_count.load()`.
      `r0` is `rightmost_candidate_ptr`, `rd` is `rightmost_deletable`,
      `seen` is `have_seen_left_strong_refs`. -/
  | jF1 (k : JK) (s r0 c : Nat) (rd : Option Nat) (seen : Bool)
  /-- `cur.prev.load()` -/
  | jF2 (k : JK) (s r0 c : Nat) (rd : Option Nat) (seen : Bool)
  /-- `prev.set_next(start)` -/
  | jF3 (k : JK) (s r0 c p : Nat) (rd : Option Nat) (seen : Bool)
  /-- `prev.advance_count.load()` -/
  | jF4 (k : JK) (s r0 c p : Nat) (rd : Option Nat) (seen : Bool)
  /-- `delete_nodes_that_can_be_deleted`, at `item_ptr = x`, having deleted `cnt` nodes:
      `item.weak_count.load()`. `must` is `must_see_before_deletes_can_be_made`,
      `rdF` (ghost) the final value of `rightmost_deletable`. -/
  | jX2 (k : JK) (s r0 cur right : Nat) (must rdF : Option Nat) (seen : Bool)
        (x : Option Nat) (cnt : Nat)
  /-- `item.prev.load()`, then `raw_deallocate_node(item)` -/
  | jX4 (k : JK) (s r0 cur right : Nat) (must rdF : Option Nat) (seen : Bool)
        (x : Nat) (cnt : Nat)
  /-- `right.weak_count.fetch_and(!WEAK_HAVE_PREV)` (when `new_predecessor` is null) -/
  | jR1 (k : JK) (s r0 right : Nat) (rdF : Option Nat) (seen : Bool) (np : Option Nat)
  /-- `right.prev.store(new_predecessor)` -/
  | jR2 (k : JK) (s r0 right : Nat) (rdF : Option Nat) (seen : Bool) (np : Option Nat)
  /-- `new_predecessor.prev.load()` -/
  | jR3 (k : JK) (s r0 right : Nat) (rdF : Option Nat) (seen : Bool)
  /-- no deletion: `cur.prev.load()` -/
  | jE  (k : JK) (s r0 cur right : Nat) (must rdF : Option Nat) (seen : Bool)
  /-- unlock everything -/
  | jEnd (k : JK) (s : Nat) (seen : Bool)
  -- `do_drop_weak`, after advancing to `s` and running the janitor
  /-- `item.weak_count.load()` -/
  | dW2 (s : Nat) (st : Status)
  /-- `item.next.load()` -/
  | dW3 (s : Nat) (st : Status) (prior : WeakWord)
  /-- `o_item.strong_count.load()` -/
  | dW4 (s : Nat) (st : Status) (prior : WeakWord)
  /-- `strong_count.compare_exchange(0, STRONG_DROPPED)` (+ payload drop) -/
  | dW5 (s : Nat) (prior : WeakWord)
  /-- `weak_count.compare_exchange(prior, prior - 1)` -/
  | dW6 (s : Nat) (prior : WeakWord)
  /-- `raw_deallocate_node(item)` -/
  | dW7 (s : Nat)
  -- `do_update`, after advancing to `i`; the new node gets id `v` when published
  /-- `item.next.load()`, then `val_dummy_factory` (which may cancel, for `rcu_maybe`) -/
  | uU1 (i : Nat)
  /-- `item.weak_count.fetch_add(1)` -/
  | uU2 (i : Nat)
  /-- `item.next.compare_exchange(cur_next, new_next)` -/
  | uU3 (i : Nat)
  /-- CAS failed: `item.weak_count.fetch_sub(1)` -/
  | uU3f (i : Nat)
  /-- `item.weak_count.fetch_or(WEAK_HAVE_NEXT)` -/
  | uU4 (i v : Nat)
  /-- `item.strong_count.fetch_sub(1)` -/
  | uU5 (i v : Nat)
  /-- `do_drop_payload_if_possible(item)`, `item.weak_count.fetch_sub(1)` -/
  | uU7 (i v : Nat)
  -- `do_drop_strong`, after advancing to `r`
  /-- `item.strong_count.fetch_sub(1)` -/
  | pP1 (r : Nat)
deriving DecidableEq, Repr

structure State where
  nodes   : Nat → Node
  nextId  : Nat
  threads : List TS
  /-- The thread (index) currently running a janitor task past its lock sweep. -/
  mutex   : Option Nat
  /-- Set when a thread accesses a deallocated node, or otherwise misbehaves. -/
  err     : Bool

namespace State

def alive (s : State) (n : Nat) : Prop := (s.nodes n).alive = true

instance (s : State) (n : Nat) : Decidable (s.alive n) := by
  unfold alive; infer_instance

def fault (s : State) : State := { s with err := true }

def setT (s : State) (me : Nat) (t : TS) : State :=
  { s with threads := s.threads.set me t }

def modN (s : State) (n : Nat) (f : Node → Node) : State :=
  { s with nodes := fun m => if m = n then f (s.nodes m) else s.nodes m }

end State

open State

/-- Node fields update helpers -/
def Node.incW (x : Node) : Node := { x with wcnt := x.wcnt + 1 }
def Node.decW (x : Node) : Node := { x with wcnt := x.wcnt - 1 }
def Node.incA (x : Node) : Node := { x with adv := x.adv + 1 }
def Node.decA (x : Node) : Node := { x with adv := x.adv - 1 }
def Node.setS (x : Node) (v : Option Nat) : Node := { x with strong := v }
def Node.free (x : Node) : Node := { x with alive := false }

/-- The node created by a successful update of `i`. -/
def newNode (i : Nat) : Node :=
  { alive := true, next := none, prev := some i, strong := some 1, wcnt := 1,
    hp := true, hn := false, adv := 0 }

/-- Continue after `do_advance_impl` returned `r`. -/
def retAdv : Kont → Nat → TS
  | .reload, r => .jAcq .reload r
  | .update, r => .uU1 r
  | .dropStrong, r => .pP1 r
  | .dropWeak, r => .jAcq .dropWeak r

/-- Continue after `do_janitor_task(s)` returned `(rerun, st)`. -/
def retJan : JK → Nat → Bool → Status → TS
  | .reload, s, true, _ => .aLoad .reload s s
  | .reload, s, false, _ => .idle s
  | .dropWeak, s, true, _ => .aLoad .dropWeak s s
  | .dropWeak, s, false, st => .dW2 s st

/-- Head of the janitor's final (deletion) loop: `while !cur_ptr.is_null()`. -/
def jLoop (k : JK) (s r0 : Nat) (cur : Option Nat) (right : Nat) (must rdF : Option Nat)
    (seen : Bool) : TS :=
  match cur with
  | none => .jEnd k s seen
  | some c =>
    match must with
    | none => .jX2 k s r0 c right none rdF seen (some c) 0
    | some m => if c = m then .jE k s r0 c right none rdF seen
                else .jE k s r0 c right (some m) rdF seen

def statusOf (seen : Bool) : Status := if seen then .found else .noStrong

def liveStrong : Option Nat → Bool
  | some (_ + 1) => true
  | _ => false

/-- One atomic step of thread `me`, currently in state `t`. `c` resolves nondeterminism
(which operation an idle thread starts, spurious CAS failures, janitor lock contention,
the janitor's "disturbed" re-run flag, cancellation in `rcu_maybe`). -/
def tstep (s : State) (me : Nat) (t : TS) (c : Nat) : State :=
  match t with
  | .done => s
  | .idle h =>
    if s.alive h then
      match c with
      | 0 => s.setT me (.aLoad .reload h h)
      | 1 => s.setT me (.aLoad .update h h)
      | 2 => s.setT me (.aLoad .dropStrong h h)
      | _ =>  -- clone: `strong_count.fetch_add(1)`; the clone becomes a new thread
        match (s.nodes h).strong with
        | some x => { (s.modN h (·.setS (some (x + 1)))) with
                      threads := s.threads ++ [.idle h] }
        | none => s.fault
    else s.fault
  -- do_advance_impl
  | .aLoad k a i =>
    if s.alive i then
      match (s.nodes i).next with
      | some _ => s.setT me (.aIncAdv k a i)
      | none =>
        if i = a then s.setT me (retAdv k a)
        else if k = .dropWeak then s.setT me (.wDecWeakA a i)
        else s.setT me (.sLoad k a i)
    else s.fault
  | .aIncAdv k a i =>
    if s.alive i then (s.modN i Node.incA).setT me (.aReload k a i) else s.fault
  | .aReload k a i =>
    if s.alive i then
      match (s.nodes i).next with
      | some v => s.setT me (.aIncWeak k a i v)
      | none => s.fault
    else s.fault
  | .aIncWeak k a i v =>
    if s.alive v then (s.modN v Node.incW).setT me (.aDecAdv k a i v) else s.fault
  | .aDecAdv k a i v =>
    if s.alive i then
      if i = a then (s.modN i Node.decA).setT me (.aLoad k a v)
      else (s.modN i Node.decA).setT me (.aDecWeak k a i v)
    else s.fault
  | .aDecWeak k a i v =>
    if s.alive i then (s.modN i Node.decW).setT me (.aLoad k a v) else s.fault
  -- strong closure
  | .sLoad k a b =>
    if s.alive b then
      match (s.nodes b).strong with
      | some 0 => s.setT me (.sIncWeak k a b)
      | some bs => s.setT me (.sCas k a b bs false)
      | none => s.fault   -- would compute STRONG_DROPPED + 1
    else s.fault
  | .sIncWeak k a b =>
    if s.alive b then (s.modN b Node.incW).setT me (.sCas k a b 0 true) else s.fault
  | .sCas k a b bs pre =>
    if s.alive b then
      match (s.nodes b).strong with
      | some x =>
        if x = bs then (s.modN b (·.setS (some (bs + 1)))).setT me (.sReload k a b)
        else if pre then s.setT me (.sUndo k a b x)
        else if x = 0 then s.setT me (.sIncWeak k a b)
        else s.setT me (.sCas k a b x false)
      | none => s.fault
    else s.fault
  | .sUndo k a b e =>
    if s.alive b then
      if e = 0 then (s.modN b Node.decW).setT me (.sIncWeak k a b)
      else (s.modN b Node.decW).setT me (.sCas k a b e false)
    else s.fault
  | .sReload k a b =>
    if s.alive b then
      match (s.nodes b).next with
      | some _ => s.setT me (.sFailDecStrong k a b)
      | none => s.setT me (.sDecWeakB k a b)
    else s.fault
  | .sFailDecStrong k a b =>
    if s.alive b then
      match (s.nodes b).strong with
      | some x =>
        if x = 1 then (s.modN b (·.setS (some 0))).setT me (.sFailDecWeak k a b)
        else (s.modN b (·.setS (some (x - 1)))).setT me (.aLoad k a b)
      | none => s.fault
    else s.fault
  | .sFailDecWeak k a b =>
    if s.alive b then (s.modN b Node.decW).setT me (.aLoad k a b) else s.fault
  | .sDecWeakB k a b =>
    if s.alive b then (s.modN b Node.decW).setT me (.sDecStrongA k a b) else s.fault
  | .sDecStrongA k a b =>
    if s.alive a then
      match (s.nodes a).strong with
      | some x =>
        if x = 1 then (s.modN a (·.setS (some 0))).setT me (.sDecWeakA k a b)
        else (s.modN a (·.setS (some (x - 1)))).setT me (retAdv k b)
      | none => s.fault
    else s.fault
  | .sDecWeakA k a b =>
    if s.alive a then (s.modN a Node.decW).setT me (retAdv k b) else s.fault
  | .wDecWeakA a b =>
    if s.alive a then (s.modN a Node.decW).setT me (retAdv .dropWeak b) else s.fault
  -- janitor
  | .jAcq k st =>
    if s.alive st then
      if c ≤ 1 ∨ s.mutex.isSome then
        -- some lock was contended: give up (`Indeterminate`), maybe asked to re-run
        s.setT me (retJan k st (c = 1) .indet)
      else
        match (s.nodes st).prev with
        | none => s.setT me (retJan k st (c = 2) .noStrong)
        | some r0 => { s with mutex := some me }.setT me (.jF1 k st r0 r0 none false)
    else s.fault
  | .jF1 k st r0 cu rd seen =>
    if s.alive cu then
      s.setT me (.jF2 k st r0 cu rd (seen || liveStrong (s.nodes cu).strong))
    else s.fault
  | .jF2 k st r0 cu rd seen =>
    if s.alive cu then
      match (s.nodes cu).prev with
      | none => s.setT me (jLoop k st r0 (some r0) st rd rd seen)
      | some p => s.setT me (.jF3 k st r0 cu p rd seen)
    else s.fault
  | .jF3 k st r0 cu p rd seen =>
    if s.alive p then
      (s.modN p (fun x => { x with next := some st })).setT me (.jF4 k st r0 cu p rd seen)
    else s.fault
  | .jF4 k st r0 cu p rd seen =>
    if s.alive p then
      if (s.nodes p).adv > 0 then s.setT me (.jF1 k st r0 p (some cu) seen)
      else s.setT me (.jF1 k st r0 p rd seen)
    else s.fault
  | .jX2 k st r0 cu right must rdF seen x cnt =>
    match x with
    | none =>
      if cnt > 0 then s.setT me (.jR1 k st r0 right rdF seen none)
      else s.setT me (.jE k st r0 cu right must rdF seen)
    | some z =>
      if s.alive z then
        if (s.nodes z).wcnt > 1 then
          if cnt > 0 then s.setT me (.jR1 k st r0 right rdF seen (some z))
          else s.setT me (.jE k st r0 cu right must rdF seen)
        else s.setT me (.jX4 k st r0 cu right must rdF seen z cnt)
      else s.fault
  | .jX4 k st r0 cu right must rdF seen z cnt =>
    if s.alive z then
      (s.modN z Node.free).setT me
        (.jX2 k st r0 cu right must rdF seen (s.nodes z).prev (cnt + 1))
    else s.fault
  | .jR1 k st r0 right rdF seen np =>
    if s.alive right then
      match np with
      | none => (s.modN right (fun x => { x with hp := false })).setT me
                  (.jR2 k st r0 right rdF seen np)
      | some _ => s.setT me (.jR2 k st r0 right rdF seen np)
    else s.fault
  | .jR2 k st r0 right rdF seen np =>
    if s.alive right then
      match np with
      | none => (s.modN right (fun x => { x with prev := none })).setT me (.jEnd k st seen)
      | some q => (s.modN right (fun x => { x with prev := some q })).setT me
                    (.jR3 k st r0 q rdF seen)
    else s.fault
  | .jR3 k st r0 right rdF seen =>
    if s.alive right then
      s.setT me (jLoop k st r0 (s.nodes right).prev right none rdF seen)
    else s.fault
  | .jE k st r0 cu right must rdF seen =>
    if s.alive cu then
      s.setT me (jLoop k st r0 (s.nodes cu).prev cu must rdF seen)
    else s.fault
  | .jEnd k st seen =>
    { s with mutex := none }.setT me (retJan k st (c = 1) (statusOf seen))
  -- do_drop_weak
  | .dW2 x st =>
    if s.alive x then s.setT me (.dW3 x st (s.nodes x).ww) else s.fault
  | .dW3 x st prior =>
    if s.alive x then
      match (s.nodes x).next with
      | some _ => s.setT me (.aLoad .dropWeak x x)
      | none => s.setT me (.dW4 x st prior)
    else s.fault
  | .dW4 x st prior =>
    if s.alive x then
      if (s.nodes x).strong = some 0 ∧ st = .noStrong then s.setT me (.dW5 x prior)
      else s.setT me (.dW6 x prior)
    else s.fault
  | .dW5 x prior =>
    if s.alive x then
      if (s.nodes x).strong = some 0 then (s.modN x (·.setS none)).setT me (.dW6 x prior)
      else s.setT me (.dW6 x prior)
    else s.fault
  | .dW6 x prior =>
    if s.alive x then
      if (s.nodes x).ww = prior then
        if prior.cnt = 1 ∧ prior.hp = false then (s.modN x Node.decW).setT me (.dW7 x)
        else (s.modN x Node.decW).setT me .done
      else s.setT me (.aLoad .dropWeak x x)
    else s.fault
  | .dW7 x =>
    if s.alive x then (s.modN x Node.free).setT me .done else s.fault
  -- do_update
  | .uU1 i =>
    if s.alive i then
      match (s.nodes i).next with
      | some _ => s.setT me (.aLoad .update i i)
      | none => if c = 0 then s.setT me (.idle i) else s.setT me (.uU2 i)
    else s.fault
  | .uU2 i =>
    if s.alive i then (s.modN i Node.incW).setT me (.uU3 i) else s.fault
  | .uU3 i =>
    if s.alive i then
      if (s.nodes i).next = none ∧ c ≠ 0 then
        let v := s.nextId
        { s with
            nodes := fun m => if m = v then newNode i
                              else if m = i then { s.nodes i with next := some v }
                              else s.nodes m,
            nextId := v + 1 }.setT me (.uU4 i v)
      else s.setT me (.uU3f i)
    else s.fault
  | .uU3f i =>
    if s.alive i then (s.modN i Node.decW).setT me (.aLoad .update i i) else s.fault
  | .uU4 i v =>
    if s.alive i then (s.modN i (fun x => { x with hn := true })).setT me (.uU5 i v)
    else s.fault
  | .uU5 i v =>
    if s.alive i then
      match (s.nodes i).strong with
      | some x =>
        if x = 1 then (s.modN i (·.setS (some 0))).setT me (.uU7 i v)
        else (s.modN i (·.setS (some (x - 1)))).setT me (.idle v)
      | none => s.fault
    else s.fault
  | .uU7 i v =>
    if s.alive i then (s.modN i Node.decW).setT me (.jAcq .reload v) else s.fault
  -- do_drop_strong
  | .pP1 r =>
    if s.alive r then
      match (s.nodes r).strong with
      | some x =>
        if x = 1 then (s.modN r (·.setS (some 0))).setT me (.aLoad .dropWeak r r)
        else (s.modN r (·.setS (some (x - 1)))).setT me .done
      | none => s.fault
    else s.fault

def step (s : State) (me c : Nat) : State :=
  match s.threads[me]? with
  | some t => tstep s me t c
  | none => s

def init : State where
  nodes := fun n => if n = 0 then
      { alive := true, next := none, prev := none, strong := some 1, wcnt := 1,
        hp := false, hn := false, adv := 0 }
    else {}
  nextId := 1
  threads := [.idle 0]
  mutex := none
  err := false

inductive Reachable : State → Prop
  | init : Reachable init
  | step {s : State} (me c : Nat) : Reachable s → Reachable (step s me c)

end Reclamation
