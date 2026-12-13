import Reclamation.Defs
open Reclamation

namespace Chk
variable (s : State)
def N := s.nextId + 2
def al (n : Nat) : Bool := (s.nodes n).alive
def nodesL := List.range (N s)
def allN (p : Nat → Bool) : Bool := (nodesL s).all p
def anyN (p : Nat → Bool) : Bool := (nodesL s).any p
def idx := List.range s.threads.length
def th (i : Nat) : TS := s.threads[i]?.getD .done
def linkB (n : Nat) : Nat := if anyN s (fun m => al s m && (s.nodes m).prev == some n) then 1 else 0
def jexcB (n : Nat) : Bool := match s.mutex with
  | some j => excRight (th s j) == some n | none => false
def fixedFromB (st lo r0 : Nat) := allN s fun q => !(al s q && lo ≤ q && q < r0) || (s.nodes q).next == some st
def rdOKB (c r0 : Nat) (rd : Option Nat) := match rd with | none => true | some r => c < r && r ≤ r0 && al s r
def fOKB (me st r0 c : Nat) := s.mutex == some me && (s.nodes st).prev == some r0 && c ≤ r0 && r0 < st
def delOKB (me st r0 right : Nat) := s.mutex == some me && r0 < st && right ≤ st &&
  (allN s fun q => !(al s q && q < r0) || (s.nodes q).next == some st) &&
  (!al s r0 || (s.nodes st).prev == some r0) && (allN s fun q => !(al s q && q < st) || q ≤ r0)
def gapOKB (right : Nat) (x : Option Nat) := (match (s.nodes right).prev with | some p => !al s p | none => false) &&
  match x with
  | none => allN s fun q => !(q < right) || !al s q
  | some z => al s z && z < right && allN s fun q => !(z < q && q < right) || !al s q
def exclB (me z : Nat) := (idx s).all fun j => j == me || (!(wtl (th s j)).contains z && !(stl (th s j)).contains z && match win (th s j) with | some (_, v) => v != z | none => true)
def imp (a b : Bool) := !a || b
def tinvB (me : Nat) : TS → Bool
  | .aLoad _ a i => a ≤ i
  | .aIncAdv _ a i | .aReload _ a i => a ≤ i && (s.nodes i).next != none
  | .aIncWeak _ a i v | .aDecAdv _ a i v => a ≤ i && i < v
  | .aDecWeak _ a i v => a < i && i < v
  | .sLoad k a b | .sIncWeak k a b | .sUndo k a b _ | .sReload k a b | .sFailDecStrong k a b
  | .sFailDecWeak k a b | .sDecWeakB k a b | .sDecStrongA k a b | .sDecWeakA k a b => k != .dropWeak && a < b
  | .sCas k a b bs pre => k != .dropWeak && a < b && (pre == (bs == 0))
  | .wDecWeakA a b => a < b
  | .jF1 _ st r0 c rd _ | .jF2 _ st r0 c rd _ => fOKB s me st r0 c && fixedFromB s st c r0 && rdOKB s c r0 rd
  | .jF3 _ st r0 c p rd _ => fOKB s me st r0 c && fixedFromB s st c r0 && rdOKB s c r0 rd && (s.nodes c).prev == some p
  | .jF4 _ st r0 c p rd _ => fOKB s me st r0 c && fixedFromB s st p r0 && rdOKB s c r0 rd && (s.nodes c).prev == some p
  | .jX2 _ st r0 cur right must rdF _ x cnt => delOKB s me st r0 right && must == none &&
      (match rdF with | some r => cur < r | none => true) && (match x with | some z => z ≤ cur | none => true) &&
      imp (cnt == 0) (x == some cur && (s.nodes right).prev == some cur) && imp (0 < cnt) (gapOKB s right x)
  | .jX4 _ st r0 cur right must rdF _ z cnt => delOKB s me st r0 right && must == none &&
      (match rdF with | some r => cur < r | none => true) && z ≤ cur &&
      imp (cnt == 0) (z == cur && (s.nodes right).prev == some cur) && imp (0 < cnt) (gapOKB s right (some z)) &&
      (s.nodes z).wcnt ≤ 1 && grp (s.nodes z).strong == 0 && exclB s me z
  | .jR1 _ st r0 right rdF _ np => delOKB s me st r0 right && gapOKB s right np &&
      (match rdF, np with | some r, some z => z < r | _, _ => true)
  | .jR2 _ st r0 right rdF _ np => delOKB s me st r0 right && gapOKB s right np &&
      (match rdF, np with | some r, some z => z < r | _, _ => true) && imp (np == none) ((s.nodes right).hp == false)
  | .jR3 _ st r0 right rdF _ => delOKB s me st r0 right && (match rdF with | some r => right < r | none => true)
  | .jE _ st r0 cur right must rdF _ => delOKB s me st r0 right && (s.nodes right).prev == some cur &&
      (match must with | some m => rdF == some m && al s m && m < cur | none => match rdF with | some r => cur ≤ r | none => true)
  | .jEnd _ _ _ => s.mutex == some me
  | .dW7 x => (s.nodes x).wcnt == 0 && (allN s fun m => !al s m || m == x) &&
      (idx s).all fun j => j == me || th s j != .dW7 x
  | .uU4 i v | .uU5 i v | .uU7 i v => i < v
  | _ => true
