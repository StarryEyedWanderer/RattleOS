# Deliberately narrow freestanding linker bridge: accept only the audited
# register-only leaf emitted by this pinned Rattle version (fuel=0 verdict).
import hashlib, struct, sys
from pathlib import Path

APPROVED = bytes.fromhex("81ff00020000730333c0c381ff00100000720333c0c385f6750b83fa017506b801000000c383fe01750b83fa027506b802000000c333c0c3")
APPROVED_SHA = "fe526168303f0d4cdf5a4b0b9bda71fc2826796466df890ef47f1de429f20024"

def symbol(path, name, machine, bits):
    b=Path(path).read_bytes()
    ident=b[:16]
    if ident[:4]!=b'\x7fELF' or ident[4]!=(2 if bits==64 else 1) or ident[5]!=1:
        raise ValueError("Unexpected ELF class or endianness")
    if bits==64:
        h=struct.unpack_from('<16sHHIQQQIHHHHHH',b)
        shfmt='<IIQQQQIIQQ'
        symfmt='<IBBHQQ'
    else:
        h=struct.unpack_from('<16sHHIIIIIHHHHHH',b)
        shfmt='<IIIIIIIIII'
        symfmt='<IIIBBH'
    if h[2]!=machine: raise ValueError("Unexpected ELF machine")
    shoff,shentsize,shnum=h[6],h[11],h[12]
    if shentsize!=struct.calcsize(shfmt) or not shnum:
        raise ValueError("Unexpected section header table")
    sections=[struct.unpack_from(shfmt,b,shoff+i*shentsize) for i in range(shnum)]
    matches=[]
    for sec in sections:
        if sec[1]!=2:continue # SHT_SYMTAB
        strings=sections[sec[6]]
        st=b[strings[4]:strings[4]+strings[5]]
        ent=sec[9]
        if ent!=struct.calcsize(symfmt):raise ValueError("Unexpected symbol entry size")
        for off in range(sec[4],sec[4]+sec[5],ent):
            fields=struct.unpack_from(symfmt,b,off)
            if bits==64: n,info,other,index,value,size=fields
            else: n,value,size,info,other,index=fields
            end=st.find(b'\0',n)
            if end<0 or st[n:end]!=name.encode():continue
            if info&15!=2 or index>=len(sections):raise ValueError("Symbol must be a defined function")
            text=sections[index]
            if not text[2]&4: raise ValueError("Symbol section is not executable")
            delta=value-text[3]
            if delta<0 or delta+size>text[5]:raise ValueError("Function outside its section")
            code=b[text[4]+delta:text[4]+delta+size]
            if len(code)!=size:raise ValueError("Truncated function")
            matches.append(code)
    if len(matches)!=1:raise ValueError(f"Expected exactly one symbol {name}, got {len(matches)}")
    return matches[0]

def approved(code):
    if code!=APPROVED or hashlib.sha256(code).hexdigest()!=APPROVED_SHA:
        raise SystemExit("Refusing unaudited or changed machine code: "+hashlib.sha256(code).hexdigest())

if sys.argv[1]=='extract':
    code=symbol(sys.argv[2],'pagecore::transition',62,64)
    approved(code)
    Path(sys.argv[3]).write_bytes(code)
    print(f"[PASS] Extracted the exact audited {len(code)}-byte leaf from the verified Linux verdict.")
    print("Leaf SHA-256:",APPROVED_SHA)
elif sys.argv[1]=='verify':
    approved(symbol(sys.argv[2],'rattle_transition',3,32))
    elf=Path(sys.argv[2]).read_bytes()
    # Multiboot v1 header must be wholly inside the first 8192 file bytes, aligned.
    magic=struct.pack('<I',0x1badb002)
    found=False
    for off in range(0,min(8192,len(elf))-11,4):
        if elf[off:off+4]==magic:
            a,b,c=struct.unpack_from('<III',elf,off)
            if (a+b+c)&0xffffffff==0:found=True;break
    if not found:raise SystemExit("Missing valid Multiboot header")
    print("[PASS] Freestanding ELF contains the identical approved leaf and valid Multiboot header.")
else:raise SystemExit("Usage: export_leaf.py extract ELF OUTPUT | verify BOOT_ELF")
