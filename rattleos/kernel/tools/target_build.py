#!/usr/bin/env python3
"""Milestone 16: narrow RFX-2 ABI, two direct-object layouts and actual loader."""
import json
import struct
import subprocess

import build as base
import loader_build as loader
import target_model as model
from proof_threads import proof_threads

K = base.K
TARGET = K/"target"
ABI_BYTES = bytes.fromhex("83ff10740333c0c383fe15730333c0c383fa04730333c0c383f903730333c0c34585c0740333c0c3b801000000c3")
ABI_SHA = "a965cf959e8ff513514309aca5e4ada9594745a1ed83786def459586e34ac526"
MINIMUM = {"additional_stack_bytes":16,"max_instructions":21,"max_stack_reads":4,"max_stack_writes":3,"heap_bytes":0,"frames":2}
require = model.require
replace_once = loader.replace_once


def compose(out):
    source = loader.compose(out).read_text()
    source = replace_once(source, '#include "loader/runtime.inc"', '#include "target/runtime.inc"')
    source = replace_once(source, "RattleOS 0.0.9 - Loader foundation lab", "RattleOS 0.0.10 - Freestanding target lab")
    source = replace_once(source, '    user_stats();', '    if(!rfx_boot_test())fail("RFX-2 target conformance");\n    rfx_info();\n    user_stats();')
    source = replace_once(source, '#include "shell/parse.inc"', '#include "parse16.inc"')
    source = replace_once(source, '#include "shell/commands.inc"', '#include "commands16.inc"')
    parse = (K/"shell/parse.inc").read_text()
    parse = replace_once(parse, '          "gatetest      Retest gate and checked leaf calls\\n"',
        '          "run bounded LIMIT USED REQUEST   Run direct-object layout A\\n"\n'
        '          "run bounded2 LIMIT USED REQUEST  Run direct-object layout B\\n"\n'
        '          "rfxtest       Retest both RFX-2 layouts and grants\\n"\n'
        '          "rfxstats      RFX-2 profile and completed calls\\n"\n'
        '          "gatetest      Retest gate and checked leaf calls\\n"')
    (out/"parse16.inc").write_text(parse)
    commands = (K/"shell/commands.inc").read_text()
    commands = replace_once(commands, '    } else if(n==2 && eq(a[0],"run")) {',
        '''    } else if(n==5 && eq(a[0],"run") && (eq(a[1],"bounded")||eq(a[1],"bounded2"))) {
        uint64_t limit,used,request,result;
        unsigned which=eq(a[1],"bounded2")?1u:0u;
        if(!number64(a[2],&limit)||!number64(a[3],&used)||!number64(a[4],&request))
            print("[DENY] Use unsigned 64-bit decimal inputs\\n");
        else if(run_rfx(rfx_image(which),RFX_BYTES,1,2,which,rfx_minimum,limit,used,request,&result)){
            print("[RETURN] bounded=");dec(result);put('\\n');
            print("[PASS] RFX direct-object call reclaimed both frames\\n");
        }
    } else if(n==1 && eq(a[0],"rfxtest")) {
        if(!rfx_boot_test())fail("RFX-2 conformance");
    } else if(n==1 && eq(a[0],"rfxstats")) rfx_info();
    else if(n==2 && eq(a[0],"run")) {''')
    commands = replace_once(commands,'        print("Allowed code: exact charge_status and charge_after leaves; 2 frames per invocation\\n");',
        '        print("Allowed code: exact charge_status and charge_after leaves; 2 frames per invocation\\n");\n        rfx_info();')
    (out/"commands16.inc").write_text(commands)
    boot = replace_once((base.ARCH/"boot.S").read_text(), '    .include "user_entry.inc"', '    .include "user_entry.inc"\n    .include "entry16.inc"')
    (out/"boot16.S").write_text(boot)
    p=out/"kernel16.c";p.write_text(source);return p


def elf_object(raw,name,expected):
    # Require a unique defined read-only allocated data symbol of exact size.
    require(len(raw)<2*1024*1024 and raw[:6]==b"\x7fELF\x02\x01","Invalid final ELF64")
    h=struct.unpack_from("<16sHHIQQQIHHHHHH",raw)
    require(h[1]==2 and h[2]==62 and h[11]==64 and 0<h[12]<4096 and h[6]+64*h[12]<=len(raw),"Bad final ELF sections")
    sections=[struct.unpack_from("<IIQQQQIIQQ",raw,h[6]+64*i) for i in range(h[12])]
    def contents(s):
        require(s[4]+s[5]<=len(raw),"Truncated final ELF section")
        return raw[s[4]:s[4]+s[5]]
    found=0
    for section in sections:
        if section[1]!=2:continue
        require(section[9]==24 and section[5]%24==0 and section[6]<len(sections),"Bad final ELF symbol table")
        strings=contents(sections[section[6]])
        for n,info,other,idx,value,size in struct.iter_unpack("<IBBHQQ",contents(section)):
            end=strings.find(b"\0",n)
            require(end>=n,"Malformed symbol name")
            if strings[n:end]!=name.encode():continue
            require(info&15==1 and 0<idx<len(sections) and size==len(expected),"Bad RFX image symbol")
            target=sections[idx]
            require(target[1]==1 and target[2]&2 and not target[2]&5,"RFX source image is not allocated read-only data")
            start=value-target[3]
            require(0<=start and start+size<=target[5],"RFX image extent")
            require(contents(target)[start:start+size]==expected,"RFX image changed in final ELF")
            found+=1
    require(found==1,"Missing or duplicate final RFX image")


