#!/usr/bin/env python3
"""List every access to the `next` and `prev` fields of ArcShift nodes.

Prints the inventories that the inspection in CORRESPONDENCE.md starts from:

  1. every atomic write (store / swap / fetch_* / compare_exchange) to `next` or `prev`,
     with its memory orderings;
  2. every non-atomic write into a node (constructors, `addr_of_mut!(..).write`, plain
     assignment of an `AtomicPtr`, raw copies);
  3. every load of `next` or `prev`, with its ordering. `Relaxed` loads are marked,
     because each one must be checked by hand (CORRESPONDENCE.md, section 2.4).

This is a text search, not a parser. It handles method calls split across lines,
but it is an aid to the inspection, not a replacement for it.

Usage (from the repository root):  python3 lean/visibility/inventory.py
"""

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
FILES = [ROOT / "arcshift" / "src" / name for name in ("lib.rs", "cell.rs")]

WRITE_CALL = re.compile(r"\.(compare_exchange(?:_weak)?|store|swap|fetch_\w+)\s*\(")
LOAD_CALL = re.compile(r"\.load\s*\(\s*(?:atomic::)?Ordering::(\w+)")
ORDERING = re.compile(r"Ordering::(\w+)")
NON_ATOMIC = re.compile(
    r"ptr::write|\.write\(|copy_from|copy_nonoverlapping|write_bytes|\.get_mut\(\)"
    r"|= atomic::AtomicPtr::new|AtomicPtr::default\(\)"
    r"|\bnext: Default::default\(\)|\bprev: atomic::AtomicPtr::new"
)


def receiver(src: str, pos: int) -> str:
    """The expression a method call at `pos` is invoked on, with whitespace removed."""
    before = re.sub(r"\s+", "", src[max(0, pos - 120):pos])
    return re.split(r"[;{}=(]|let|match|if", before)[-1]


def is_node_pointer_field(recv: str) -> bool:
    return re.search(r"(next|prev)\)?$", recv) is not None


def line_of(src: str, pos: int) -> int:
    return src.count("\n", 0, pos) + 1


def main() -> int:
    for path in FILES:
        src = path.read_text()
        rel = path.relative_to(ROOT)

        print(f"== {rel}: atomic writes to next/prev")
        for m in WRITE_CALL.finditer(src):
            recv = receiver(src, m.start())
            if is_node_pointer_field(recv):
                orders = ORDERING.findall(src[m.end():m.end() + 300])[:2]
                print(f"  {line_of(src, m.start()):5}: {recv}.{m.group(1)}  {orders}")

        print(f"== {rel}: non-atomic writes into nodes (check each touches a fresh node)")
        for i, text in enumerate(src.splitlines(), 1):
            if NON_ATOMIC.search(text) and not text.lstrip().startswith("//"):
                print(f"  {i:5}: {text.strip()}")

        print(f"== {rel}: loads of next/prev")
        for m in LOAD_CALL.finditer(src):
            recv = receiver(src, m.start())
            if is_node_pointer_field(recv):
                mark = "   <-- Relaxed: check by hand" if m.group(1) == "Relaxed" else ""
                print(f"  {line_of(src, m.start()):5}: {recv[-40:]}.load({m.group(1)}){mark}")
        print()
    return 0


if __name__ == "__main__":
    sys.exit(main())
