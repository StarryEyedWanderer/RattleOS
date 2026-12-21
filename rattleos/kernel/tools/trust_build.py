#!/usr/bin/env python3
"""Milestone 19: early kernel W^X and proved boot-parser boundaries."""
import hashlib,json
import build as base
import irq_build as irq
import trust_audit as audit
K=base.K
TRUST=K/"trust19"
require=irq.require
replace_once=irq.replace_once
LEAVES={
    "kernel_flags": (bytes.fromhex("448bc7448bce8bd2448bd181fe00010000770333c0c3443bca760333c0c3413bd2760333c0c381f900020000760333c0c381ff00010000730333c0c3453bc2720333c0c3453bc17306b801000000c3443bc2730b48b80100000000000080c348b80300000000000080c3"), "9baadf6d4590ffd0376483fa582b4f13235de6a9300f8c615e3333356dec46e3"),
    "boot_span": (bytes.fromhex("8bcf8bd681ff00100000730333c0c381ff00002000720333c0c385f6750333c0c381fe00000100760333c0c3b8000020002bc1488bc83bd1760333c0c3b801000000c3"), "ef14a72e17ce0812ce687ac06ba14018e9f93d75d9b1d198469a6ded912e9de0"),
    "record_next": (bytes.fromhex("8bcf448bc6448bca81fe00000100760333c0c381ff00000100760333c0c383fa14730333c0c381fa00000100760333c0c383c1044103c9413bc8760333c0c3488bc1c3"), "d23cc1e4d847f29eb7f5093dfb77f1a874b0cc6fae13502da16976360b3f6992"),
}


def compose(out):
    src=irq.compose(out).read_text()
    src=replace_once(src,'#include "allocator17.h"','#include "allocator19.h"')
    allocator=(out/"allocator17.h").read_text()
    allocator=replace_once(allocator,'static uint8_t states[LAST];',
        'extern uint32_t rattle_boot_boot_span(uint32_t,uint32_t);\n'
        'extern uint32_t rattle_boot_record_next(uint32_t,uint32_t,uint32_t);\n'
        'static uint8_t states[LAST];')
    allocator=replace_once(allocator,'            if (size<20 || size>length-pos-4) goto invalid;',
        '            uint32_t next=rattle_boot_record_next(pos,length,size);\n'
        '            if(!next)goto invalid;')
    allocator=replace_once(allocator,'            pos+=size+4;','            pos=next;')
    (out/"allocator19.h").write_text(allocator)
    src=replace_once(src,'#include "memory/boot_map.inc"','#include "trust19/boot_map.inc"')
    src=replace_once(src,'#include "runtime18.inc"','#include "runtime19.inc"')
    src=replace_once(src,'#include "sched18/interrupts.inc"','#include "interrupts19.inc"')
    src=replace_once(src,'RattleOS 0.0.12 - Interrupt and scheduler lab','RattleOS 0.0.13 - Kernel trust foundation')
    pages=(out/"pages18.inc").read_text()
    pages=replace_once(pages,'static int mem17_roots(int split) {\n','''#include "trust19/mapping.inc"
static int mem17_roots(int split) {
''')
    pages=replace_once(pages,'        if(split&&i>=1&&i<=7)d=(uintptr_t)mem17_direct[i-1]|3;',
        '        if(split&&i==0)d=(uintptr_t)trust19_low|3;\n'
        '        if(split&&i>=1&&i<=7)d=(uintptr_t)mem17_direct[i-1]|3;\n'
        '        if(split&&i>=8)d=0;')
    pages=replace_once(pages,'    if(!mem17_ready||!mem17_roots(1))return 0;',
        '    if(!mem17_ready||!mem17_roots(1)||!trust19_check_low())return 0;')
    pages=replace_once(pages,'    for(unsigned i=1;i<=7;i++)pd[i]=(uintptr_t)mem17_direct[i-1]|3;',
        '    for(unsigned i=1;i<=7;i++)pd[i]=(uintptr_t)mem17_direct[i-1]|3;\n'
        '    if(!trust19_install_low())return 0;')
    (out/"pages19.inc").write_text(pages)
    protocol=replace_once((out/"protocol18.inc").read_text(),'#include "pages18.inc"','#include "pages19.inc"')
    (out/"protocol19.inc").write_text(protocol)
    rt=replace_once((out/"runtime18.inc").read_text(),'#include "protocol18.inc"','#include "protocol19.inc"')
    rt=replace_once(rt,'#include "sched18/conformance.inc"','#include "sched18/conformance.inc"\n#include "trust19/conformance.inc"')
    (out/"runtime19.inc").write_text(rt)
    interrupts=(K/"sched18/interrupts.inc").read_text()
    interrupts=replace_once(interrupts,'observed&&mem17_probe_matches(f)?1u:0u',
        'observed&&(mem17_probe_matches(f)||trust19_nx_matches(f))?1u:0u')
    interrupts=replace_once(interrupts,'        if(!mem17_probe_exception(f))fail("WP classifier/observation disagreement");',
        '        if(!trust19_nx_recover(f)&&!mem17_probe_exception(f))fail("Protection probe classifier/observation disagreement");')
    (out/"interrupts19.inc").write_text(interrupts)
    # Protect the whole image before allocator tests, scheduler activation and user entry.
    old='''    irq_off();
    if(!user_arch_init()) fail("CPU lacks SYSCALL or NX support");
    if(!mem17_setup())fail("Memory17 identity split");
    irq_on();
    print("[PASS] Ring-3 GDT, TSS, SYSCALL MSRs and NX configured\\n");
'''
    src=replace_once(src,old,'')
    src=replace_once(src,'    if (!map_from_boot(boot_info)) fail("Invalid or missing Multiboot memory map");',
        '    if(!trust19_map_test())fail("Boot record parser negative tests");\n'
        '    print("[PASS] Proved boot record traversal; truncation and oversize rejected\\n");\n'
        '    if (!map_from_boot(boot_info)) fail("Invalid or missing Multiboot memory map");')
    src=replace_once(src,'    if (!allocator_test()) fail("Physical frame allocator");',
        '    if(!user_arch_init())fail("CPU lacks SYSCALL or NX support");\n'
        '    if(!mem17_setup())fail("Trust19 kernel and pool mapping seal");\n'
        '    if(!trust19_test_locked())fail("Trust19 protection tests");\n'
        '    print("[PASS] Ring-3 GDT, TSS, SYSCALL MSRs and NX configured\\n");\n'
        '    if (!allocator_test()) fail("Physical frame allocator");')
    src=replace_once(src,'    irq18_stats();\n    mem17_stats();','    trust19_stats();\n    irq18_stats();\n    mem17_stats();')
    src=replace_once(src,'#include "parse18.inc"','#include "parse19.inc"')
    parse=replace_once((out/"parse18.inc").read_text(),'          "irqstats      Finite grants, expirations and classified events\\n"',
        '          "irqstats      Finite grants, expirations and classified events\\n"\n'
        '          "truststats    Audit all kernel mappings and probe counters\\n"\n'
        '          "trusttest     Retest kernel WP and NX hardware permissions\\n"')
    (out/"parse19.inc").write_text(parse)
    src=replace_once(src,'#include "commands18.inc"','#include "commands19.inc"')
    cmd=replace_once((out/"commands18.inc").read_text(),'    } else if(n==1 && eq(a[0],"irqstats")) irq18_stats();',
        '    } else if(n==1 && eq(a[0],"truststats")) trust19_stats();\n'
        '    else if(n==1 && eq(a[0],"trusttest")) {irq_off();if(!trust19_test_locked())fail("Trust19 protection tests");irq_on();}\n'
        '    else if(n==1 && eq(a[0],"irqstats")) irq18_stats();')
    (out/"commands19.inc").write_text(cmd)
    p=out/"kernel19.c";p.write_text(src);return p


