import Reclamation.Model
open Reclamation

def lcg (x : Nat) : Nat := (x * 6364136223846793005 + 1442695040888963407) % 18446744073709551616

/-- run a random walk; returns (err, frees, steps) -/
def walk (seed steps maxThreads : Nat) : Bool × Nat × Nat := Id.run do
  let mut s := init
  let mut r := seed
  let mut frees := 0
  for _ in [0:steps] do
    r := lcg r
    let n := s.threads.length
    let me := (r / 65536) % n
    r := lcg r
    let mut c := (r / 65536) % 8
    -- limit clones
    if n ≥ maxThreads ∧ c ≥ 3 then c := c % 3
    if c ≥ 4 then c := (r / 1000000) % 4
    let alivesBefore := (List.range s.nextId).filter (fun i => (s.nodes i).alive)
    s := step s me c
    let alivesAfter := (List.range s.nextId).filter (fun i => (s.nodes i).alive)
    if alivesAfter.length < alivesBefore.length then frees := frees + 1
    -- also check idle handles
    for t in s.threads do
      match t with
      | .idle h => if !(s.nodes h).alive then return (true, frees, 0)
      | _ => pure ()
    if s.err then return (true, frees, 0)
  return (false, frees, steps)

def main : IO Unit := do
  let mut totalFrees := 0
  let mut bad := 0
  for seed in [0:3000] do
    let (e, f, _) := walk (seed * 7919 + 13) 400 5
    totalFrees := totalFrees + f
    if e then
      bad := bad + 1
      if bad ≤ 3 then IO.println s!"error with seed {seed}"
  IO.println s!"bad runs: {bad}, total frees: {totalFrees}"

#eval main
