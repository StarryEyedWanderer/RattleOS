# Milestone 20 — RFS-20 persistent record store

Restricted foundation for the independent x86-64 kernel. One vCPU, no
Linux, offline, development-only. Inherits Trust19 and keeps earlier
profiles and strict deny-all admission unchanged. User-reported
Trust19 QEMU conformance included repeated kernel WP/NX tests, successful
bounded calls, deliberate PIT timeout/recovery and clean shutdown.

## On-disk contract

One dedicated 1 MiB raw lab disk, 2,048 512-byte sectors. An exact
read-only header, ASCII `RATTLEOS-RFS20-v1` followed by zero padding,
occupies LBA 0. Slots 0–31 have two copies at LBA `1 + 2*slot + bank`.
Only sectors 1–64 may be written. Slot zero is reserved for kernel tests;
user slots 1–31 hold 1–64 printable nonspace ASCII bytes or a tombstone.
Maximum user capacity is 1,984 payload bytes. Other sectors are unused.

Each nonblank sector:

| Byte range | Meaning |
|---|---|
| 0–7 | ASCII RFS20REC |
| 8–11 | little-endian slot index |
| 12–15 | little-endian version (2–2^32-1) |
| 16–19 | kind (0 tombstone, 1 record) |
| 20–23 | byte length (0 for tombstone, 1–64 for payload) |
| 24–87 | payload and zero padding |
| 88–507 | zero padding |
| 508–511 | CRC32 of bytes 0–507 |

An all-zero sector is blank version 1. Invalid format, wrong slot,
invalid payload, nonzero padding or bad CRC gives version 0. A record
version minus one is its logical generation; exhaustion is denied,
never wrapped.

Three total Rattle functions ([source](proof/main.rt),
[AnTT proof](proof/Lib.antt)) drive the actual adapter:

- `recover(a,b)`: 1 selects A, 2 selects B, 0 denies. Only valid
  versions can be selected. Two blanks select A; one invalid copy
  selects the other; two valid nonblank/blank adjacent versions select
  the newer. Equal nonblank, nonadjacent, or two invalid copies deny.
- `slot_sector(slot,bank)`: exactly the bounded pair address or zero.
- `next_version(current,kind,length)`: exactly one more than a valid,
  nonexhausted current version for a valid request, else zero.

The adapter reads and decodes both copies; I/O error is not treated as
invalid-sector evidence. For a put/delete, it validates length/kind,
selects the current copy, generates a new version and writes **only the
other sector**. After one-sector PIO write, ATA FLUSH CACHE and exact
readback of both copies (including unchanged selected old sector) are
required for success. Any failure after the write attempt is explicitly
uncertain, not reported as a successful or definitely failed commit.
A later observation must resolve the state; no automatic retry.

Conditional crash model: if a target write is lost or torn, and validity
checking detects the damage, the old selected sector survives; if the
complete new sector survives, recovery selects its adjacent higher
version. Assumes no cross-sector corruption, reliable observations and
durable flush. CRC32 is not authentication and arbitrary torn data or
malicious manipulation can collide. No multi-record transaction, file
namespace, general filesystem, DMA, device proof or full transaction
refinement is claimed. Actual C parser/transaction adapter, PIO, device,
hardware and toolchain remain trusted. Storage records are data only;
no executable mapping or modified package gate.

## Evidence

Historical Rattle accepted three total source proofs (nine postconditions
and arithmetic obligations); rejected false recovery selection, out-of-range
sector and overflowing generation implementations. The pinned verdict
leaves are 89, 32, and 65 bytes, checked in the final kernel. Authoring
native and link validation used historical proof-derived inputs:

- 66,193 recovery vectors, 4,513 sector vectors, 134,340 version vectors;
- 2,052 interrupted-write prefix cases (all 513 prefix lengths for
  create, replace, delete and re-create), using the same parser and
  transaction adapter with a memory-mocked disk;
- invalid headers, corrupted records, wrong slot, noncanonical padding,
  equal/gapped generations, both copies invalid, exhausted generation,
  invalid requests, I/O failure/uncertain readback and independent slots;
- all ten native kernel regression suites and final ELF, Multiboot and
  Trust19 permission checks; four host disk safety unit tests.

Actual IDE driver/device execution is not available in the authoring
environment. The user reported successful fresh candidate replay and live
QEMU IDE conformance on revision `df47eb460c752c0bc82a685d93c7860944964b68`,
including `Hello-RattleOS` at generation 1, slot 2 tombstone at generation
2, denial of slot 32, repeat scratch test, bounded result 80 and clean
shutdown. A read after a separate boot was subsequently confirmed in the milestone 21 guest: slot 1 contained Hello-RattleOS at generation 1 and slot 2 was a tombstone at generation 2. The live test deliberately
writes an invalid inactive copy in scratch slot zero, then checks
recovery, normal replacement and a tombstone. This is not a physical
power-loss simulation. All user slots remain unchanged by the test.

## Run

```sh
make -C rattleos/kernel storage20-run
# Build only:
make -C rattleos/kernel storage20-build
```

The build creates `rattleos/kernel/build/storage20.img` once and reuses it
on every run; existing nonmatching header, file size, link or concurrent
lock is rejected, not overwritten. Only this lab-generated regular file
is attached. Do not attach a real disk. This profile uses QEMU `pc` with
PIIX IDE polling and writethrough cache rather than earlier q35; network
remains disabled. Automatic proof threads and one guest vCPU remain.

Guest acceptance test:

```text
fsstat
fsput 1 Hello-RattleOS
fsget 1
fsput 2 Persistent
fsget 2
fsdel 2
fsget 2
fsget 32
fstest
run bounded 100 20 81
poweroff
```

The operating system should print `[COMMIT]` after flush and exact
readback, `data=Hello-RattleOS`, then `[EMPTY]` for tombstoned slot 2,
and deny slot 32. Scratch conformance should pass. The RFX leaf should
return 80. Once powered off, repeat `make -C rattleos/kernel storage20-run`
and run `fsget 1`, `fsget 2`, `fsstat`, `poweroff` to verify the same
record and tombstone survive a separate boot. Do not remove the disk
file if you want the records to persist. Build evidence lives in
`build/storage20-kernel-*/out/` including `storage20-contract.json`.
