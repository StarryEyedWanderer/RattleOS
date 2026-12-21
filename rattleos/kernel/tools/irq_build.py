#!/usr/bin/env python3
"""Milestone 18: finite tick grants and proved interrupt routing."""
import hashlib
import build as base
import memory_build as memory
K=base.K
IRQ=K/"sched18"
require=memory.require
replace_once=memory.replace_once
LEAVES={
    "worker_grant": (bytes.fromhex("8bce85ff750333c0c383ff02760333c0c381fee8030000760333c0c3488bc1c3"), "e2f4e540fb2a1553434d660dcb6646d11705f7464d477ac73cc4b27d217595c5"),
    "budget_after": (bytes.fromhex("8bcf85ff750333c0c383e901488bc1c3"), "c4a79f9d9f9ebc390ce7fccab432e3ebe16b5d98a89909e9e1e454692d4af0c0"),
    "route": (bytes.fromhex("83fa01740333c0c383f901760333c0c385ff740883ff03740333c0c34883fe207506b802000000c34883fe247506b803000000c34883fe277506b804000000c34883fe2f7506b805000000c385ff75204883fe037506b801000000c34883fe0e750b83f9017506b806000000c333c0c34883fe0e750b83f9017506b807000000c3b808000000c3"), "f0628f1a1cb0abce79e9c53671a16b596f639971378d0a8e9792a6fe99948562"),
}


def compose(out):
    src=memory.compose(out).read_text()
    src=replace_once(src,'#include "sched/task_state.inc"','#include "sched/task_state.inc"\n#include "sched18/state.inc"')
    src=replace_once(src,'#include "memory17/runtime.inc"','#include "runtime18.inc"')
    src=replace_once(src,'#include "interrupts17.inc"','#include "sched18/interrupts.inc"')
    src=replace_once(src,'#include "sched/scheduler.inc"','#include "scheduler18.inc"')
    src=replace_once(src,'RattleOS 0.0.11 - Memory and privilege lab','RattleOS 0.0.12 - Interrupt and scheduler lab')
    old=(K/"arch/x86_64/interrupts.inc").read_text()
    start=old.index("static void idt_init(void)")
    (out/"idt18.inc").write_text(old[start:])
    # Separate observation from effect for the narrowly recoverable WP probe.
    pages=(K/"memory17/pages.inc").read_text()
    pages=replace_once(pages,"static int mem17_probe_exception(struct irq_frame *f) {",
        "static int mem17_probe_matches(struct irq_frame *f) {")
    pages=replace_once(pages,"    if(cr2!=mem17_probe_address)return 0;\n    mem17_probe_pending=0;mem17_wp_faults++;",
        "    return cr2==mem17_probe_address;\n}\n"
        "static int mem17_probe_exception(struct irq_frame *f) {\n"
        "    if(!mem17_probe_matches(f))return 0;\n    mem17_probe_pending=0;mem17_wp_faults++;")
    (out/"pages18.inc").write_text(pages)
    protocol=replace_once((out/"protocol17.inc").read_text(),'#include "memory17/pages.inc"','#include "pages18.inc"')
    (out/"protocol18.inc").write_text(protocol)
    rt=(K/"memory17/runtime.inc").read_text()
    rt=replace_once(rt,'#include "syscalls/user_dispatch.inc"','#include "sched18/user_dispatch.inc"')
    rt=replace_once(rt,'#include "protocol17.inc"','#include "protocol18.inc"\n#include "sched18/budget_test.inc"')
    rt=replace_once(rt,'#include "runner17.inc"','#include "runner18.inc"')
    rt=replace_once(rt,'#include "memory17/conformance.inc"','#include "memory17/conformance.inc"\n#include "sched18/conformance.inc"')
    (out/"runtime18.inc").write_text(rt)
    runner=(out/"runner17.inc").read_text()
    runner=replace_once(runner,'    exec_maps++;user_runs++;user_active=1;user_started=ticks;',
        '    if(!irq18_prepare_user_budget())goto rejected;\n'
        '    exec_maps++;user_runs++;user_active=1;user_started=ticks;')
    runner=replace_once(runner,'        print("[FAIL] Leaf did not complete: kind=");dec(user_kind);print(" detail=");dec(user_result);put(\'\\n\');',
        '        if(irq18_test_pending&&user_kind==TIMEOUT)print("[EXPECTED] Test leaf exhausted one PIT tick; no result\\n");\n'
        '        else {print("[FAIL] Leaf did not complete: kind=");dec(user_kind);print(" detail=");dec(user_result);put(\'\\n\');}')
    (out/"runner18.inc").write_text(runner)
    sched=(K/"sched/scheduler.inc").read_text()
    sched=replace_once(sched,'    uint32_t old1=ready[1],old2=ready[2];',
        '    if(ready[1]||ready[2]||worker_budget[1]||worker_budget[2]){irq_on();return 0;}')
    sched=replace_once(sched,'    ready[1]=ready[2]=1;','    if(!irq18_start(1,100)||!irq18_start(2,100))fail("Scheduler test grant");')
    sched=replace_once(sched,'    ready[1]=0;','    irq18_stop(1);')
    sched=replace_once(sched,'    ready[2]=0;','    irq18_stop(2);')
    sched=replace_once(sched,'    ready[1]=1;','    if(!irq18_start(1,100))fail("Scheduler test regrant");')
    sched=replace_once(sched,'    ready[1]=old1; ready[2]=old2;',
        '    irq18_stop(1);irq18_stop(2);')
    (out/"scheduler18.inc").write_text(sched)
    src=replace_once(src,'    mem17_stats();\n    user_stats();',
        '    if(!irq18_boot_test())fail("IRQ18 conformance");\n    irq18_stats();\n    mem17_stats();\n    user_stats();')
    src=replace_once(src,'#include "parse17.inc"','#include "parse18.inc"')
    parse=(out/"parse17.inc").read_text()
    parse=replace_once(parse,'          "start ID      Resume worker 1 or 2\\n"',
        '          "start ID      Resume worker with 100 PIT ticks\\n"\n'
        '          "runfor ID N   Grant 1-1000 serviced timer ticks\\n"\n'
        '          "irqstats      Finite grants, expirations and classified events\\n"\n'
        '          "irqtest       Retest real IRQ budget recovery (workers paused)\\n"')
    (out/"parse18.inc").write_text(parse)
    src=replace_once(src,'#include "commands17.inc"','#include "commands18.inc"')
    cmd=(out/"commands17.inc").read_text()
    cmd=replace_once(cmd,'        else { irq_off(); ready[p]=eq(a[0],"start"); irq_on();',
        '        else { irq_off(); if(eq(a[0],"start")){if(!irq18_start(p,100))fail("Default grant");}\n'
        '               else {irq18_stop(p);}\n               irq_on();')
    cmd=replace_once(cmd,'    } else if(n==1 && eq(a[0],"jobs")) jobs();',
        '''    } else if(n==3 && eq(a[0],"runfor") && number(a[1],&p) && number(a[2],&v)) {
        irq_off();int accepted=irq18_start(p,v);irq_on();
        if(!accepted)print("[DENY] Worker 1/2, grant 1-1000 PIT ticks\\n");
        else {print("[GRANT] Worker ");dec(p);print(" ticks=");dec(v);put('\\n');}
    } else if(n==1 && eq(a[0],"irqstats")) irq18_stats();
    else if(n==1 && eq(a[0],"irqtest")) {
        if(ready[1]||ready[2])print("[DENY] Pause workers before irqtest\\n");
        else if(!irq18_boot_test())fail("IRQ18 conformance");
    } else if(n==1 && eq(a[0],"jobs")) jobs();''')
    cmd=replace_once(cmd,'        if(!scheduler_test()) fail("Preemptive scheduling test");',
        '        if(ready[1]||ready[2]){print("[DENY] Pause workers before schedtest\\n");return;}\n'
        '        if(!scheduler_test()) fail("Preemptive scheduling test");')
    (out/"commands18.inc").write_text(cmd)
    p=out/"kernel18.c";p.write_text(src);return p