def link_and_test_build(out,elf_leaf,compose_fn=compose,extra_objects=()):
    for n,(code,sha) in LEAVES.items():base.check_hash(out/(n+".bin"),sha)
    base.run("as","--64",TRUST/"leaves.S","-o","trust19-leaves.o",cwd=out)
    base.run("as","--64",TRUST/"probes.S","-o","trust19-probes.o",cwd=out)
    irq.link_and_test_build(out,elf_leaf,compose_fn=compose_fn,
        extra_objects=("trust19-leaves.o","trust19-probes.o",*extra_objects),linker_source=TRUST/"linker.ld")
    raw=(out/"kernel64.elf").read_bytes()
    for n,(code,sha) in LEAVES.items():elf_leaf(raw,"rattle_boot_"+n,code)
    info=audit.check_image(raw)
    audit.negative_layout(raw,info)
    (out/"trust19-layout.json").write_text(json.dumps(info["report"],indent=2)+"\n")
    print("[PASS] Final ELF section permissions and exact boot policy leaves; rejected two corrupt layouts",flush=True)
    base.run("as","--64",base.TESTS/"allocator_native.S","-o","trust19-allocator.o",cwd=out)
    base.run("gcc",*base.NATIVE_FLAGS,*base.INCLUDES,f"-I{out}",TRUST/"tests/native.c",base.TESTS/"start.S",
             "trust19-leaves.o","trust19-allocator.o","-o","trust19-test",cwd=out)


def prepare_evidence(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf):
    irq.prepare_evidence(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf)
    src=TRUST/"proof"
    prove(base.sandbox_command(bwrap,tools,repo,src,out),out,"bootcore","trust19")
    for n,before,after in (
        ("flags","if page < text_end { return 1; }","if page < text_end { return 3; }"),
        ("span","if addr >= 2097152 { return 0; }","if addr >= 2097152 { return 1; }"),
        ("record","if next > len { return 0; }","if next > len { return next; }")):
        negative_proof(repo,tools,bwrap,work,out,src,"bootcore","trust19-"+n,before,after)
    raw=(out/"trust19-linux").read_bytes()
    for n,(code,sha) in LEAVES.items():
        offset=elf_leaf(raw,"bootcore::"+n,code)
        actual=raw[offset:offset+len(code)]
        require(hashlib.sha256(actual).hexdigest()==sha,"Trust19 code changed")
        (out/(n+".bin")).write_bytes(actual)
    print("[PASS] Fresh proved kernel permissions, boot pointer bounds and record traversal",flush=True)


def prepare(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf):
    prepare_evidence(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf)
    link_and_test_build(out,elf_leaf)
    audit.write_ledger(out,tools,migration)
