#!/usr/bin/env python3
"""Milestone 15 development loader build; no automatic trust promotion."""
import hashlib
from pathlib import Path
import build as base

K = base.K
LOADER = K/"loader"
EXPECTED = bytes.fromhex("8bcf8bf683fa01740333c0c383ff06720333c0c383c1013bf1740333c0c3488bc6c3")
EXPECTED_SHA = "6e0f84195f202a280d107f0b2534e2b3f39148d95aa5fa4f35d5b99f05dd8319"


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def replace_once(source, old, new):
    require(source.count(old) == 1, "Unexpected loader composition root")
    return source.replace(old, new, 1)


def compose(out):
    # Historical baseline remains byte-for-byte intact. The new composition
    # root explicitly selects the replacement loader, never the old runner.
    source = (K/"kernel.c").read_text()
    source = replace_once(source, '#include "userspace/runtime.inc"', '#include "loader/runtime.inc"')
    source = replace_once(source, "RattleOS 0.0.8 - Verified admission lab", "RattleOS 0.0.9 - Loader foundation lab")
    source = replace_once(source, '    if(!gate_test())fail("Proof-based admission gate");',
        '    if(!loader_boot_test())fail("Loader foundation boot test");\n'
        '    if(!gate_test())fail("Proof-based admission gate");\n'
        '    if(loader_completed!=14)fail("Loader phase completion count");\n'
        '    print("[PASS] All 14 entries followed six proved loader phases; frames reclaimed\\n");')
    path = out/"kernel15.c"
    path.write_text(source)
    return path


def link_and_test_build(out, elf_leaf):
    # This helper is only a link/native-test stage, not proof replay.
    base.check_hash(out/"loader.bin", EXPECTED_SHA)
    base.run("as", "--64", LOADER/"leaf.S", "-o", "loader-leaf.o", cwd=out)
    base.link_checked_payloads(out, kernel_source=compose(out), extra_objects=("loader-leaf.o",))
    raw = (out/"kernel64.elf").read_bytes()
    # The candidate ELF reader caps verdicts at 2 MiB; the kernel load map is
    # checked independently, and this linked development image fits that cap.
    elf_leaf(raw, "rattle_loader_advance", EXPECTED)
    print("[PASS] Exact 34-byte loader transition leaf in final kernel", flush=True)
    base.run("gcc", *base.NATIVE_FLAGS, LOADER/"tests/protocol_test.c", base.TESTS/"start.S",
             "loader-leaf.o", "-o", "loader-test", cwd=out)


def prepare_leaf(repo, tools, bwrap, work, out, prove, negative_proof, elf_leaf):
    print("Replaying milestone 15 loader transition theorem...", flush=True)
    src = LOADER/"proof"
    prove(base.sandbox_command(bwrap, tools, repo, src, out), out, "loadercore", "loader")
    negative_proof(repo, tools, bwrap, work, out, src, "loadercore", "loader",
                   "if evidence != 1 { return 0; }", "if evidence != 1 { return event; }")
    raw = (out/"loader-linux").read_bytes()
    offset = elf_leaf(raw, "loadercore::advance", EXPECTED)
    code = raw[offset:offset+len(EXPECTED)]
    require(code == EXPECTED and hashlib.sha256(code).hexdigest() == EXPECTED_SHA,
            "Loader machine code differs; review required")
    (out/"loader.bin").write_bytes(code)
    print("[PASS] Fresh proved loader verdict contains exact historical audited code", flush=True)


def prepare(repo, tools, bwrap, work, out, prove, negative_proof, elf_leaf):
    prepare_leaf(repo, tools, bwrap, work, out, prove, negative_proof, elf_leaf)
    link_and_test_build(out, elf_leaf)