def link_and_test_build(out,elf_leaf,compose_fn=compose,extra_objects=(),boot_name="boot16.S",linker_source=None):
    # This stage alone is not proof replay; main calls it only after the
    # source, relocation model, negative controls, and bit-identities pass.
    for n,sha in (("loader.bin",loader.EXPECTED_SHA),("abi.bin",ABI_SHA),
                  ("layout-a.bin",model.IMAGE_A_SHA),("layout-b.bin",model.IMAGE_B_SHA)):
        base.check_hash(out/n,sha)
    # Confirm the runtime's two exact digests are the reviewed identities.
    for sha in (model.IMAGE_A_SHA,model.IMAGE_B_SHA):
        spelling=",".join("0x"+sha[i:i+2] for i in range(0,64,2))
        require(spelling in (TARGET/"identity.inc").read_text(),"Kernel RFX digest differs")
    base.run("as","--64",loader.LOADER/"leaf.S","-o","loader-leaf.o",cwd=out)
    base.run("as","--64",TARGET/"payloads.S","-o","rfx-payloads.o",cwd=out)
    base.link_checked_payloads(out,kernel_source=compose_fn(out),extra_objects=("loader-leaf.o","rfx-payloads.o",*extra_objects),
                               boot_source=out/boot_name,boot_includes=(TARGET,),linker_source=linker_source)
    raw=(out/"kernel64.elf").read_bytes()
    elf_leaf(raw,"rattle_loader_advance",loader.EXPECTED)
    elf_leaf(raw,"rattle_rfx_qualify",ABI_BYTES)
    for symbol,file in (("rfx_code_a","layout-a.bin"),("rfx_code_b","layout-b.bin")):
        elf_object(raw,symbol,(out/file).read_bytes())
    print("[PASS] Both exact RFX images and loader/ABI machine leaves in final kernel",flush=True)
    base.run("gcc",*base.NATIVE_FLAGS,loader.LOADER/"tests/protocol_test.c",base.TESTS/"start.S",
             "loader-leaf.o","-o","loader-test",cwd=out)
    base.run("as","--64",TARGET/"tests/native.S","-o","rfx-native.o",cwd=out)
    base.run("gcc",*base.NATIVE_FLAGS,TARGET/"tests/native.c",base.TESTS/"start.S",
             "rfx-native.o","rfx-payloads.o","-o","rfx-test",cwd=out)


def write_project(path,source,project):
    (path/"src").mkdir(parents=True)
    (path/"src/Lib.antt").write_text(source)
    (path/"antt-project.json").write_bytes(project)