def link_and_test_build(out,elf_leaf,compose_fn=compose,extra_objects=(),linker_source=None):
    for n,(code,sha) in LEAVES.items():base.check_hash(out/(n+".bin"),sha)
    base.run("as","--64",IRQ/"leaves.S","-o","irq18-leaves.o",cwd=out)
    memory.link_and_test_build(out,elf_leaf,compose_fn=compose_fn,extra_objects=("irq18-leaves.o",*extra_objects),linker_source=linker_source)
    raw=(out/"kernel64.elf").read_bytes()
    for n,(code,sha) in LEAVES.items():elf_leaf(raw,"rattle_irq_"+n,code)
    print("[PASS] All three exact IRQ/budget policy leaves in final kernel",flush=True)
    base.run("as","--64",base.TESTS/"scheduler_native.S","-o","irq18-pick.o",cwd=out)
    base.run("gcc",*base.NATIVE_FLAGS,IRQ/"tests/native.c",base.TESTS/"start.S",
             "irq18-leaves.o","irq18-pick.o","-o","irq18-test",cwd=out)


def prepare_evidence(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf):
    memory.prepare_evidence(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf)
    src=IRQ/"proof"
    prove(base.sandbox_command(bwrap,tools,repo,src,out),out,"irqcore","irq18")
    for n,before,after in (
        ("grant","if id == 0 { return 0; }","if id == 0 { return amount; }"),
        ("budget","if remaining == 0 { return 0; }","if remaining == 0 { return 1; }"),
        ("route","if exact == 1 { return 7; }","if exact == 1 { return 6; }")):
        negative_proof(repo,tools,bwrap,work,out,src,"irqcore","irq18-"+n,before,after)
    raw=(out/"irq18-linux").read_bytes()
    for n,(code,sha) in LEAVES.items():
        offset=elf_leaf(raw,"irqcore::"+n,code)
        actual=raw[offset:offset+len(code)]
        require(hashlib.sha256(actual).hexdigest()==sha,"IRQ18 code changed")
        (out/(n+".bin")).write_bytes(actual)
    print("[PASS] Fresh total IRQ classifier, finite grant and no-underflow debit proofs",flush=True)


def prepare(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf):
    prepare_evidence(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf)
    link_and_test_build(out,elf_leaf)
