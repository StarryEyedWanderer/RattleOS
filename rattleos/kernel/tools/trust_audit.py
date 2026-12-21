#!/usr/bin/env python3
"""Audit the linked kernel layout and record explicit residual trust."""
import struct,json,hashlib

def require(ok,msg):
    if not ok: raise RuntimeError(msg)

def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

def check_image(raw):
    require(raw[:7]==b"\x7fELF\x02\x01\x01" and len(raw)>=64,"Bad kernel ELF")
    h=struct.unpack_from("<16sHHIQQQIHHHHHH",raw)
    require(h[1:3]==(2,62) and h[11]==64 and 0<h[12]<128 and h[13]<h[12],"Bad kernel ELF header")
    offsets=[h[6]+i*64 for i in range(h[12])]
    sections=[struct.unpack_from("<IIQQQQIIQQ",raw,o) for o in offsets]
    def contents(s):
        require(s[1]!=8 and s[4]+s[5]<=len(raw),"Section exceeds file")
        return raw[s[4]:s[4]+s[5]]
    def name(s,n):
        end=s.find(b"\0",n)
        require(0<=n<len(s) and end>=n,"Malformed ELF strings")
        return s[n:end].decode("ascii")
    names=[name(contents(sections[h[13]]),s[0]) for s in sections]
    symbols={}
    wanted={"__kernel_start","__kernel_text_end","__kernel_ro_end","__kernel_end",
            "trust19_low","trust19_ro_probe","trust19_nx_target","trust19_nx_resume"}
    for s in sections:
        if s[1]!=2: continue
        require(s[9]==24 and s[5]%24==0 and s[6]<len(sections),"Bad symbol table")
        strings=contents(sections[s[6]])
        for n,info,other,idx,val,size in struct.iter_unpack("<IBBHQQ",contents(s)):
            nm=name(strings,n)
            if nm in wanted:
                require(nm not in symbols,"Duplicate layout symbol")
                symbols[nm]=(idx,val,size)
    require(set(symbols)==wanted,"Missing kernel layout symbols")
    a,b,c,d=[symbols[n][1] for n in ("__kernel_start","__kernel_text_end","__kernel_ro_end","__kernel_end")]
    require(a==0x100000 and a<b<c<d<=0x200000 and not ((a|b|c|d)&4095),"Invalid kernel permission regions")
    expected={".multiboot":(a,b,2),".text":(a,b,6),".rodata":(b,c,2),".data":(c,d,3),".bss":(c,d,3)}
    found={}; ranges=[]
    for i,s in enumerate(sections):
        if not s[2]&2: continue
        nm=names[i]
        require(nm in expected and nm not in found,"Unexpected allocated section "+nm)
        lo,hi,flags=expected[nm]
        require(s[2]==flags and s[5]>0 and lo<=s[3]<s[3]+s[5]<=hi,"Invalid region or permissions: "+nm)
        require(s[1]==(8 if nm==".bss" else 1),"Invalid allocated section type")
        if s[1]!=8: contents(s)
        found[nm]=offsets[i];ranges.append((s[3],s[3]+s[5]))
    require(set(found)==set(expected),"Missing allocated sections")
    ordered=sorted(ranges)
    require(all(p[1]<=q[0] for p,q in zip(ordered,ordered[1:])),"Overlapping allocated sections")
    def check_probe(n,sec,data):
        i,val,_=symbols[n]
        require(0<i<len(sections) and names[i]==sec,"Wrong probe section: "+n)
        s=sections[i];delta=val-s[3]
        require(0<=delta and delta+len(data)<=s[5] and contents(s)[delta:delta+len(data)]==data,"Wrong probe bytes: "+n)
    check_probe("trust19_ro_probe",".rodata",b"\xa5")
    check_probe("trust19_nx_target",".data",b"\x0f\x0b")
    check_probe("trust19_nx_resume",".text",b"\xc3")
    i,val,size=symbols["trust19_low"]
    require(0<i<len(sections) and names[i]==".bss" and size==4096 and val%4096==0 and c<=val<=d-4096,"Bad low page table")
    return {"sections":found,"report":{"regions":{"RX":[a,b],"RO+NX":[b,c],"RW+NX":[c,d]},
            "page_counts":{"RX":(b-a)//4096,"RO+NX":(c-b)//4096,"RW+NX":(d-c)//4096},
            "allocated_sections":sorted(found),"probe_bytes":"exact","scope":"ELF layout audit, not CPU execution proof"}}

def negative_layout(raw,info):
    for sec,offset,value in ((".text",8,7),(".rodata",16,0x100000)):
        bad=bytearray(raw)
        struct.pack_into("<Q",bad,info["sections"][sec]+offset,value)
        try: check_image(bytes(bad))
        except RuntimeError: continue
        raise RuntimeError("Accepted corrupt section: "+sec)

def write_ledger(out,tools,migration):
    models={}
    for suffix in ("a","b"):
        p=out/("rfx-report-"+suffix+".json")
        r=json.loads(p.read_text());t=r["trust"]
        require(t["assumed"]==[] and t["native_extensions"]==["nat"],"Unexpected RFX trust assumptions")
        models[suffix]={"report_sha256":sha(p),"checker":r["antt"],"trust":t}
    files=("logic.args","logic.hashes","trust19.theorem","trust19-linux","trust19-layout.json",
           "kernel_flags.bin","boot_span.bin","record_next.bin")
    ledger={"profile":"trust19-development-only","production_authorized":False,
        "candidate_revision":(migration/"revision.txt").read_text().strip(),
        "tools":{n:sha(tools/n) for n in ("rattle","antt")},
        "artifacts":{n:sha(out/n) for n in files},"rfx_machine_model_reports":models,
        "remaining_trust":["bootstrap assembly and mappings before sealing",
            "CPU, firmware, QEMU/PIC/PIT and bootloader assumptions",
            "Rattle/ANTT checker, compiler, logic libraries and native extensions",
            "host build tools, linker and Python checks; privileged C/assembly adapter",
            "hardware page table/TLB behavior, no DMA or multiprocessor model"],
        "scope":"Explicit partial trust inventory. RFX reports cover the embedded machine fixtures only, not every theorem or instruction."}
    (out/"trust19-ledger.json").write_text(json.dumps(ledger,indent=2)+"\n")
