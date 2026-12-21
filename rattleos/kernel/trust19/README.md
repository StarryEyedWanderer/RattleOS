# Milestone 19 — kernel trust foundation

Development-only x86-64, one vCPU, offline. Extends IRQ18 without replacing
earlier profiles or enabling strict admission. The user reported milestone
18 success-port shutdown, exact finite worker grants, intentional timer
timeout/reclamation and no unexpected user faults.

## Checked decisions

| Total Rattle function | Contract |
|---|---|
| kernel_flags | Valid page within the aligned kernel image: exact supervisor RX, RO+NX or RW+NX flags; invalid page/boundaries return zero |
| boot_span | Exactly the valid nonzero span of at most 64 KiB within [4 KiB, 2 MiB), with no overflow |
| record_next | At least 20 payload bytes, four-byte size header, exact bounded forward progress, or zero on invalid input |

See [Rattle source](proof/main.rt) and [AnTT proof](proof/Lib.antt). Ten
postconditions and totality establish the scalar decisions for all inputs,
not the correctness of observations or the full parser/CPU. The boot
adapter checks pointer spans before reading any boot-record fields.
The existing parser checks record header availability and delegates
record advance to Rattle before reading the record. Boot firmware/memory
contents themselves remain trusted.

The kernel's linker aligns three permission regions. Before allocator
testing and before the PIC/PIT scheduler is enabled, the C adapter
installs a 4 KiB low page table using the exact proved flags, splits
the seven existing pool PDEs, removes low memory and the post-image gap
from the first 2 MiB, and removes the unused bootstrap mappings from
16–64 MiB. The shared supervisor mapping is preserved in the user CR3;
the inherited root audit now checks the entire low table as well as
the pool. CR3 is reloaded; CR0.WP and EFER.NXE are required. Entire
kernel data pages remain supervisor-only writable and NX. The bootstrap
before sealing still uses its old broad mappings.

The guest performs two actual same-byte write attempts to read-only
kernel text and constants; only the exact WP exception site/address
may resume. It also attempts a fetch from a fixed NX data address;
only the exact supervisor instruction-fetch page fault can resume at
the designated RET. The data bytes are UD2, failing closed if
execute permission was accidentally enabled. These probes are trusted
kernel tests, not unchecked ring-3 code. IRQ18's existing exact-probe
route is reused with the specifically checked NX observation.

## Evidence and limits

Historical Rattle proved the three functions and rejected deliberate
writable-text, out-of-bounds boot pointer and truncated-record variants.
The verified verdict supplied exact 106-, 67-, and 67-byte leaves,
pinned and checked in the final kernel ELF. Native authoring validation
passed:

- 684,134 page-flag inputs;
- 12,582,930 boot-span inputs;
- 2,149,433 record inputs;
- synthetic memory-map rejection (truncation and oversize), reservation
  overlap and allocator regression checks;
- the existing allocator, scheduler, gate, IRET, loader, RFX, memory17
  and IRQ18 native tests;
- final kernel linking with historical proof-derived inputs, ELF
  permission region audit, exact probe bytes, two malformed layouts
  rejected, and Multiboot segment identity checks.

Fresh candidate replay and actual guest execution are still required.
The build writes `trust19-layout.json` and `trust19-ledger.json`, with
toolchain and logic digests, exact proof/artifact identities and the two
inherited RFX model reports. These reports disclose their native
natural-number extension and do not constitute a complete trust audit.

The C/assembly bridge, pre-seal bootstrap, page walker/TLB and hardware,
QEMU and bootloader, compiler, checker, logic libraries, native
extensions, and host tooling remain trusted. No general machine
correspondence, full kernel proof, hardware or DMA/SMP theorem is claimed.
No new production admission policy is authorized. Strict mode remains
deny-all.

## Run

```sh
make -C rattleos/kernel trust19-run
# Or build only:
make -C rattleos/kernel trust19-build
```

In the guest:

```text
truststats
trusttest
truststats
run bounded 100 20 81
irqtest
memstats
poweroff
```

Kernel WP probes should start at 2 and data NX probes at 1; each
successful `trusttest` adds two and one respectively. The older pool
write-protection test has a separate semantics but shares the general
WP counter. The bounded result should be 80, loader roles zero, and
intentional ring-3 timeout reported separately. Use workers paused for
`irqtest`. Any other kernel exception is fatal. Evidence lives under
`build/trust19-kernel-*/out/`. Automatic host proof worker selection
is unchanged; guest remains one vCPU.


## User-reported conformance

The candidate build on revision `baabd69446be02ee3dbbabb9ffbffd934e1c460a` booted and passed the full guest suite. The kernel mapped 9 RX, 90 RO+NX and 132 RW+NX pages. Kernel WP/data NX probe counts were 2/1 at boot and 4/2 after `trusttest`; the older pool probe was also counted. The bounded result was 80, repeat IRQ test deliberately exhausted its user grant and reclaimed memory, loader roles returned to zero, and the guest exited through the success port. This is user-reported lab evidence, not independent formal hardware verification.
