# Why the Lean model matches the Rust code

The theorems in [`Visibility.lean`](Visibility.lean) are proved for every `Model`: every
structure that satisfies the axioms listed in the `Model` definition. To conclude
something about ArcShift, one more step is needed:

> **Every execution of the Rust code gives rise to a `Model`.**

This step is argued by inspection, not machine-checked. This document writes the
inspection down so it can be reviewed and repeated. It has three parts:

1. **[The abstraction map](#1-the-abstraction-map).** Given an execution of the Rust
   program, how to read off each component of a `Model`: its events, pointer values,
   happens-before order, node numbering, and so on.
2. **[Discharging the axioms](#2-discharging-the-axioms).** For each axiom of `Model`, why
   the structure read off in part 1 satisfies it, and exactly which code to check.
3. **[Mapping the operations](#3-mapping-the-operations).** Why the `Update` and `Get`
   structures describe what `ArcShift::update` and `ArcShift::get` actually do.

[Section 4](#4-re-checking-after-a-code-change) is a checklist of code changes that would
break the argument. [Section 5](#5-inspection-record) records the most recent inspection.

Line numbers refer to `arcshift/src/lib.rs` at commit `d32608d`. They drift as the code
changes, so each reference also names the function.

---

## 1. The abstraction map

An *execution* of the Rust program is what the C++20 memory model (which Rust adopts for
its atomics) describes: a set of memory events, with happens-before, reads-from and
modification order relations between them. The table says how each part of a `Model` is
read off such an execution.

| Lean (`Model` field) | Rust |
|---|---|
| `Event` | A memory event on a node's `next` or `prev` field: an atomic load, store or `compare_exchange`, or a non-atomic write that initialises the field. Plus one marker event per node for its publication (below). Events on other fields (counts, payload) are left out; they aren't needed. |
| `Loc.next n`, `Loc.prev n` | The `next` and `prev` fields (`ItemHolder::next`, `ItemHolder::prev`) of the node numbered `n`. |
| node number `n` | Nodes are numbered by allocation, in chain order. The node allocated by `ArcShift::new`/`from_box` is 0. The node a successful `do_update` CAS links behind node `k` is `k+1`. Numbers never change: when the janitor splices a node out, the remaining nodes keep their numbers. |
| pointer value `Option Nat` | `undecorate(p)` of the raw pointer `p`: null is `none`, and a pointer to node `m` is `some m`. The low 3 bits (the `ItemStateEnum` decoration) are dropped. |
| `writes e ℓ v` | `e` stores `v` to `ℓ`: a `store`, a *successful* `compare_exchange` (its new value), or an initialising write. |
| `reads e ℓ v` | `e` loads `v` from `ℓ`: a `load`, or any `compare_exchange` (successful or not: the value it observed). |
| `isSC e` | `e` is a load with `Ordering::SeqCst`, or a `compare_exchange` whose ordering for the outcome that occurred is `SeqCst`. |
| `hb`, `rf`, `mo` | Happens-before, reads-from and modification order, as defined by the C++20 memory model. |
| `numNodes` | The number of nodes allocated in the execution. |
| `val n` | The payload (`ItemHolder::payload`) of node `n`. |
| `publish 0` | The return of `ArcShift::new` (or `from_box`), which hands out node 0. |
| `publish (k+1)` | The successful `item.next.compare_exchange` in `do_update` (line 2718) that links node `k+1` behind node `k`. |
| `initNext n` | The write of null into node `n`'s `next` by its constructor: `next: Default::default()` in `make_sized_holder` (line 851), or `addr_of_mut!((*item_holder_ptr).next).write(...)` in `make_unsized_holder_from_box` (line 798) and `make_sized_holder_from_box` (line 919). |
| `isInitOf e n` | `e` is one of node `n`'s initialising writes: `initNext n`, the constructor's write of `prev` (lines 793, 852, 914), or `do_update`'s `(*val).prev = ...` (line 2701), which runs before the node is published. |

Two judgment calls in this map:

- **Decoration bits are dropped.** The proof only needs the pointer part. Section 2.2 checks
  that `decorate`/`undecorate` really leave that part unchanged.
- **Nodes are identified by allocation, not address.** This is sound as long as a node's memory
  isn't reused while someone still holds a pointer to it, which is ArcShift's memory-safety
  property. That property is outside this proof; the loom, shuttle and Miri test suites target it.

---

## 2. Discharging the axioms

### 2.1 Memory-model axioms

These say nothing specific about ArcShift. They hold because the abstraction map uses the C++20
memory model's own `hb`, `rf` and `mo`, and these are rules of that model. Checking them means
reading the standard, not the code.

| Axiom | Source in the C++20 memory model |
|---|---|
| `hb_trans`, `hb_irrefl` | Happens-before is transitive and acyclic. |
| `hb_wf`, `mo_wf` | The executions considered are finite, or finite prefixes of infinite ones. |
| `mo_trans`, `mo_irrefl`, `mo_total` | Each atomic object has a single total modification order. |
| `writes_fun` | Each event writes at most one location, one value. A CAS writes the location it targets. |
| `rf_val`, `read_has_rf` | Every read takes its value from exactly one write to the same location. |
| `coherence_ww` | Write-write coherence ([intro.races]). |
| `coherence_wr` | Write-read coherence ([intro.races]). It applies to all atomic orderings, including `Relaxed`. |
| `rmw_atomic` | An atomic read-modify-write reads the last value before its own write in modification order ([atomics.order]). |
| `sc_rf_hb` | See below. |

`sc_rf_hb` ("a `SeqCst` read happens-after the write it reads") needs two cases:

- **The write is atomic.** Every write to `next` or `prev` after initialisation is `SeqCst`
  (section 2.2). A `SeqCst` read of a `SeqCst` write, or of an RMW in its release sequence,
  synchronizes-with it, which implies happens-before.
- **The write is a non-atomic initialising write.** A read that is not happens-after it would
  be a data race, which Rust rules out (it would be undefined behaviour). This leans on the
  memory-safety assumption.

### 2.2 Writes to `next`: `next_write_shape`, `append_writes`, `init_unique_next`, `initNext_writes`

**Step 1: inventory.** Find every write to a `next` field. Grep for `.next` followed by `store`,
`swap`, `compare_exchange` or `fetch_`, including calls split across lines (`self\n.next\n.compare_exchange`),
and for initialisations of `next` in constructors. Make sure no other code writes the whole
`ItemHolder` after construction. [`inventory.py`](inventory.py) prints these lists (run
`python3 lean/visibility/inventory.py` from the repository root). The complete list:

| Site | Kind | Expected (read) value | New (written) value | Pointer part of new value |
|---|---|---|---|---|
| `make_sized_holder` (851), `make_unsized_holder_from_box` (798), `make_sized_holder_from_box` (919) | Initialisation | — | `null` | null |
| `do_update` (2718) | CAS, `SeqCst` | `cur_next`, checked `undecorate(cur_next).is_null()` at 2688 | `decorate(val_dummy, ...)` | the new node, non-null |
| `ItemHolder::set_next` (1155) | CAS, `SeqCst` | `prior_next` | `decorate(undecorated_new_next, ...)` | `start_ptr` of the janitor (2320), a live node, non-null |
| `lock_node_for_gc` (1282) | CAS, `SeqCst` | `cur_next` | `decorate(undecorate(cur_next), ...)` | same as read |
| `lock_node_for_gc` (1312) | CAS, `SeqCst` | `cur_next` | `decorate(undecorate(cur_next), ...)` | same as read |
| `unlock_node` (1367) | CAS, `SeqCst` on success | `cur_next` | `decorate(undecorate(cur_next), ...)` | same as read |
| `do_drop_payload_if_possible` (2817) | CAS, `SeqCst` | `next_ptr` | `decorate(undecorate(next_ptr), ...)` | same as read |

**Step 2: check the decoration helpers** (`decorate`, 1550; `undecorate`, 1591).
`undecorate(p)` clears the low 3 bits. `decorate(p, e)` replaces the low 3 bits of `p` with `e`.
So `undecorate(decorate(undecorate(p), e)) == undecorate(p)`: the pointer part is unchanged. This
relies on nodes being 8-byte aligned. Nodes are allocated in two ways, and both guarantee it:
`make_sized_holder` uses `Box::new`, and `ItemHolder` is `#[repr(align(8))]`. The other
constructors compute the layout by hand in `get_holder_layout`, which raises the alignment to
`ITEMHOLDER_MIN_ALIGN` (8).

**Step 3: conclude.**
- **`next_write_shape`.** Every non-initialising write is a CAS. It either keeps the pointer part
  it read (the last four rows) or writes a non-null pointer (`do_update`, `set_next`). So it writes
  null only if it read null.
- **`init_unique_next`, `initNext_writes`.** Each constructor writes `next` exactly once, with null.
- **`append_writes`.** `do_update`'s CAS writes the new node into `item.next`, where `item` is the
  node it links behind. By the numbering in section 1, that's node `k+1` written into node `k`.
- **Orderings.** Every successful CAS is `SeqCst`. This is needed for `sc_rf_hb`.

### 2.3 Initialisation: `init_no_reads`, `init_no_self`, `init_hb_publish`, `initNext_isInit`

- **No reads.** The constructors and `(*val).prev = ...` (2701) only write fields. The pointer they
  store comes from a function argument or a local, not from reading a field of the new node.
- **No self-pointers.** `next` starts as null. `prev` is set to the node the update starts from
  (the constructor's `prev` argument) or to `item_ptr` (2701), which is a node already in the chain.
  Neither can be the freshly allocated node.
- **Before publication.** In `update`/`update_box` the node is constructed first and then passed
  to `do_update`. There, `(*val).prev = ...` runs before the CAS in the same thread, so it is
  sequenced-before (hence happens-before) the publication. For node 0, construction happens
  inside `ArcShift::new` before it returns.

`do_update` may write `prev` several times, once per retry of its loop. All of those writes happen
before the CAS succeeds, so they all count as initialisation. The model only requires uniqueness
for `next`'s initialisation, not `prev`'s.

### 2.4 No guessed pointers: `pointer_source`

This is the axiom that needs the most inspection. It says that before an event *uses* node `n`
(reads or writes one of its fields, or writes pointer `n` somewhere), the pointer must have come
from one of three places:

1. **`n`'s publication, in the same thread.** The creating thread keeps using the new node after
   its own `do_update` CAS (for example, `self.item = new_item`), or after `ArcShift::new`.
2. **A `SeqCst` load that returned pointer `n`.**
3. **An earlier event that already used `n`.** This is program order within a thread, or the
   pointer stored in an `ArcShift`/`ArcShiftWeak` handle. A handle can only reach another thread
   through some synchronisation (`thread::spawn`/`join`, a channel, a mutex), which creates
   happens-before.

**How to check it.** `inventory.py` lists every load of `next`/`prev` and marks the `Relaxed`
ones. For every place that dereferences a node pointer (`&*from_dummy(p)`,
`(*p).field`, `p.field.load(...)`) or stores one, trace `p` back to where it came from. Every
origin must be one of:

- the handle's `item` field (`self.item` of `ArcShift`/`ArcShiftWeak`) (case 3);
- the result of a `SeqCst` load, or a `SeqCst` CAS, possibly passed through `undecorate` (case 2);
- a pointer returned by a function whose own results satisfy this rule, such as `do_advance_strong`,
  `do_advance_weak` and `do_update` (cases 2 and 3);
- a node the thread allocated and has already published (case 1).

The only way to break the rule is to dereference a pointer obtained from a `Relaxed` load or a
`Relaxed` CAS failure. Every such load or failure ordering of a `next`/`prev` field, and what is
done with the result:

| Site | Use of the loaded value |
|---|---|
| `get` (3376, 3388), `shared_get` (3416, 3433), `reload` (3550, 3560) | Null check only. If non-null, the slow path reloads with `SeqCst`. |
| `set_next` (1152) | Only the expected value of the following CAS. On failure the CAS returns a fresh value with `SeqCst` failure ordering. |
| `unlock_node` (1352), and its CAS failure (1371, `Relaxed`) | Only the expected value of the CAS. The failure value is discarded. |
| `do_drop_payload_if_possible` (2801) | Only the decoration check and the expected value of the CAS. |
| `debug_all_to_left` (1194) | Test-only code (`#[cfg(test)]`). |

None of these dereferences the loaded pointer. Every other load of a `next` or `prev` field in
`lib.rs` is `SeqCst`. That includes the debug-only `debug_validate` at the end of the file, which
also runs only in tests.

The pointers stored into fields come from the sources above too:
- `do_update`'s CAS stores the thread's own new node;
- `set_next(start_ptr)` stores the janitor's start node. The janitor (`do_janitor_task`) is started on
  a node returned by `do_advance_strong` (`advance_strong_helper2`), by `do_advance_weak`
  (`do_drop_weak`), or on the node `do_update` just published;
- `prev.store(new_predecessor_ptr)` (2458) stores a node the janitor reached through `SeqCst`
  loads of `prev`;
- `(*val).prev = item_ptr` stores a node returned by `do_advance_strong`.

`ArcShiftCell` (in `cell.rs`) only uses the `ArcShift` API and doesn't touch node fields directly.

### 2.5 `access_exists`

Every accessed node was allocated, so its number is below `numNodes` (the number of allocated
nodes). This holds by definition of the numbering.

---

## 3. Mapping the operations

### `Update`

An `Update` is one call to `ArcShift::update` or `ArcShift::update_box`. Both create the new node
(`make_sized_holder` or `make_sized_or_unsized_holder_from_box`) and then call `do_update` with a
factory that always returns that node.

| `Update` field | Rust |
|---|---|
| `start`, `finish` | Entry to and return from `update` / `update_box`. |
| `pred` | The node whose `next` the successful CAS in `do_update` wrote. |
| `start_cas`, `cas_finish` | The successful CAS happens inside the call. `do_update` loops until a CAS succeeds and returns only after it (the `Ok` branch at 2724). |
| `value`, `payload` | The constructor stores the value as the new node's payload. Nothing changes it afterwards: `try_get_mut` is the only way to get `&mut T`, and the proof assumes it isn't used. |

`rcu` and `rcu_maybe` also go through `do_update`, but they are not covered: their factory may
return `None`, which means no CAS happens at all.

### `Get`

A `Get` is one call to `ArcShift::get`. The claim to check is: *whatever path `get` takes, it
returns the payload of a node `node`, after a load of `node.next` that returned null.*

- **Fast path (3376).** `get` loads `self.item`'s `next` with `Relaxed`. If the pointer part is null,
  it returns `self.item`'s payload. `lastRead` is that load, and `node` is `self.item`.
- **Slow path.** `get` calls `advance_strong_helper2`, which calls `do_advance_strong`, which calls
  `do_advance_impl`.
  - `do_advance_impl` returns `item_ptr` only right after loading `item.next` with `SeqCst` and
    seeing null (1854–1863).
  - On the way, `do_advance_strong`'s closure reloads `b.next` (2027). If that is no longer null,
    it returns `false`, and `do_advance_impl` loops and walks further right.
  - `advance_strong_helper2` may run the janitor and then call `do_advance_strong` again. Its final
    `item_ptr` is always the result of the most recent `do_advance_strong`.
  - It stores that pointer in `self.item` and returns its payload. `lastRead` is the last null load
    of `item_ptr.next`, and `node` is `item_ptr`.

In both cases the load comes after the call starts, in program order (`start_read`), and the
returned value is the node's payload (`Get.result`).

`shared_get` is not covered. It reaches its result by a different route (`slow_shared_get`), which
would need its own mapping.

---

## 4. Re-checking after a code change

The argument above depends on the following facts about `lib.rs`. If a change touches any of them,
redo the matching part of section 2 or 3.

- [ ] Any new write to a `next` field: a `store`, a new CAS, `swap`, `fetch_*`, or a new constructor (section 2.2).
- [ ] Any change to the new value of an existing CAS on `next`, or to `decorate`/`undecorate`/`ITEMHOLDER_MIN_ALIGN` (section 2.2).
- [ ] Any CAS on `next` or store to `prev` whose success ordering is no longer `SeqCst` (sections 2.1, 2.2).
- [ ] Any new `Relaxed` load of `next`/`prev`, or `Relaxed` CAS failure ordering, whose result is dereferenced or stored (section 2.4).
- [ ] Any new way of obtaining a node pointer that doesn't go through a handle or a `SeqCst` load (section 2.4).
- [ ] Any change to the order of construction, `(*val).prev = ...` and the CAS in `update`/`do_update` (section 2.3).
- [ ] Any change to how `get` decides which node's payload to return (section 3).
- [ ] Any new way to mutate a published payload (section 3).

Start a re-check by running `inventory.py` and comparing its output with the tables in
sections 2.2 and 2.4.

Some of these checks could be automated with debug assertions under the `validate` feature. For
example, each CAS on `next` could assert that the pointer part it writes is either unchanged or
non-null. The existing loom and shuttle suites would then exercise those assertions.

---

## 5. Inspection record

**Commit `d32608d` (2026-12-13): all checks in section 4 hold.**

| Check | Result |
|---|---|
| Writes to `next` | Exactly the six CASes in section 2.2, plus the three constructor initialisations. No `store`, `swap` or `fetch_*` on `next`. The only non-atomic writes into a node are in the constructors, the payload copies into a fresh node, and `(*val).prev = ...` in `do_update` before publication. |
| New values of the CASes, decoration helpers, alignment | As in section 2.2. `decorate`/`undecorate` keep the pointer part. Both allocation paths are 8-byte aligned. |
| Orderings | All six CASes on `next` and the one `prev.store` are `SeqCst` on success. The only `Relaxed` failure ordering is in `unlock_node`, and its failure value is discarded. |
| `Relaxed` loads | Exactly the ten in section 2.4. None of their results is dereferenced or stored. |
| Sources of node pointers | Every handle (`ArcShift`, `ArcShiftWeak`, `SharedGetGuard`'s `LightCloned`) is built from a fresh allocation, from another handle's pointer (`do_clone_weak`, `downgrade`), from `do_update`, or from `do_advance_strong`/`do_advance_weak`/`do_upgrade_weak`/`slow_shared_get`, which follow `next` with `SeqCst` loads. The janitor's pointers come from `SeqCst` loads of `prev` and from these handles. `cell.rs` only uses the `ArcShift` API. |
| Construction order | `update`/`update_box` build the node, then call `do_update`. There the `prev` write comes before the CAS in the same thread. |
| Which node `get` returns | As in section 3, on both the fast and the slow path. |
| Payload mutation after publication | Payloads are dropped only after a node's strong count reaches zero, and a `get` holds a strong reference to the node it returns. `rcu_maybe` overwrites the payload only of a node that was never published. `try_get_mut` is the documented exclusion. |

Two observations that don't affect the argument:
- `reload` tested `next.is_null()` without `undecorate`, unlike `get` and `shared_get`. A null
  `next` carrying decoration bits (set while a janitor holds the lock on the newest node) then
  took the slow path unnecessarily, though it still returned the right result. Fixed after this
  inspection: `reload` now tests `undecorate(next).is_null()` as well. The change doesn't move
  any line referenced in this document.
- The doc comment on `ItemHolder` says flags are stored in "the lower 2 bits", but the decoration
  uses the lower 3 bits (`& 7`, and `ITEMHOLDER_MIN_ALIGN` is 8). The code is consistent; only the
  comment is stale.
