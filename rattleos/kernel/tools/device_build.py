#!/usr/bin/env python3
"""Milestone 21: explicit port capabilities and bounded ATA device protocol."""
import hashlib,json,re,subprocess
import build as base
import storage_build as storage
K=base.K
DEV=K/"device21"
require=storage.require
replace_once=storage.replace_once
LEAVES={
    "port_allowed":(bytes.fromhex("83ff01751b83fa01751681fef8030000740881fefd0300007506b801000000c383ff01753383fa02752e81fef8030000742081fef9030000741881fefa030000741081fefb030000740881fefc0300007506b801000000c383ff02751883fa01751383fe20740881fea00000007506b801000000c383ff02752583fa02752083fe20741583fe21741081fea0000000740881fea10000007506b801000000c383ff03751583fa02751083fe40740583fe437506b801000000c383ff04752b83fa01752681fef4010000741881fef5010000741081fef7010000740881fef60300007506b801000000c383ff040f854700000083fa020f853e00000081fef2010000743081fef3010000742881fef4010000742081fef5010000741881fef6010000741081fef7010000740881fef60300007506b801000000c383ff04751383fa03750e81fef00100007506b801000000c383ff04751383fa04750e81fef00100007506b801000000c383ff05751383fa02750e81fe800000007506b801000000c383ff06751383fa05750e81fef40000007506b801000000c333c0c3"),"0c5eef5974e82ca892cabf614ba340cc20eb4fc5b5be51d403152447a6573ce9"),
    "ata_begin":(bytes.fromhex("85ff751685f6751281faec000000750a85c97506b801000000c383ff01751583fe01771083fa20750b83f9407706b802000000c383ff01751983fe01751483fa30750f85c9760b83f9407706b803000000c333c0c3"),"04a21c2ea84710d893fad860caae85fd211542d2c420b6816a0906986fcbad4f"),
    "ata_event":(bytes.fromhex("85f6762d81fe00010000772583fa01751083ff01740583ff027506b801000000c383fa02750b83ff037506b801000000c385f60f854500000083fa03751083ff01740583ff027506b802000000c383fa04750b83ff057506b802000000c383fa03750b83ff037506b803000000c383fa05750b83ff047506b804000000c333c0c3"),"d16e4ddc16fe20516c2f2846babc80f8340f1520ac2464d92302dba2461f48e0"),
}
# Exact hardware adapter function bytes, including argument moves and return.
RAW={
    "d21_raw_in8":bytes.fromhex("89fa31c0ecc3"),
    "d21_raw_in16":bytes.fromhex("89fa31c066edc3"),
    "d21_raw_out8":bytes.fromhex("89fa89f0eec3"),
    "d21_raw_out16":bytes.fromhex("89fa89f066efc3"),
    "d21_raw_out32":bytes.fromhex("89fa89f0efc3"),
}

def port_calls(s):
    # Explicit static owner at each call site. Unknown/unclassified port
    # operands are a build error, not inferred from a runtime port address.
    def rewrite(m):
        direction,p=m.group(1),m.group(2)
        if p=="port":role="PIC" # pic_write's only dynamic port argument
        else:
            val=int(p,16)
            if 0x3f8<=val<=0x3fd:role="UART"
            elif val in (0x20,0x21,0xa0,0xa1):role="PIC"
            elif val in (0x40,0x43):role="PIT"
            elif val==0x80:role="DELAY"
            else:raise RuntimeError("Unclassified port in inherited driver: "+p)
        return ("d21_read8" if direction=="in8" else "d21_write8")+"(D21_"+role+","+p
    s=re.sub(r'\b(in8|out8)\((0x[0-9a-f]+|port)(?=[,)])',rewrite,s)
    require(not re.search(r'\b(?:in8|out8)\s*\(',s),"Unchecked inherited port call")
    return s

