#!/usr/bin/env python3
"""Milestone 17: single-CPU ownership/permission gate for the physical pool."""
import hashlib
import build as base
import target_build as target

K=base.K
MEM=K/"memory17"
replace_once=target.replace_once
require=target.require
LEAVES={
    "owner_step": (bytes.fromhex("83fa01740333c0c383f901740333c0c385ff751683fe017506b802000000c383fe027506b804000000c383ff01751683fe037506b803000000c383fe047506b801000000c383ff02750b83fe057506b802000000c383ff03750b83fe067506b801000000c333c0c3"), "dd5d49f6177f39a912ddee8a5b5c489fa1acf1e48e5f33f9af2bfd30c83c5c7d"),
    "flags": (bytes.fromhex("85ff750b48b80300000000000080c383ff04750b48b80300000000000080c383ff0c750b48b80300000000000080c383ff08750b48b80100000000000080c383ff05750b48b80700000000000080c383ff0e750b48b80700000000000080c383ff097506b805000000c333c0c3"), "7168371ea50c9586d072c7b8a161dd277f08478b69dc46976b456b8803244839"),
    "pair_ok": (bytes.fromhex("8bcf8bd681ff00020000730333c0c381ff00100000720333c0c381fe00020000730333c0c381fe00100000720333c0c33bca750333c0c3b801000000c3"), "92482d7446f61ff8fd3bbc6afdcff202808553fe7f5eea25dbf10c1a4f30c024"),
}


def compose(out):
    source=target.compose(out).read_text()
    source=replace_once(source,'#include "memory/allocator.h"','#include "allocator17.h"')
    allocator=(K/"memory/allocator.h").read_text()
    allocator=replace_once(allocator,'static uint8_t states[LAST];','static uint8_t states[LAST];\nstatic uint8_t mem17_roles[LAST];')
    allocator=replace_once(allocator,'    uint32_t old=states[p];','    if(mem17_roles[p])return 0; // loader ownership guards generic free/alloc\n    uint32_t old=states[p];')
    (out/"allocator17.h").write_text(allocator)
    source=replace_once(source,'#include "target/runtime.inc"','#include "memory17/runtime.inc"')
    source=replace_once(source,'#include "arch/x86_64/interrupts.inc"','#include "interrupts17.inc"')
    interrupts=(K/"arch/x86_64/interrupts.inc").read_text()
    interrupts=replace_once(interrupts,'    if((f->cs&3)==3) return user_interrupt(f);',
        '    if((f->cs&3)==3) return user_interrupt(f);\n    if(mem17_probe_exception(f))return f;')
    (out/"interrupts17.inc").write_text(interrupts)
    old=(K/"loader/protocol.inc").read_text()
    prefix,sep,rest=old.partition('static int loader_mappings(')
    require(sep,"Loader mapping boundary changed")
    _,sep,contents=rest.partition('static int loader_contents(')
    require(sep,"Loader contents boundary changed")
    contents,sep,_=contents.partition('static int loader_reclaim(')
    require(sep,"Loader reclaim boundary changed")
    (out/"protocol17.inc").write_text(prefix+'#include "memory17/pages.inc"\n#include "memory17/mappings.inc"\n'+
        'static int loader_contents('+contents+'#include "memory17/reclaim.inc"\n')
    runner=(K/"target/runner.inc").read_text()
    runner=replace_once(runner,'    user_pt[0]=(uint64_t)user_phys[0]*4096|PTE_P|PTE_U;',
        '    if(!mem17_seal_code())goto rejected;')
    (out/"runner17.inc").write_text(runner)
    source=replace_once(source,"RattleOS 0.0.10 - Freestanding target lab","RattleOS 0.0.11 - Memory and privilege lab")
    source=replace_once(source,'    if(!user_arch_init()) fail("CPU lacks SYSCALL or NX support");',
        '    if(!user_arch_init()) fail("CPU lacks SYSCALL or NX support");\n'
        '    if(!mem17_setup())fail("Memory17 identity split");')
    source=replace_once(source,'    if(!loader_boot_test())fail("Loader foundation boot test");',
        '    if(!mem17_boot_test())fail("Memory17 ownership and privilege conformance");\n'
        '    if(!loader_boot_test())fail("Loader foundation boot test");')
    source=replace_once(source,'    user_stats();','    mem17_stats();\n    user_stats();')
    source=replace_once(source,'#include "parse16.inc"','#include "parse17.inc"')
    parse=(out/"parse16.inc").read_text()
    parse=replace_once(parse,'          "rfxstats      RFX-2 profile and completed calls\\n"',
        '          "rfxstats      RFX-2 profile and completed calls\\n"\n'
        '          "memtest       Retest ownership, alias checks and hardware WP\\n"\n'
        '          "memstats      Pool protection and outstanding loader roles\\n"')
    (out/"parse17.inc").write_text(parse)
    source=replace_once(source,'#include "commands16.inc"','#include "commands17.inc"')
    commands=(out/"commands16.inc").read_text()
    commands=replace_once(commands,'    } else if(n==1 && eq(a[0],"rfxstats")) rfx_info();',
        '    } else if(n==1 && eq(a[0],"memtest")) {\n'
        '        if(!mem17_boot_test())fail("Memory17 conformance");\n'
        '    } else if(n==1 && eq(a[0],"memstats")) mem17_stats();\n'
        '    else if(n==1 && eq(a[0],"rfxstats")) rfx_info();')
    (out/"commands17.inc").write_text(commands)
    (out/"boot17.S").write_text((out/"boot16.S").read_text()+'\n.global pml4,pdpt\n')
    p=out/"kernel17.c";p.write_text(source);return p


