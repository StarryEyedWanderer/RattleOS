#!/usr/bin/env python3
"""Milestone 22: restricted contract-gated syscall runtime."""
import hashlib,json,re,shutil,struct,subprocess
from pathlib import Path
import build as base
import device_build as device
from proof_threads import proof_threads
K=base.K
SYS=K/"sys22"
require=device.require
replace_once=device.replace_once
LEAVES={
    "grant":(bytes.fromhex("83ff01740883ff02740333c0c385f6740583fe02760333c0c3b801000000c3"),"47b69f78049d23757ecf1260c79f49a76f37dfa2273d36e7803cf5e7d6295582"),
    "route":(bytes.fromhex("83ff01740883ff02740333c0c383fe02760333c0c385f67506b801000000c34883fa02752883ff017506b804000000c34883f920720b4883f97e77054d85c07406b803000000c3b806000000c34883fa0174064883fa0375224885c975054d85c07406b803000000c34883fa017506b805000000c3b807000000c3b802000000c3"),"41d78e18574f044cb5a1c7bf86cbe71ff362da059fa742fb638814f58b697ab7"),
    "reply":(bytes.fromhex("8bce83ff01750848c7c0ffffffffc383ff02750848c7c0feffffffc383ff03750848c7c0fdffffffc383ff04750848c7c0fcffffffc383ff057506b800000100c383ff067506b801000000c383ff07750983fe017704488bc1c383ff08750848c7c0fbffffffc348c7c0faffffffc3"),"5270a3492be4430c15cdafb49533f8a3a1c45c5ec59335f4c8c86c5e5ddff408"),
    "trace":(bytes.fromhex("85ff750c4883fe0e7506b801000000c383ff01750c4883fe137506b802000000c333c0c3"),"b6e3fdc7ff8746c2295bd61a22cace185e9fbb13524f8e8d1ea58e49d68dfe8a"),
}
SHIM=bytes.fromhex("4889f84889f74889d64989c00f054c89c00f05c3")
SHIM_SHA="3903221ba445a7f8df215bd68e6fcbcdcd3a8da076bc1d302d843d0e892ae014"