def compose(out):
    src=storage.compose(out).read_text()
    src=replace_once(src,"RattleOS 0.0.14 - Persistent record store","RattleOS 0.0.15 - Device capability lab")
    src=replace_once(src,'#include "arch/x86_64/port_io.inc"','#include "device21/io.inc"')
    src=replace_once(src,'#include "drivers/serial_output.inc"','#include "device21/serial.inc"')
    for path,dest in (("drivers/serial_input.inc","serial21.inc"),("drivers/pic_eoi.inc","eoi21.inc"),
                      ("drivers/legacy_irq.inc","legacy21.inc")):
        (out/dest).write_text(port_calls((K/path).read_text()))
        src=replace_once(src,f'#include "{path}"',f'#include "{dest}"')
    con=replace_once((K/"core/console.inc").read_text(),
                     '__asm__ volatile("outl %0,%1"::"a"(code),"Nd"((uint16_t)0xf4));','d21_exit(code);')
    (out/"console21.inc").write_text(con)
    src=replace_once(src,'#include "core/console.inc"','#include "console21.inc"')
    for path,dest in (("sched18/user_dispatch.inc","user_dispatch21.inc"),("sched18/budget_test.inc","budget21.inc")):
        (out/dest).write_text(port_calls((K/path).read_text()))
    runtime=(out/"runtime19.inc").read_text()
    runtime=replace_once(runtime,'#include "sched18/user_dispatch.inc"','#include "user_dispatch21.inc"')
    runtime=replace_once(runtime,'#include "sched18/budget_test.inc"','#include "budget21.inc"')
    (out/"runtime21.inc").write_text(runtime)
    src=replace_once(src,'#include "runtime19.inc"','#include "runtime21.inc"')
    (out/"idt21.inc").write_text(port_calls((out/"idt18.inc").read_text()))
    interrupt=replace_once(port_calls((out/"interrupts19.inc").read_text()),'#include "idt18.inc"','#include "idt21.inc"')
    (out/"interrupts21.inc").write_text(interrupt)
    src=replace_once(src,'#include "interrupts19.inc"','#include "interrupts21.inc"')
    guest=replace_once((K/"storage20/guest.inc").read_text(),'#include "storage20/ata.inc"','#include "device21/ata.inc"')
    (out/"guest21.inc").write_text(guest)
    src=replace_once(src,'#include "storage20/guest.inc"','#include "guest21.inc"\n#include "device21/conformance.inc"')
    src=replace_once(src,"    s20_boot();\n    trust19_stats();","    s20_boot();\n    d21_test(0);\n    d21_stats();\n    trust19_stats();")
    src=replace_once(src,'#include "parse20.inc"','#include "parse21.inc"')
    parse=replace_once((out/"parse20.inc").read_text(),'          "poweroff      Exit QEMU\\n"',
        '          "devstats      Device grants and ATA accounting\\n"\n'
        '          "devtest       Retest capability denials and scratch disk protocol\\n"\n'
        '          "poweroff      Exit QEMU\\n"')
    (out/"parse21.inc").write_text(parse)
    src=replace_once(src,'#include "commands20.inc"','#include "commands21.inc"')
    cmd=replace_once((out/"commands20.inc").read_text(),"    if (!n) return;",
        '    if (!n) return;\n    if(n==1&&eq(a[0],"devstats")){d21_stats();return;}\n'
        '    if(n==1&&eq(a[0],"devtest")){d21_test(1);return;}')
    (out/"commands21.inc").write_text(cmd)
    p=out/"kernel21.c";p.write_text(src);return p

def io_sites(path):
    # Audit normal disassembly, not a byte-pattern search through operands.
    text=subprocess.check_output(["objdump","-d",str(path)],text=True,timeout=60)
    sites=[]
    for line in text.splitlines():
        m=re.match(r'^\s*([0-9a-f]+):\s+((?:[0-9a-f]{2}\s+)+)(.*)$',line)
        if not m:continue
        ins=m.group(3).strip()
        if re.match(r'^(?:(?:rep|repz|repnz|repne|repe|data16|addr32)\s+)*(?:in|out|ins|outs)[bwlq]?\b',ins):
            sites.append((int(m.group(1),16),bytes.fromhex(m.group(2)).hex(),ins))
    return sites

def audit_io(out,elf_leaf):
    raw=(out/"kernel64.elf").read_bytes()
    for name,code in RAW.items():elf_leaf(raw,name,code)
    require(not io_sites(out/"kernel.o"),"Unchecked port instruction in compiled C object")
    # Precisely seven disassembled I/O sites in final text. Two pre-C bootstrap
    # emergency exit instructions are retained from the historical assembly.
    nm=subprocess.check_output(["nm","-n",str(out/"kernel64.elf")],text=True,timeout=60)
    syms={}
    wanted=set(RAW)|{"boot_fail","boot_fail64"}
    for line in nm.splitlines():
        fields=line.split()
        if len(fields)==3 and fields[2] in wanted:
            require(fields[2] not in syms,"Duplicate I/O symbol")
            syms[fields[2]]=int(fields[0],16)
    require(set(syms)==wanted,"Missing expected I/O symbol")
    expected={syms[n]+4:(code[4:-1].hex(),n) for n,code in RAW.items()}
    expected.update({syms[n]+9:("ef",n) for n in ("boot_fail","boot_fail64")})
    found=io_sites(out/"kernel64.elf")
    require(len(found)==len(expected),"Unexpected number of linked port I/O sites: "+str(found))
    for addr,code,ins in found:
        require(addr in expected and code==expected[addr][0],"Unexpected linked I/O site: "+str((addr,code,ins)))
    # Negative control: an inline port opcode in an unrelated compiled object
    # must be detected, not ignored by the disassembly parser.
    (out/"device21-audit-negative.S").write_text(".text\n.global forbidden\nforbidden:\n inb %dx,%al\n ret\n")
    base.run("as","--64","device21-audit-negative.S","-o","device21-audit-negative.o",cwd=out)
    require(len(io_sites(out/"device21-audit-negative.o"))==1,"I/O disassembly negative control missed")
    report={"compiled_c_io_sites":0,"linked_sites":[{"address":hex(a),"bytes":b,"expected_symbol":expected[a][1]} for a,b,_ in found],
            "scope":"Linear disassembly and exact raw wrappers; not a control-flow or arbitrary-entry proof"}
    (out/"device21-io-audit.json").write_text(json.dumps(report,indent=2)+"\n")
    print("[PASS] No raw port instructions in C; exactly five hardware adapter and two bootstrap exit sites; injected I/O detected",flush=True)