def link_and_test_build(out,elf_leaf,compose_fn=compose,extra_objects=(),boot_name="boot17.S",linker_source=None):
    for n,(code,sha) in LEAVES.items():
        base.check_hash(out/(n+".bin"),sha)
    base.run("as","--64",MEM/"leaves.S","-o","memory17-leaves.o",cwd=out)
    target.link_and_test_build(out,elf_leaf,compose_fn=compose_fn,extra_objects=("memory17-leaves.o",*extra_objects),boot_name=boot_name,linker_source=linker_source)
    raw=(out/"kernel64.elf").read_bytes()
    for n,(code,sha) in LEAVES.items():
        elf_leaf(raw,"rattle_mem_"+n,code)
    print("[PASS] All three exact memory policy leaves in final kernel",flush=True)
    base.run("gcc",*base.NATIVE_FLAGS,MEM/"tests/native.c",base.TESTS/"start.S",
        "memory17-leaves.o","-o","memory17-test",cwd=out)


def prepare_evidence(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf):
    target.prepare_evidence(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf)
    src=MEM/"proof"
    prove(base.sandbox_command(bwrap,tools,repo,src,out),out,"memcore","memory17")
    for n,before,after in (
        ("owner","if quiet != 1 { return 0; }","if quiet != 1 { return 2; }"),
        ("flags","if role_view == 8 { return 9223372036854775809; }","if role_view == 8 { return 9223372036854775811; }"),
        ("pair","if code == stack { return 0; }","if code == stack { return 1; }")):
        negative_proof(repo,tools,bwrap,work,out,src,"memcore","memory17-"+n,before,after)
    raw=(out/"memory17-linux").read_bytes()
    for n,(code,sha) in LEAVES.items():
        offset=elf_leaf(raw,"memcore::"+n,code)
        actual=raw[offset:offset+len(code)]
        require(hashlib.sha256(actual).hexdigest()==sha,"Memory17 code changed")
        (out/(n+".bin")).write_bytes(actual)
    print("[PASS] Fresh full-width ownership, flags and frame-pair proofs; exact audited leaves",flush=True)


def prepare(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf):
    prepare_evidence(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf)
    link_and_test_build(out,elf_leaf)