def compose(out):
    src=device.compose(out).read_text()
    src=replace_once(src,"RattleOS 0.0.15 - Device capability lab","RattleOS 0.0.16 - Contract syscall lab")
    rt=replace_once((out/"runtime21.inc").read_text(),'#include "user_dispatch21.inc"',
        '#include "sys22/runtime.inc"\n#include "user_dispatch22.inc"')
    rt=replace_once(rt,'#include "runner18.inc"','#include "runner22.inc"')
    (out/"runtime22.inc").write_text(rt)
    src=replace_once(src,'#include "runtime21.inc"','#include "runtime22.inc"')
    disp=(out/"user_dispatch21.inc").read_text()
    # Classify every frame first; vector 256 is the inherited user-fault
    # classification. Only the exact SYS22 profile can refine that action.
    disp=replace_once(disp,'    case IRQ18_USERFAULT: return finish_user(FAULTED,f->vector);',
        '    case IRQ18_USERFAULT:\n'
        '        if(f->vector==256&&s22_active&&s22_dispatch(f))break;\n'
        '        return finish_user(FAULTED,f->vector);')
    (out/"user_dispatch22.inc").write_text(disp)
    runner=(out/"runner18.inc").read_text()
    runner=replace_once(runner,'unsigned which,int rfx,struct rfx_grant g) {',
        'unsigned which,int rfx,struct rfx_grant g,struct s22_grant sg) {')
    runner=replace_once(runner,'    return rfx ? rfx_admission(pkg,len,mode,pages,which,g) :',
        '    if(rfx==2)return s22_admit(pkg,len,mode,pages,which,sg);\n'
        '    return rfx==1 ? rfx_admission(pkg,len,mode,pages,which,g) :')
    runner=replace_once(runner,'int rfx,struct rfx_grant g) {','int rfx,struct rfx_grant g,struct s22_grant sg) {')
    runner=replace_once(runner,'size_t n=rfx?RFX_BYTES:(which?LEAF_AFTER_LEN:LEAF_STATUS_LEN);',
        'size_t n=rfx==2?S22_BYTES:(rfx?RFX_BYTES:(which?LEAF_AFTER_LEN:LEAF_STATUS_LEN));')
    require(runner.count('payload_authorized(pkg,len,mode,grant,which,rfx,g)')==2,"Unexpected admission paths")
    runner=runner.replace('payload_authorized(pkg,len,mode,grant,which,rfx,g)','payload_authorized(pkg,len,mode,grant,which,rfx,g,sg)')
    runner=replace_once(runner,'        else if(rfx)print("RFX identity or ABI grant rejected");',
        '        else if(rfx==2)print("SYS22 identity or capability/credit grant rejected");\n'
        '        else if(rfx)print("RFX identity or ABI grant rejected");')
    runner=replace_once(runner,'    if(!irq18_prepare_user_budget())goto rejected;',
        '    if(!irq18_prepare_user_budget())goto rejected;\n'
        '    if(rfx==2&&!s22_begin(sg,a,b,c))fail("SYS22 context initialization");')
    runner=replace_once(runner,'    if(rfx)enter_user_floor','    if(rfx==1)enter_user_floor')
    runner=replace_once(runner,'    int return_ok=!rfx || user_kind!=EXITED || rfx_return_check(pkg+off,a,b,c);',
        '    int return_ok=rfx==2?s22_end(pkg+off,sg):(rfx!=1||user_kind!=EXITED||rfx_return_check(pkg+off,a,b,c));')
    runner=replace_once(runner,'    if(rfx)rfx_completed++;','    if(rfx==1)rfx_completed++;')
    runner=replace_once(runner,'    if(!return_ok)fail("RFX result or stack/code observation");',
        '    if(!return_ok)fail("User result or stack/code observation");')
    runner=replace_once(runner,'result,0,(struct rfx_grant){0,0,0,0,0});',
        'result,0,(struct rfx_grant){0,0,0,0,0},(struct s22_grant){0,0});')
    runner=replace_once(runner,'result,1,g);','result,1,g,(struct s22_grant){0,0});')
    runner+='''
static int run_sys22(const uint8_t *image,size_t size,uint32_t mode,uint32_t pages,
                     struct s22_grant sg,uint64_t nr,uint64_t a,uint64_t b,uint64_t *result) {
    return run_payload(image,size,mode,pages,0,nr,a,b,result,2,(struct rfx_grant){0,0,0,0,0},sg);
}
'''
    (out/"runner22.inc").write_text(runner)
    src=replace_once(src,'#include "commands21.inc"','#include "sys22/conformance.inc"\n#include "commands22.inc"')
    cmd=replace_once((out/"commands21.inc").read_text(),'    if (!n) return;',
        '    if (!n) return;\n    if(s22_shell(n,a))return;')
    cmd=replace_once(cmd,'        rfx_info();','        rfx_info();\n        print("SYS22 exact 20-byte two-call shim | development-only\\n");')
    (out/"commands22.inc").write_text(cmd)
    src=replace_once(src,'#include "parse21.inc"','#include "parse22.inc"')
    parse=replace_once((out/"parse21.inc").read_text(),'          "poweroff      Exit QEMU\\n"',
        '          "syscall NR ARG CAP CREDITS  Run exact two-call SYS22 shim\\n"\n'
        '          "sysstats      Syscall accounting\\n"\n'
        '          "systest       Repeat actual ring-3 syscall tests\\n"\n'
        '          "poweroff      Exit QEMU\\n"')
    (out/"parse22.inc").write_text(parse)
    src=replace_once(src,'    d21_stats();\n    trust19_stats();',
        '    d21_stats();\n    if(!s22_boot_test())fail("SYS22 conformance");\n    s22_stats();\n    trust19_stats();')
    p=out/"kernel22.c";p.write_text(src);return p


def exact_shim(out):
    # The kernel embeds the fixture in read-only, NX .rodata, never in kernel
    # text. Check the exact assembler object as well as the final ELF bytes.
    base.run("as","--64",SYS/"shim.S","-o","sys22-shim.o",cwd=out)
    base.run("objcopy","-O","binary","-j",".rodata.sys22","sys22-shim.o","sys22-shim.bin",cwd=out)
    require((out/"sys22-shim.bin").read_bytes()==SHIM and hashlib.sha256(SHIM).hexdigest()==SHIM_SHA,"Changed syscall shim")
    model=(SYS/"model/src/Lib.antt").read_text()
    line="bytes = "+" ∷ ".join(str(x) for x in SHIM)+" ∷ []"
    require(model.splitlines().count(line)==1,"Machine model bytes do not match shim")
    require("pub shim_path : (n a b x y : ℕ) → run 8 x y (initial n a b) ≡ done (expected n a b y)" in model,"Missing exact path theorem")