def protectB : TS → Nat → Nat → Bool
  | .jF1 _ _ _ c rd _, x, v | .jF2 _ _ _ c rd _, x, v | .jF3 _ _ _ c _ rd _, x, v =>
      x < c || match rd with | some r => r ≤ v | none => false
  | .jF4 _ _ _ _ p rd _, x, v => x ≤ p || match rd with | some r => r ≤ v | none => false
  | .jX2 _ _ _ _ _ _ rdF _ _ _, _, v | .jX4 _ _ _ _ _ _ rdF _ _ _, _, v | .jR1 _ _ _ _ rdF _ _, _, v
  | .jR2 _ _ _ _ rdF _ _, _, v | .jR3 _ _ _ _ rdF _, _, v | .jE _ _ _ _ _ _ rdF _, _, v =>
      match rdF with | some r => r ≤ v | none => false
  | _, _, _ => true
def sumW (f : TS → List Nat) (n : Nat) : Nat := (s.threads.map fun t => (f t).count n).sum

def check : List String := Id.run do
  let mut e : List String := []
  if s.err then e := "err" :: e
  if !(List.range 5).all (fun d => !al s (s.nextId + d)) then e := "fresh" :: e
  if !allN s (fun n => !al s n || match (s.nodes n).next with | some q => n < q && al s q | none => allN s fun m => !al s m || m ≤ n) then e := "next" :: e
  if !allN s (fun n => !al s n || match (s.nodes n).prev with
      | some p => p < n && (allN s fun q => !(p < q && q < n) || !al s q) && (al s p || jexcB s n)
      | none => allN s fun m => !(m < n) || !al s m) then e := "prev" :: e
  if !allN s (fun n => !al s n || (s.nodes n).hp || allN s fun m => !(m < n) || !al s m) then e := "hpF" :: e
  if !allN s (fun n => !al s n || linkB s n + grp (s.nodes n).strong + sumW s wtl n ≤ (s.nodes n).wcnt) then e := "weakC" :: e
  if !allN s (fun n => !al s n || match (s.nodes n).strong with | some k => sumW s stl n ≤ k | none => true) then e := "strongC" :: e
  if !allN s (fun n => !al s n || sumW s atl n ≤ (s.nodes n).adv) then e := "advC" :: e
  if !allN s (fun n => !al s n || (s.nodes n).strong != none ||
      ((s.threads.all fun t => !(stl t).contains n && ctgt t != some n) &&
       ((s.nodes n).next != none || s.threads.all fun t => stl t == []))) then e := "dropped" :: e
  if !s.threads.all (fun t => (refs t).all (al s)) then e := "refsA" :: e
  match s.mutex with
  | some j => if !isJ (th s j) then e := "mutexI" :: e
  | none => pure ()
  if !(idx s).all (fun j => !isJ (th s j) || s.mutex == some j) then e := "mutexC" :: e
  for i in idx s do
    if !tinvB s i (th s i) then e := s!"loc {i} {repr (th s i)}" :: e
  match s.mutex with
  | some j =>
    for i in idx s do
      match win (th s i) with
      | some (x, v) => if v < jstart (th s j) && !protectB (th s j) x v then e := s!"winP {i}" :: e
      | none => pure ()
  | none => pure ()
  for j in idx s do
    match scanInfo (th s j) with
    | some (st, low) =>
      for i in idx s do
        for n in stl (th s i) do
          if !(st ≤ n || n < low || etgt (th s i) == some n) then e := s!"scan j={j} i={i} n={n}" :: e
    | none => pure ()
  return e
end Chk

def lcg (x : Nat) : Nat := (x * 6364136223846793005 + 1442695040888963407) % 18446744073709551616

def walk (seed steps maxThreads : Nat) : Option (Nat × List String) := Id.run do
  let mut s := init
  let mut r := seed
  for k in [0:steps] do
    r := lcg r
    let n := s.threads.length
    let me := (r / 65536) % n
    r := lcg r
    let mut c := (r / 65536) % 8
    if n ≥ maxThreads ∧ c ≥ 3 then c := c % 3
    if c ≥ 4 then c := (r / 1000000) % 4
    s := step s me c
    let e := Chk.check s
    if !e.isEmpty then return some (k, e)
  return none

def main : IO Unit := do
  let mut bad := 0
  for seed in [0:600] do
    match walk (seed * 7919 + 13) 300 5 with
    | some (k, e) =>
      bad := bad + 1
      if bad ≤ 6 then IO.println s!"seed {seed} step {k}: {e}"
    | none => pure ()
  IO.println s!"bad: {bad}"
#eval main
