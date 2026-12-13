import Reclamation.Model
import Reclamation.Defs
import Reclamation.Lemmas
import Reclamation.Frame
import Reclamation.Master
import Reclamation.Helpers
import Reclamation.Counter
import Reclamation.StepsA
import Reclamation.StepsB
import Reclamation.StepsC
import Reclamation.Mutex
import Reclamation.JLocal
import Reclamation.StepsJ
import Reclamation.StepsK
import Reclamation.StepsD
import Reclamation.StepsE
import Reclamation.Gen
import Reclamation.StepsF
import Reclamation.StepsG
import Reclamation.StepsH
import Reclamation.StepsI
import Reclamation.Grow
import Reclamation.Clone
import Reclamation.Main

/-!
# ArcShift: an `ArcShift` instance never points at freed memory

Main result: `Reclamation.arcshift_never_dangles` (in `Reclamation/Main.lean`):

```
theorem arcshift_never_dangles {s : State} (hr : Reachable s) :
    s.err = false ∧
    (∀ t ∈ s.threads, ∀ h, t = .idle h → s.alive h) ∧
    (∀ t ∈ s.threads, ∀ n ∈ refs t, s.alive n)
```

See `README.md` in this directory for what the theorem means, the model it is about
(`Reclamation/Model.lean`), the modelling decisions and exclusions, and how the proof is
organised. `validation/` holds an executable simulator and invariant checker; they are not part
of the proof.
-/