def check_linked_shim(raw):
    h=struct.unpack_from("<16sHHIQQQIHHHHHH",raw)
    require(raw[:6]==b"\x7fELF\x02\x01" and h[11]==64 and h[6]+64*h[12]<=len(raw),"Bad linked ELF")
    ss=[struct.unpack_from("<IIQQQQIIQQ",raw,h[6]+64*i) for i in range(h[12])]
    def contents(s):
        require(s[4]+s[5]<=len(raw),"Section outside ELF")
        return raw[s[4]:s[4]+s[5]]
    found=[]
    for s in ss:
        if s[1]!=2:continue
        strings=contents(ss[s[6]])
        for n,info,other,idx,value,size in struct.iter_unpack("<IBBHQQ",contents(s)):
            require(n<len(strings) and strings.find(b"\0",n)>=0,"Bad symbol string")
            if strings[n:strings.index(b"\0",n)]!=b"sys22_shim":continue
            require(info&15==1 and 0<idx<len(ss) and size==len(SHIM),"Bad shim symbol")
            t=ss[idx];delta=value-t[3]
            require(t[1]==1 and t[2]&7==2 and 0<=delta<=t[5]-size,"Shim not in read-only allocated non-executable section")
            require(contents(t)[delta:delta+size]==SHIM,"Linked shim bytes differ")
            found.append(value)
    require(len(found)==1,"Expected exactly one linked shim")
    return found[0]


def link_and_test_build(out,elf_leaf):
    for n,(code,sha) in LEAVES.items():base.check_hash(out/("sys22-"+n+".bin"),sha)
    exact_shim(out)
    base.run("as","--64",SYS/"leaves.S","-o","sys22-leaves.o",cwd=out)
    device.link_and_test_build(out,elf_leaf,compose_fn=compose,extra_objects=("sys22-leaves.o","sys22-shim.o"))
    raw=(out/"kernel64.elf").read_bytes()
    for n,(code,sha) in LEAVES.items():elf_leaf(raw,"rattle_sys22_"+n,code)
    address=check_linked_shim(raw)
    (out/"sys22-image.json").write_text(json.dumps({"sha256":SHIM_SHA,"bytes":len(SHIM),"kernel_storage_address":hex(address),"syscall_continuations":[14,19],"instructions":8,"user_reads":1,"user_writes":0,"extra_stack_bytes":0,"kernel_section":"read-only non-executable"},indent=2)+"\n")
    base.run("gcc",*base.NATIVE_FLAGS,*base.INCLUDES,SYS/"tests/native.c",base.TESTS/"start.S",
             "sys22-leaves.o","irq18-leaves.o","-o","sys22-test",cwd=out)
    base.run("as","--64",SYS/"tests/admit.S","-o","sys22-admit.o",cwd=out)
    base.run("gcc",*base.NATIVE_FLAGS,*base.INCLUDES,SYS/"tests/frame_mock.c",base.TESTS/"start.S",
             "sys22-admit.o","sys22-leaves.o","irq18-leaves.o","device21-leaves.o","sys22-shim.o","-o","sys22-frame-test",cwd=out)
    print("[PASS] Exact SYS22 shim in non-executable kernel rodata and four exact proof leaves",flush=True)


def check_model_report(report, expected, dep_prefix="/src/", model_file="/probe/src/Lib.antt"):
    require(report["verdict"]=="accepted" and report["exit_status"]==0,"SYS22 model rejected")
    require(report["sums"]["admitted"]==27 and report["sums"]["not_admitted"]==0,"Unexpected SYS22 declaration count")
    trust=report["trust"]
    require(trust["assumed"]==[] and trust["cached_with_natives"]==[] and
            trust["native_extensions"]==["nat"] and trust["native_warnings"]==[],"Unexpected model trust")
    modules=report["modules"]
    require(all(m["verdict"]=="accepted" and m["kernel_checked"] and m["elaborated_this_run"]
                and all(m["counts"][k]==0 for k in ("axioms","with_holes","rejected")) for m in modules),"Unchecked model evidence")
    actual={m["file"].removeprefix(dep_prefix) for m in modules if m["file"].startswith(dep_prefix)}
    require(actual==expected and len(modules)==47 and sum(m["file"]==model_file for m in modules)==1,"Unexpected model dependencies")


def check_negative_model(report, name, model_file="/probe/src/Lib.antt"):
    modules=[m for m in report["modules"] if m["file"]==model_file]
    require(report["verdict"]!="accepted" and report["exit_status"]!=0 and len(modules)==1,
            "Negative SYS22 model unexpectedly accepted")
    require(any(d["name"]==name and any(e["kind"]=="TypeMismatch" for e in d.get("errors",[]))
                for d in modules[0]["declaration_reports"]),"Expected model type mismatch missing")


