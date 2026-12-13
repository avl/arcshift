#!/usr/bin/env bash
# Check that the validation tools catch known-bad variants of the model.
#
# For each patch in mutations/, copy the project to a temporary directory, apply the patch,
# and run the random-walk simulator (Sim.lean) and the invariant checker (Check.lean).
# Each mutation must be caught by at least one of them: either a simulated run reaches an
# access to freed memory ("bad runs: N" with N > 0), or the invariant is violated ("bad: N"
# with N > 0). If a mutation goes unnoticed, the script fails.
#
# Usage (from anywhere):  lean/reclamation/validation/run_mutations.sh
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJ="$(dirname "$HERE")"
fail=0

for patch in "$HERE"/mutations/*.patch; do
  name="$(basename "$patch" .patch)"
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  cp -r "$PROJ"/Reclamation "$PROJ"/Reclamation.lean "$PROJ"/lakefile.toml \
        "$PROJ"/lean-toolchain "$PROJ"/lake-manifest.json "$HERE" "$tmp"/
  (cd "$tmp" && patch -s -p1 < "$patch")
  (cd "$tmp" && lake build Reclamation.Defs > /dev/null)

  sim="$(cd "$tmp" && lake env lean validation/Sim.lean 2>&1 | grep -o 'bad runs: [0-9]*' | grep -o '[0-9]*$' || true)"
  chk="$(cd "$tmp" && lake env lean validation/Check.lean 2>&1 | grep -o '^bad: [0-9]*' | grep -o '[0-9]*$' || true)"
  sim="${sim:-0}"; chk="${chk:-0}"

  if [ "$sim" -gt 0 ] || [ "$chk" -gt 0 ]; then
    echo "caught:     $name (simulator: $sim bad runs, invariant checker: $chk violations)"
  else
    echo "NOT CAUGHT: $name"
    fail=1
  fi
  rm -rf "$tmp"
  trap - EXIT
done

exit "$fail"