def link_and_test_build(out,elf_leaf,compose_fn=compose,extra_objects=()):
    for n,(code,sha) in LEAVES.items():base.check_hash(out/(n+".bin"),sha)
    base.run("as","--64",DEV/"leaves.S","-o","device21-leaves.o",cwd=out)
    base.run("as","--64",DEV/"raw.S","-o","device21-raw.o",cwd=out)
    storage.link_and_test_build(out,elf_leaf,compose_fn=compose_fn,extra_objects=("device21-leaves.o","device21-raw.o",*extra_objects))
    raw=(out/"kernel64.elf").read_bytes()
    for n,(code,sha) in LEAVES.items():elf_leaf(raw,"rattle_device_"+n,code)
    audit_io(out,elf_leaf)
    base.run("gcc",*base.NATIVE_FLAGS,*base.INCLUDES,f"-I{K}",DEV/"tests/native.c",base.TESTS/"start.S",
             "device21-leaves.o","-o","device21-test",cwd=out)
    base.run("gcc",*base.NATIVE_FLAGS,*base.INCLUDES,f"-I{K}",DEV/"tests/ata_mock.c",base.TESTS/"start.S",
             "device21-leaves.o","irq18-leaves.o","-o","device21-ata-test",cwd=out)

def prepare_evidence(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf):
    storage.prepare_evidence(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf)
    src=DEV/"proof"
    prove(base.sandbox_command(bwrap,tools,repo,src,out),out,"devicecore","device21")
    for n,before,after in (
        ("port","if dev == 6 && op == 5 && (port == 244) { return 1; }\n    0",
                "if dev == 6 && op == 5 && (port == 244) { return 1; }\n    1"),
        ("begin","if identified == 1 && armed == 1 && cmd == 48 && lba > 0 && lba <= 64 { return 3; }\n    0",
                 "if identified == 1 && armed == 1 && cmd == 48 && lba > 0 && lba <= 64 { return 3; }\n    3"),
        ("event","if event == 5 && phase == 4 { return 4; }\n    }\n    0",
                 "if event == 5 && phase == 4 { return 4; }\n    }\n    1")):
        negative_proof(repo,tools,bwrap,work,out,src,"devicecore","device21-"+n,before,after)
    raw=(out/"device21-linux").read_bytes()
    for n,(code,sha) in LEAVES.items():
        off=elf_leaf(raw,"devicecore::"+n,code)
        actual=raw[off:off+len(code)]
        require(hashlib.sha256(actual).hexdigest()==sha,"Device21 policy code changed")
        (out/(n+".bin")).write_bytes(actual)
    print("[PASS] Fresh proved device port, ATA command and transfer/flush decisions",flush=True)

def write_contract(out):
    (out/"device21-contract.json").write_text(json.dumps({
        "profile":"device21-development-only","policy_leaf_sha256":{n:s for n,(_,s) in LEAVES.items()},
        "drivers":["COM1","8259 PIC","8254 PIT","primary master PIIX IDE","delay port","debug exit"],
        "ata":{"words_per_sector":256,"read_lba":[0,64],"write_lba":[1,64],"flush_after_write":True},
        "poll_status_max_samples":2000000,
        "assumptions":["trusted C call-site capability and state observations","trusted raw assembly and CPU/device semantics",
                       "pre-C fail exit remains outside Rattle port gate","no DMA/MMIO/SMP or general hardware protocol proof"],
        "authorization":"development only; no userspace port I/O or package authorization"},indent=2)+"\n")


def prepare(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf):
    prepare_evidence(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf)
    link_and_test_build(out,elf_leaf)
    storage.trust.audit.write_ledger(out,tools,migration)
    storage.write_contract(out)
    write_contract(out)