def replay_model(repo,tools,bwrap,work,out):
    model=SYS/"model"
    for filename,sha in (
        ("src/Lib.antt","55f1c6002a29dab9aadf007bfbd07d463d2eb1aea4966679db51e94095d974a6"),
        ("antt-project.json","4648f4777842a713e9c1cae6365ed3d109d98aae92818d58339b22698082511b"),
        ("deps.sha256","4f3bcf444fc7038de8058ba5dd8455bdf27e261b0b848fdc752b1e759fa34453")):
        base.check_hash(model/filename,sha)
    expected=set()
    for row in (model/"deps.sha256").read_text().splitlines():
        sha,path=row.split("  ",1)
        base.check_hash(repo/path,sha)
        expected.add(path)
    require(len(expected)==46,"Unexpected SYS22 dependency pin count")
    def report(src,name):
        box=base.sandbox_command(bwrap,tools,repo,src,out)
        result=subprocess.run([*box,"/tool/antt","report","--no-cache","-j",str(proof_threads()),"/probe/src"],
                              stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=900)
        (out/(name+".json")).write_bytes(result.stdout)
        (out/(name+".stderr")).write_bytes(result.stderr)
        return result.returncode,json.loads(result.stdout)
    status,doc=report(model,"sys22-model-report")
    require(status==0,"Model checker failed")
    check_model_report(doc,expected)
    for label,before,after,declaration in (
        ("opcode","15 ∷ 5 ∷ 76","15 ∷ 4 ∷ 76","decode_12"),
        ("fuel","→ run 8 x y (initial","→ run 7 x y (initial","shim_path")):
        bad=work/("sys22-model-bad-"+label)
        shutil.copytree(model,bad)
        p=bad/"src/Lib.antt"
        p.write_text(replace_once(p.read_text(),before,after))
        status,doc=report(bad,"sys22-model-bad-"+label)
        require(status!=0,"Negative model unexpectedly accepted")
        check_negative_model(doc,declaration)
        print(f"[PASS] SYS22 model rejected altered {label}",flush=True)
    print("[PASS] SYS22 exact shim abstract machine path: 27 declarations, 46 dependencies, zero axioms/holes; native nat extension",flush=True)


def prepare(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf):
    device.prepare_evidence(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf)
    src=SYS/"proof"
    print("Replaying SYS22 syscall contracts...",flush=True)
    prove(base.sandbox_command(bwrap,tools,repo,src,out),out,"syscore","sys22")
    for n,before,after in (
        ("grant","if credits == 0 || credits > 2 { return 0; }","if credits == 0 || credits > 2 { return 1; }"),
        ("route","if cap == 1 { return 4; }","if cap == 1 { return 6; }"),
        ("reply","if action == 1 { return 18446744073709551615; }","if action == 1 { return 0; }"),
        ("trace","if seen == 0 && offset == 14 { return 1; }","if seen == 0 && offset == 14 { return 2; }")):
        negative_proof(repo,tools,bwrap,work,out,src,"syscore","sys22-"+n,before,after)
    raw=(out/"sys22-linux").read_bytes()
    for n,(code,sha) in LEAVES.items():
        off=elf_leaf(raw,"syscore::"+n,code)
        actual=raw[off:off+len(code)]
        require(hashlib.sha256(actual).hexdigest()==sha,"SYS22 policy code changed")
        (out/("sys22-"+n+".bin")).write_bytes(actual)
    replay_model(repo,tools,bwrap,work,out)
    link_and_test_build(out,elf_leaf)
    device.storage.trust.audit.write_ledger(out,tools,migration)
    device.storage.write_contract(out)
    device.write_contract(out)
    (out/"sys22-contract.json").write_text(json.dumps({
        "profile":"sys22-development-only","policy_leaf_sha256":{n:s for n,(_,s) in LEAVES.items()},
        "shim_sha256":SHIM_SHA,"frames":2,"call_credits":[1,2],"capabilities":{"1":"queries","2":"queries+console"},
        "calls":{"1":"version","2":"emit printable ASCII","3":"remaining credits"},
        "errors":{"-1":"budget","-2":"unknown","-3":"argument","-4":"capability","-5":"bounded UART failure"},
        "uart_max_status_samples":65536,"model":"exact 20-byte shim, abstract syscall replies; no full CPU or kernel proof",
        "assumptions":["trusted frame/entry/return and effect adapter","trusted CPU/device observations","accepted UART output is irreversible"],
        "authorization":"development only; strict mode denies every current payload"},indent=2)+"\n")