def replay_model(repo,tools,bwrap,work,out,migration):
    rfx=migration/"fixtures/rfx"
    machine=migration/"fixtures/machine"
    original_out=migration/"out"
    a,b=model.direct_images(rfx/"rfx.py",original_out/"sample.object",original_out/"sample-linux")
    require(a==(original_out/"rfx/image.bin").read_bytes(),"Migration RFX image differs")
    source=(machine/"model/src/Lib.antt").read_text()
    changed=model.relocated_model(source,a,b)
    (out/"layout-a.bin").write_bytes(a)
    (out/"layout-b.bin").write_bytes(b)
    (out/"rfx-model-b.antt").write_text(changed)
    profile=json.loads((original_out/"proof-profile.json").read_text())
    require(profile["machine_code_sha256"]==model.IMAGE_A_SHA and profile["model_source_sha256"]==model.MODEL_SHA and
            profile["admitted_declarations"]==94 and profile["checked_dependency_modules"]==48 and
            profile["assumed_axioms"]==0 and profile["holes"]==0 and not profile["trusted_kernel_admission"],
            "Original machine proof profile changed")
    original_report=(original_out/"proof-report.json").read_bytes()
    require(model.digest(original_report)==profile["antt_report_sha256"],"Original machine report identity changed")
    (out/"rfx-report-a.json").write_bytes(original_report)
    (out/"rfx-model-a.antt").write_text(source)
    (out/"rfx-profile-a.json").write_text(json.dumps(profile,indent=2)+"\n")
    (out/"rfx-link-evidence.json").write_text(json.dumps({
        "profile":"RFX-2 development-only, fixed scalar call graph",
        "source_sha256":base.digest(rfx/"main.rt"),
        "source_proof_sha256":base.digest(rfx/"Lib.antt"),
        "theorem_sha256":base.digest(original_out/"sample.theorem"),
        "object_sha256":base.digest(original_out/"sample.object"),
        "verdict_sha256":base.digest(original_out/"sample-linux"),
        "linker_sha256":model.LINKER_SHA,
        "a":{"image_sha256":model.IMAGE_A_SHA,"offsets":dict(zip(model.ROOTS,model.OFFSETS_A)),"model_sha256":model.MODEL_SHA},
        "b":{"image_sha256":model.IMAGE_B_SHA,"offsets":dict(zip(model.ROOTS,model.OFFSETS_B)),"model_sha256":model.MODEL_B_SHA},
        "resource_grant":MINIMUM,"trusted_admission":False
    },indent=2)+"\n")
    new_profile={**profile,"profile":"RFX-2 alternate direct-object layout, development only",
                 "machine_code_sha256":model.IMAGE_B_SHA,"model_source_sha256":model.MODEL_B_SHA,
                 "entry_offsets":{"bounded":0,"lower":64,"remaining":48}}
    for name in ("antt_report_sha256","checker_kernel_build","admitted_declarations","checked_dependency_modules","assumed_axioms","holes"):
        new_profile.pop(name,None)
    profile_path=out/"rfx-profile-b.json"
    profile_path.write_text(json.dumps(new_profile,indent=2)+"\n")
    project=(machine/"model/antt-project.json").read_bytes()
    src=work/"rfx-layout-b"
    write_project(src,changed,project)
    box=base.sandbox_command(bwrap,tools,repo,src,out)
    result=subprocess.run([*box,"/tool/antt","report","--no-cache","-j",str(proof_threads()),"/probe/src"],
                          stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=900)
    report=out/"rfx-report-b.json"
    report.write_bytes(result.stdout)
    (out/"rfx-report-b.stderr").write_bytes(result.stderr)
    require(result.returncode==0,"Alternate exact-image machine proof rejected; inspect report")
    base.run("python3",machine/"check-report.py",report,machine/"deps.sha256",profile_path)
    print("[PASS] Alternate direct-object layout: swapped helpers and both rel32 calls independently re-proved",flush=True)
    # Negative check: tampered embedded relative operand with the original
    # instruction semantics must not be accepted as the same machine theorem.
    bad=work/"rfx-layout-b-bad"
    write_project(bad,model.wrong_relocation(changed,b),project)
    cmd=[*base.sandbox_command(bwrap,tools,repo,bad,out),"/tool/antt","check","--no-cache","-j",str(proof_threads()),"/probe/src"]
    r=subprocess.run(cmd,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=900)
    (out/"rfx-relocation-negative.log").write_bytes(r.stdout)
    require(r.returncode!=0 and b'TypeMismatch: in `decode_17`' in r.stdout,"Bad alternate relocation accepted or unexpected checker error")
    print("[PASS] Alternate model rejected corrupted call relocation",flush=True)
    # An independent resource-bound negative control retains the code and proof.
    bad_stack=work/"rfx-layout-b-stack-bad"
    old="Success (min (a - b) q) 16 21 4 3"
    require(old in changed,"Expected alternate stack contract absent")
    write_project(bad_stack,changed.replace(old,"Success (min (a - b) q) 15 21 4 3"),project)
    cmd=[*base.sandbox_command(bwrap,tools,repo,bad_stack,out),"/tool/antt","check","--no-cache","-j",str(proof_threads()),"/probe/src"]
    r=subprocess.run(cmd,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=900)
    (out/"rfx-stack-negative.log").write_bytes(r.stdout)
    require(r.returncode!=0 and b'TacticRefused: in `bounded_proof`' in r.stdout,"Impossible alternate stack bound accepted or unexpected checker error")
    print("[PASS] Alternate model rejected impossible 15-byte stack bound",flush=True)


def prepare_evidence(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf):
    loader.prepare_leaf(repo,tools,bwrap,work,out,prove,negative_proof,elf_leaf)
    replay_model(repo,tools,bwrap,work,out,migration)
    src=TARGET/"proof"
    prove(base.sandbox_command(bwrap,tools,repo,src,out),out,"rfxcore","abi")
    negative_proof(repo,tools,bwrap,work,out,src,"rfxcore","abi",
                   "if stack != 16 { return 0; }","if stack != 16 { return 1; }")
    raw=(out/"abi-linux").read_bytes()
    offset=elf_leaf(raw,"rfxcore::qualify",ABI_BYTES)
    (out/"abi.bin").write_bytes(raw[offset:offset+len(ABI_BYTES)])
    print("[PASS] Fresh ABI grant theorem and exact audited 46-byte leaf",flush=True)


def prepare(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf):
    prepare_evidence(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf)
    link_and_test_build(out,elf_leaf)
