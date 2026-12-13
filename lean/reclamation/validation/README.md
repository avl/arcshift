# Model validation tools

These files are **not part of the proof**. They test the model in `../Reclamation/Model.lean`
and the invariant in `../Reclamation/Defs.lean` by running them, which is quicker than proving.
They were used to find the right invariant before proving it. They are kept as a guard against
the two ways a model-based proof can go wrong without failing to build:

* the model is too weak (it never does anything interesting, so the theorem holds trivially), or
* a change to the model breaks the algorithm, and no-one notices because the proof is also
  changed to match.

| File | What it does | Expected output | Time |
|---|---|---|---|
| `Sim.lean` | 3,000 random schedules of up to 5 threads. Counts frees, and reports any run that touches freed memory. | `bad runs: 0`, with a large number of frees | ~20 s |
| `Check.lean` | 600 random schedules. After every step it evaluates the full invariant `Inv` as executable code. | `bad: 0` | ~30 s |
| `CheckBig.lean` | Same as `Check.lean`, with 3,000 longer schedules of up to 6 threads. | `bad: 0` | ~6 min |
| `CheckNeg.lean` | `Check.lean` with one invariant clause deliberately made too strong. Shows the checker can fail. | `bad:` a large number | ~10 s |
| `mutations/*.patch` | Deliberate bugs in the model. | — | — |
| `run_mutations.sh` | Applies each patch to a temporary copy and checks that `Sim.lean` or `Check.lean` catches it. | `caught:` for every patch | ~1 min per patch |

Run a file with `lake env lean validation/Sim.lean` from `lean/reclamation`, after `lake build`.

## Mutations

* `status_of_always_no_strong.patch`: the janitor always reports `NoStrongRefsExist`, even when
  it has seen a strong reference. `do_drop_weak` then marks the rightmost node
  `STRONG_DROPPED` while a strong handle to an earlier node still exists, and that handle later
  advances into it. The simulator finds runs that hit freed or dropped nodes, and the invariant
  checker finds violations of the strong-ref scan invariant (`scan` in `Defs.lean`).
