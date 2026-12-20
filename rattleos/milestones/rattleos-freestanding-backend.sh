#!/usr/bin/env bash
# RattleOS Milestone 13: restricted direct-object freestanding backend.
# Development-only. Does not install a kernel or modify the milestone 12 gate.
set -euo pipefail
mode="${1:-}"
case "$mode" in ""|--build-only|--boot-only) ;; *) echo "Usage: bash $0 [--build-only|--boot-only]" >&2; exit 2 ;; esac
sandbox="${RATTLE_SANDBOX:-$HOME/src/rattle-sandbox}"
repo="${RATTLE_REPO:-$HOME/src/rattle}"
lab="${RATTLEOS_DIR:-$HOME/src/rattleos-lab}"
tools="$sandbox/rattle-x86_64-unknown-linux-musl"
bwrap_bin="${BWRAP:-bwrap}"
image="$lab/rattleos-rfx.elf"
fail() { echo "ERROR: $*" >&2; exit 1; }
if [[ "$mode" != --build-only ]]; then
    command -v qemu-system-x86_64 >/dev/null || fail "Missing QEMU."
    command -v timeout >/dev/null || fail "Missing timeout."
fi
if [[ "$mode" != --boot-only ]]; then
    for cmd in gcc as ld objcopy python3 sha256sum sed grep cmp "$bwrap_bin" nice; do
        command -v "$cmd" >/dev/null || fail "Missing $cmd."
    done
    old="$sandbox/output/gate12"
    [[ -r "$old/logic.args" && -r "$old/logic.hashes" ]] || fail "Run milestone 12 (rattleos-admission.sh) first."
    [[ -d "$repo/rattle" && -d "$repo/antt" ]] || fail "Missing Rattle source repository."
    printf '%s  %s\n' f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0 "$tools/rattle" | sha256sum -c - || fail "Unapproved Rattle compiler."
    printf '%s  %s\n' d0c5009a2caf3a12c0257a93821281ee17e197efe77560d6b2658cbfbcccb6fe "$tools/antt" | sha256sum -c - || fail "Unapproved AnTT checker."
    mkdir -p "$sandbox/output" "$lab"
    build="$(mktemp -d "$sandbox/output/target13.XXXXXXXX")"
    src="$build/src"; out="$build/out"; mkdir -p "$src" "$out"
    cp "$old/logic.args" "$old/logic.hashes" "$out/"
    (
        cd "$out"
        sha256sum -c - <<'LOGIC_HASHES'
491338c86cd94e6d0281df77dcde5a178142684b1954b6b163bc8a1470a5023c  logic.args
7687711a4d6877d1e9086934145c6e92cda9b10fcd5c7fcdbdb13c5b9ca1f985  logic.hashes
LOGIC_HASHES
    ) || fail "Logic identity mismatch."
    echo "===================================="
    echo " RattleOS - Milestone 13"
    echo " RFX-1 direct-object backend lab"
    echo " Development only | no admission change"
    echo "===================================="
    cat > "$src/main.rt" <<'RFX_SOURCE'
#[inline(never)]
#[total]
pub fn lower(a: u64, b: u64) -> u64
    ensures bounds { (result ≤ a) × (result ≤ b) }
    ensures choice { (result ≡ a) ⊎ (result ≡ b) }
{
    if a < b { return a; }
    b
}
#[inline(never)]
#[total]
pub fn remaining(limit: u64, used: u64) -> u64
    ensures cap { result ≤ limit }
    ensures valid { (used ≤ limit) → result ≡ limit - used }
    ensures invalid { (limit < used) → result ≡ 0 }
{
    if used > limit { return 0; }
    limit - used
}
#[inline(never)]
#[total]
pub fn bounded(limit: u64, used: u64, request: u64) -> u64
    ensures cap { (result ≤ limit) × (result ≤ request) }
    ensures available { (used ≤ limit) → result ≤ limit - used }
    ensures invalid { (limit < used) → result ≡ 0 }
{
    let left = remaining(limit, used);
    lower(left, request)
}
fn main() -> u8 {
    if lower(2,3) != 2 {return 1;}
    if remaining(100,20) != 80 {return 2;}
    if bounded(100,20,81) != 80 {return 3;}
    if bounded(1,2,5) != 0 {return 4;}
    0
}
RFX_SOURCE
    cat > "$src/Lib.antt" <<'RFX_SOURCE'
from RattleGenerated.Prelude use ThisTarget
mod proofs ⦃this_target : ThisTarget⦄ where
use Rattle.boundedcore.crate.needs as needs

pub lower {𝓁} : needs.lower-needs {𝓁}
lower = record {
  returns-then-a-b-clause-bounds = λ known. grind_qf;
  returns-then-a-b-clause-choice = λ known. grind_qf;
  returns-clause-bounds = λ known. grind_qf;
  returns-clause-choice = λ known. grind_qf;
}

pub remaining {𝓁} : needs.remaining-needs {𝓁}
remaining = record {
  returns-then-used-limit-clause-cap = λ known. grind_qf;
  returns-then-used-limit-clause-valid = λ known. λ allowed. grind_qf;
  returns-then-used-limit-clause-invalid = λ known. λ allowed. grind_qf;
  overflow_sub-result = λ known. grind_qf;
  returns-clause-cap = λ known. grind_qf;
  returns-clause-valid = λ known. λ allowed. grind_qf;
  returns-clause-invalid = λ known. λ allowed. grind_qf;
}

pub bounded {𝓁} : needs.bounded-needs {𝓁}
bounded = record {
  returns-clause-cap = λ known. grind_qf;
  returns-clause-available = λ known. λ allowed. grind_qf (known.remaining-left.ensures.valid allowed);
  returns-clause-invalid = λ known. λ allowed. grind_qf (known.remaining-left.ensures.invalid allowed);
}
RFX_SOURCE
    cat > "$src/rfx.py" <<'RFX_SOURCE'
#!/usr/bin/env python3
"""RFX-1: restricted direct object linker, development-only."""
import struct,sys,re,json,hashlib
from pathlib import Path
from dataclasses import dataclass

MASK=(1<<64)-1
STATE=0x8f3ad52c69e41b7d
WORD=0xd6b14c937e25a8f7
HEADER=b'rattle 178810e5606b0129 object\n'
def require(ok, why):
    if not ok: raise ValueError(why)
def mix(s,w):
    t=s^((w*WORD)&MASK)
    return (((t<<29)|(t>>35))*STATE)&MASK
def checksum(b):
    lanes=[STATE]*4
    for off in range(0,len(b)+1,32):
        block=b[off:off+32].ljust(32,b'\0')
        lanes=[mix(x,y) for x,y in zip(lanes,struct.unpack('<4Q',block))]
    value=len(b)
    for x in lanes:value=mix(value,x)
    return struct.pack('<Q',value)
def checked(b):
    require(len(b)>=8 and checksum(b[:-8])==b[-8:],"object checksum mismatch")
    return b[:-8]
class Reader:
    def __init__(self,b):self.b=b;self.p=0
    def take(self,n):
        require(0<=n<=len(self.b)-self.p,"truncated object field")
        x=self.b[self.p:self.p+n];self.p+=n;return x
    def num(self,n):return int.from_bytes(self.take(n),'little')
    def u8(self):return self.num(1)
    def u32(self):return self.num(4)
    def u64(self):return self.num(8)
    def count(self):
        n=self.u8()
        if n==255:
            n=self.u32();require(n>=255,"noncanonical count")
        require(n<10000,"too many records")
        return n
    def blob(self):return self.take(self.u32())
    def symbol(self):
        t=self.u8()
        if t in (0,1,2,5,6,7,8):return(t,self.u64())
        if t==3:
            r=self.u8()
            require(r<=16,"unknown runtime")
            return (t,r,self.u64()) if r==9 else (t,r,self.u8()) if r==10 else (t,r)
        if t==4:return(t,self.u8())
        raise ValueError("unknown symbol kind")
    def declaration(self):
        sym=self.symbol();name=self.take(self.count()).decode('utf8');interface=self.blob()
        return sym,name,interface
    def end(self):require(self.p==len(self.b),"trailing object bytes")
@dataclass
class Item:
    sym:tuple
    name:str
    kind:int
    code:bytes
    rels:list
def parse(raw):
    require(len(raw)<8*1024*1024 and raw.startswith(HEADER),"bad compiler/version or oversized object")
    r=Reader(raw[len(HEADER):])
    checked(r.take(r.u64()))
    # This pinned compiler encodes its compilation limits as a u32 plus checksum.
    checked(r.take(12))
    b=r.b[r.p:]
    read=Reader(checked(b[-24:-12])).u32()
    whole=Reader(checked(b[-12:])).u32()
    require(0<=read<=whole<=len(b)-36,"bad stored listing size")
    # listing is redundant; the main object blocks/index are authoritative.
    b=b[:len(b)-24-whole]
    size=Reader(checked(b[-12:])).u32()
    require(8<=size<=len(b)-12,"bad block index")
    i=Reader(checked(b[-12-size:-12]))
    imports=[i.declaration() for _ in range(i.count())]
    lengths=i.blob(); sums=i.blob();i.end()
    require(len(lengths)%8==0 and len(lengths)==len(sums),"bad block index lengths")
    lens=struct.unpack('<'+'Q'*(len(lengths)//8),lengths)
    require(sum(lens)==len(b)-12-size,"block lengths do not partition object")
    items={};pos=0
    for k,n in enumerate(lens):
        block=b[pos:pos+n];pos+=n
        require(block[-8:]==sums[k*8:k*8+8],"block checksum identity")
        q=Reader(checked(block))
        for _ in range(q.count()):
            sym,name,_iface=q.declaration();kind=q.u8();code=b'';rels=[]
            if kind==0:
                code=q.blob()
                for _ in range(q.count()):
                    off,field=q.u32(),q.u8()
                    extra=q.u8() if field==5 else q.u32() if field in (6,7) else None
                    require(field<=7,"unsupported relocation encoding")
                    rels.append((off,field,q.symbol(),extra))
            elif kind in (1,2):
                for _ in range(q.count()):q.take(q.u64());q.u64()
                for _ in range(q.count()):q.u64();q.symbol();q.u64()
                q.u64()
            elif kind in (3,4,5):q.u64();q.u64()
            else:raise ValueError("unknown definition kind")
            require(sym not in items,"duplicate definition")
            items[sym]=Item(sym,name,kind,code,rels)
        q.end()
    return items,imports

def elf_functions(raw):
    require(len(raw)<16*1024*1024 and raw[:6]==b'\x7fELF\x02\x01',"bad verdict ELF")
    h=struct.unpack_from('<16sHHIQQQIHHHHHH',raw)
    require(h[2]==62 and h[11]==64 and 0<h[12]<4096,"bad verdict architecture or sections")
    require(h[6]+h[12]*64<=len(raw),"bad section extent")
    sections=[struct.unpack_from('<IIQQQQIIQQ',raw,h[6]+64*i) for i in range(h[12])]
    def sx(s):
        require(s[4]+s[5]<=len(raw),"section exceeds file")
        return raw[s[4]:s[4]+s[5]]
    syms={}
    for s in sections:
        if s[1]!=2:continue
        require(s[9]==24 and s[5]%24==0 and s[6]<len(sections),"bad symbol table")
        st=sx(sections[s[6]])
        for n,info,other,idx,v,z in struct.iter_unpack('<IBBHQQ',sx(s)):
            if info&15!=2 or not z or not idx or idx>=len(sections):continue
            t=sections[idx]
            if not t[2]&4:continue
            require(n<len(st) and st.find(b'\0',n)>=0,"invalid symbol name")
            name=st[n:st.index(b'\0',n)].decode()
            require(v>=t[3] and v-t[3]+z<=t[5],"bad symbol range")
            code=sx(t)[v-t[3]:v-t[3]+z]
            require(name not in syms,"duplicate function name")
            syms[name]=(v,code)
    return syms

OVERFLOW=(3,1)
TRAP=b'\xcc\x0f\x0b'
def patch(item, addresses):
    out=bytearray(item.code);used=set()
    for off,field,target,extra in item.rels:
        require(field==0,"only Near rel32 supported")
        require(off>=1 and off+4<=len(out),"relocation outside function")
        require(not used.intersection(range(off,off+4)),"overlapping relocations")
        used.update(range(off,off+4))
        require(out[off:off+4]==b'\0'*4,"unexpected relocation placeholder")
        # Only direct calls/jumps, plus conditional near branch to the stack trap.
        if target==OVERFLOW:
            require(off>=2 and out[off-2:off]==b'\x0f\x8c',"unexpected overflow relocation")
        else:
            require(out[off-1] in (0xe8,0xe9),"not a direct call/jump relocation")
        require(target in addresses,"unresolved relocation")
        delta=addresses[target]-(addresses[item.sym]+off+4)
        require(-(1<<31)<=delta<(1<<31),"rel32 range exceeded")
        struct.pack_into('<i',out,off,delta)
    return bytes(out)
def link(items,ref,roots):
    require(0<len(roots)<=32 and len(roots)==len(set(roots)),"invalid entry list")
    names={}
    for sym,x in items.items():
        if sym[0]==0:
            require(x.name not in names,"duplicate function name")
            names[x.name]=sym
    seen=set();visiting=set()
    def visit(sym):
        if sym==OVERFLOW:return
        require(sym in items and sym[0]==0,"unsupported or missing dependency")
        require(sym not in visiting,"recursive call graph unsupported")
        if sym in seen:return
        visiting.add(sym);item=items[sym]
        require(item.kind==0 and 0<len(item.code)<=65536,"expected bounded code function")
        require(len(seen)+len(visiting)<=256,"too many functions")
        for _,_,target,_ in item.rels:visit(target)
        visiting.remove(sym);seen.add(sym)
    for n in roots:
        require(n in names,"unknown root: "+n);visit(names[n])
    targets=sorted(seen,key=lambda sym:items[sym].name)
    require(ref.get('_overflow',(None,None))[1]==TRAP,"reference overflow stub differs")
    ref_addr={OVERFLOW:ref['_overflow'][0]}
    for sym in targets:
        require(items[sym].name in ref,"reference verdict missing "+items[sym].name)
        ref_addr[sym]=ref[items[sym].name][0]
    # Reconstruct bytes at verdict's addresses. No bytes are copied from the ELF.
    for sym in targets:
        require(patch(items[sym],ref_addr)==ref[items[sym].name][1],
                "object/verdict correspondence failed: "+items[sym].name)
    offset={};image=bytearray()
    for sym in targets+[OVERFLOW]:
        image.extend(b'\xcc'*((-len(image))%16))
        offset[sym]=len(image)
        image.extend(items[sym].code if sym!=OVERFLOW else TRAP)
    require(len(image)<=65536,"image exceeds profile size")
    for sym in targets:
        code=patch(items[sym],offset)
        image[offset[sym]:offset[sym]+len(code)]=code
    return bytes(image),{
        "format":"RFX-1","profile":"development-only/x86_64-scalar-rel32",
        "trusted_admission":False,"stack_guard_register":"r15",
        "entries":{name:offset[names[name]] for name in roots},
        "functions":{items[s].name:{"offset":offset[s],"size":len(items[s].code)} for s in targets},
        "overflow_trap_offset":offset[OVERFLOW],
        "relocations":sum(len(items[s].rels) for s in targets),
        "image_size":len(image),"image_sha256":hashlib.sha256(image).hexdigest(),
    }

def write_image(object_path,verdict_path,outdir,roots):
    raw=Path(object_path).read_bytes();vraw=Path(verdict_path).read_bytes()
    items,_=parse(raw);ref=elf_functions(vraw)
    image,manifest=link(items,ref,roots)
    manifest["object_sha256"]=hashlib.sha256(raw).hexdigest()
    manifest["verdict_sha256"]=hashlib.sha256(vraw).hexdigest()
    out=Path(outdir);out.mkdir(parents=True,exist_ok=True)
    (out/'image.bin').write_bytes(image)
    (out/'image.json').write_text(json.dumps(manifest,indent=2,sort_keys=True)+'\n')
    print("[PASS] Direct object link:",len(manifest["functions"]),"functions,",manifest["relocations"],"relocations,",len(image),"bytes")
    print("[PASS] Every relocated reachable function matches the proved Linux verdict at its reference address")
    print("[PASS] No Linux startup/runtime linked; overflow stub only")
    return manifest

if __name__=='__main__':
    try:
        require(len(sys.argv)>=5,"usage: rfx.py OBJECT VERIFIED-ELF OUTDIR ROOT...")
        write_image(*sys.argv[1:4],sys.argv[4:])
    except (ValueError,struct.error,UnicodeError,OSError) as e:
        sys.exit("DENIED: "+str(e))
RFX_SOURCE
    cat > "$src/conformance.py" <<'RFX_SOURCE'
import dataclasses,copy,json,sys
from pathlib import Path
from rfx import *
out=Path(sys.argv[1]);raw=(out/'sample.object').read_bytes();vr=(out/'sample-linux').read_bytes()
items,imports=parse(raw);refs=elf_functions(vr)
roots=['boundedcore::bounded','boundedcore::lower','boundedcore::remaining']
image,meta=link(items,refs,roots)
assert image==(out/'rfx/image.bin').read_bytes()
assert link(items,refs,roots)[0]==image
print('[PASS] deterministic link; three independently callable entry points')
target=next(s for s,x in items.items() if x.name==roots[0] and s[0]==0)
leaf=next(s for s,x in items.items() if x.name==roots[1] and s[0]==0)
def reject(name,f):
    try:f()
    except (ValueError,struct.error,UnicodeError):print('[DENY]',name)
    else:raise SystemExit('accepted negative case: '+name)
def altered(sym,**kw):
    copy=dict(items);copy[sym]=dataclasses.replace(items[sym],**kw);return copy
reject('bad object header',lambda:parse(b'x'+raw[1:]))
reject('truncation',lambda:parse(raw[:-1]))
reject('trailing data',lambda:parse(raw+b'\0'))
reject('object checksum corruption',lambda:parse(raw[:140]+bytes([raw[140]^1])+raw[141:]))
reject('unknown root',lambda:link(items,refs,['missing']))
reject('duplicate root',lambda:link(items,refs,[roots[0]]*2))
rels=items[target].rels
reject('unsupported runtime dependency',lambda:link(altered(target,rels=[(rels[0][0],0,(3,2),None)]+rels[1:]),refs,roots))
reject('unresolved function',lambda:link(altered(target,rels=rels[:1]+[(rels[1][0],0,(0,0),None)]+rels[2:]),refs,roots))
reject('recursive graph',lambda:link(altered(target,rels=rels[:1]+[(rels[1][0],0,target,None)]+rels[2:]),refs,roots))
reject('unsupported relocation',lambda:link(altered(target,rels=[(rels[0][0],5,rels[0][2],0)]+rels[1:]),refs,roots))
reject('out-of-bounds relocation',lambda:link(altered(target,rels=[(len(items[target].code),0,OVERFLOW,None)]+rels[1:]),refs,roots))
reject('overlapping relocation',lambda:link(altered(target,rels=rels+[rels[0]]),refs,roots))
reject('altered object code',lambda:link(altered(leaf,code=b'\x90'+items[leaf].code[1:]),refs,roots))
reject('altered reference bytes',lambda:link(items,dict(refs,**{roots[1]:(refs[roots[1]][0],b'\xc3')}),roots))
reject('missing verdict function',lambda:link(items,{n:v for n,v in refs.items() if n!=roots[1]},roots))
print('[PASS] all 15 negative linker tests')
# Output ABI entry offsets for embedding the same image in separate harnesses.
with (out/'entries.inc').open('w') as f:
    for name,off in meta['entries'].items():f.write(f'.set RFX_{name.split("::")[-1]}, {off}\n')
from itertools import product
from random import Random
edge=[0,1,2,31,32,255,256,1023,1024,(1<<63)-1,1<<63,(1<<64)-2,MASK]
rng=Random(13)
vectors=list(product(edge,repeat=3))+[tuple(rng.getrandbits(64) for _ in range(3)) for _ in range(1000)]
with (out/'vectors.bin').open('wb') as f:
    for l,u,q in vectors:
        left=l-u if u<=l else 0
        f.write(struct.pack('<6Q',l,u,q,left,min(l,q),min(left,q)))
assert len(vectors)==3197
RFX_SOURCE
    cat > "$src/native.S" <<'RFX_SOURCE'
.text
.include "entries.inc"
.macro wrapper name, offset, base
.global \name
.type \name,@function
\name:
    push %r15
    lea -65536(%rsp),%r15
    call \base+\offset
    pop %r15
    ret
.size \name,.-\name
.endm
wrapper bounded, RFX_bounded, image_a
wrapper lower, RFX_lower, image_a
wrapper remaining, RFX_remaining, image_a
wrapper bounded_b, RFX_bounded, image_b
.balign 4096
image_a:
.incbin "rfx/image.bin"
.balign 4096
image_b:
.incbin "rfx/image.bin"
.section .note.GNU-stack,"",@progbits
RFX_SOURCE
    cat > "$src/native-test.c" <<'RFX_SOURCE'
typedef unsigned long long u64;
extern u64 bounded(u64,u64,u64), lower(u64,u64), remaining(u64,u64), bounded_b(u64,u64,u64);
static u64 random64(u64 *s) {
    *s ^= *s << 13; *s ^= *s >> 7; *s ^= *s << 17; return *s;
}
static int test(u64 l,u64 u,u64 q) {
    u64 left=u<=l?l-u:0, answer=left<q?left:q;
    return lower(l,q)==(l<q?l:q) && remaining(l,u)==left &&
           bounded(l,u,q)==answer && bounded_b(l,u,q)==answer;
}
int run(void) {
    u64 edge[]={0,1,2,31,32,255,256,1023,1024,0x7fffffffffffffffULL,
        0x8000000000000000ULL,0xfffffffffffffffeULL,~0ULL};
    for(unsigned i=0;i<13;i++) for(unsigned j=0;j<13;j++) for(unsigned k=0;k<13;k++)
        if(!test(edge[i],edge[j],edge[k]))return 1;
    u64 s=0xd27eb2f3ae559477ULL;
    for(unsigned i=0;i<100000;i++) {
        u64 l=random64(&s),u=random64(&s),q=random64(&s);
        if(!test(l,u,q))return 2;
    }
    return 0;
}
RFX_SOURCE
    cat > "$src/start.S" <<'RFX_SOURCE'
.text
.global _start
_start:
    andq $-16,%rsp
    call run
    mov %eax,%edi
    mov $60,%eax
    syscall
    ud2
.section .note.GNU-stack,"",@progbits
RFX_SOURCE
    cat > "$src/boot.S" <<'RFX_SOURCE'
/* Development-only Multiboot conformance harness. */
.set MB_MAGIC, 0x1badb002
.set MB_FLAGS, 0x00000003
.section .multiboot,"a",@progbits
.balign 4
.long MB_MAGIC,MB_FLAGS,-(MB_MAGIC+MB_FLAGS)

.section .text.boot,"ax",@progbits
.code32
.global _start
_start:
    cli
    cld
    cmpl $0x2badb002,%eax
    jne boot_fail
    movl $stack_top,%esp
    /* QEMU Multiboot starts in 32-bit protected mode, paging off. */
    movl $page_tables,%edi
    xorl %eax,%eax
    movl $(3*4096/4),%ecx
    rep stosl
    movl $pdpt,%eax
    orl $3,%eax
    movl %eax,pml4
    movl $pd,%eax
    orl $3,%eax
    movl %eax,pdpt
    /* Identity-map only the first 64 MiB using 2 MiB pages. */
    movl $pd,%edi
    movl $0x83,%eax
    movl $32,%ecx
1:  movl %eax,0(%edi)
    movl $0,4(%edi)
    addl $0x200000,%eax
    addl $8,%edi
    loop 1b
    lgdt gdt_ptr
    movl %cr4,%eax
    orl $0x20,%eax
    movl %eax,%cr4
    movl $pml4,%eax
    movl %eax,%cr3
    movl $0xc0000080,%ecx
    rdmsr
    orl $0x100,%eax
    wrmsr
    movl %cr0,%eax
    orl $0x80000001,%eax
    movl %eax,%cr0
    ljmp $0x08,$long_mode
boot_fail:
    movw $0xf4,%dx
    movl $0x11,%eax
    outl %eax,%dx
    cli
2:  hlt
    jmp 2b

.code64
long_mode:
    movw $0x10,%ax
    movw %ax,%ds
    movw %ax,%es
    movw %ax,%ss
    movw %ax,%fs
    movw %ax,%gs
    movl $stack_top,%esp
    andq $-16,%rsp
    cld
    call uart_init
    movl $banner,%esi
    call print
    /* Check EFER.LMA directly. */
    movl $0xc0000080,%ecx
    rdmsr
    testl $0x400,%eax
    jz failed
    movl $long_ok,%esi
    call print
    movl $stack_bottom+256,%r15d


    /* Each record has limit, used, request, expected remaining, expected lower, expected bounded. */
    movl $vectors,%r12d
    movl $VECTOR_COUNT,%r13d
test_next:
    movq 0(%r12),%rdi
    movq 16(%r12),%rsi
    call image_a+RFX_lower
    cmpq 32(%r12),%rax
    jne failed
    movq 0(%r12),%rdi
    movq 8(%r12),%rsi
    call image_a+RFX_remaining
    cmpq 24(%r12),%rax
    jne failed
    movq 0(%r12),%rdi
    movq 8(%r12),%rsi
    movq 16(%r12),%rdx
    call image_a+RFX_bounded
    cmpq 40(%r12),%rax
    jne failed
    movq 0(%r12),%rdi
    movq 8(%r12),%rsi
    movq 16(%r12),%rdx
    call image_b+RFX_bounded
    cmpq 40(%r12),%rax
    jne failed
    addq $48,%r12
    decl %r13d
    jnz test_next
    movl $tests_ok,%esi
    call print
    jmp passed
passed:
    movl $bye,%esi
    call print
    movw $0xf4,%dx
    movl $0x10,%eax
    outl %eax,%dx
    jmp halt
failed:
    movl $error_text,%esi
    call print
    movw $0xf4,%dx
    movl $0x11,%eax
    outl %eax,%dx
halt:
    cli
3:  hlt
    jmp 3b

uart_init:
    movw $0x3f9,%dx
    xorl %eax,%eax
    outb %al,%dx
    movw $0x3fb,%dx
    movb $0x80,%al
    outb %al,%dx
    movw $0x3f8,%dx
    movb $1,%al
    outb %al,%dx
    movw $0x3f9,%dx
    xorl %eax,%eax
    outb %al,%dx
    movw $0x3fb,%dx
    movb $3,%al
    outb %al,%dx
    movw $0x3fa,%dx
    movb $0xc7,%al
    outb %al,%dx
    movw $0x3fc,%dx
    movb $3,%al
    outb %al,%dx
    ret
uart_put:
    movb %al,%r8b
4:  movw $0x3fd,%dx
    inb %dx,%al
    testb $0x20,%al
    jnz 5f
    pause
    jmp 4b
5:  movw $0x3f8,%dx
    movb %r8b,%al
    outb %al,%dx
    ret
print:
    subq $8,%rsp
8:  lodsb
    testb %al,%al
    jz 9f
    call uart_put
    jmp 8b
9:  addq $8,%rsp
    ret
.section .rodata,"a",@progbits
.balign 8
gdt:
    .quad 0
    .quad 0x00af9a000000ffff
    .quad 0x00cf92000000ffff
gdt_end:
gdt_ptr:
    .word gdt_end-gdt-1
    .long gdt

banner: .asciz "\r\n====================================\r\n RattleOS - Milestone 13 RFX-1\r\n Direct-object freestanding backend lab\r\n No Linux | offline | development only\r\n====================================\r\n"
long_ok: .asciz "[PASS] 64-bit mode; bounded stack guard in R15\r\n"
tests_ok: .asciz "[PASS] 3197 vectors, four calls each, two distinct image addresses\r\n[PASS] Three directly linked functions, inter-function calls and stack guard\r\n"
error_text: .asciz "[FAIL] Bare-metal RFX-1 test\r\n"
bye: .asciz "[PASS] Direct-object freestanding image executed without Linux.\r\n"
.balign 16
vectors:
.incbin "vectors.bin"
.section .bss,"aw",@nobits
.balign 4096
page_tables:
pml4: .skip 4096
pdpt: .skip 4096
pd: .skip 4096
.balign 16
stack_bottom: .skip 16384
stack_top:


.include "entries.inc"
.set VECTOR_COUNT,3197
.section .rfx.a,"ax",@progbits
.balign 4096
image_a:
.incbin "rfx/image.bin"
.section .rfx.b,"ax",@progbits
.balign 4096
image_b:
.incbin "rfx/image.bin"
.section .note.GNU-stack,"",@progbits
RFX_SOURCE
    cat > "$src/boot.ld" <<'RFX_SOURCE'
OUTPUT_FORMAT(elf32-i386)
OUTPUT_ARCH(i386)
ENTRY(_start)
PHDRS {
    text PT_LOAD FLAGS(5);
    data PT_LOAD FLAGS(6);
}
SECTIONS {
    . = 0x100000;
    .multiboot ALIGN(4) : { KEEP(*(.multiboot)) } :text
    .text ALIGN(16) : { *(.text.boot) *(.text.rattle) *(.text*) } :text
    .rfx.a ALIGN(4096) : { KEEP(*(.rfx.a)) } :text
    .rfx.b ALIGN(4096) : { KEEP(*(.rfx.b)) } :text
    .rodata ALIGN(16) : { *(.rodata*) } :text
    .data ALIGN(4096) : { *(.data*) } :data
    .bss ALIGN(4096) (NOLOAD) : { *(.bss*) *(COMMON) } :data
    __kernel_end = .;
    ASSERT(__kernel_end <= 0x200000, "Boot harness overlaps page pool")
    /DISCARD/ : { *(.note*) *(.eh_frame*) *(.comment*) }
}
RFX_SOURCE
    box() {
        nice -n 10 "$bwrap_bin" --unshare-all --die-with-parent --new-session --clearenv --cap-drop ALL \
            --ro-bind "$tools" /tool --ro-bind "$src" /probe --ro-bind "$repo" /src \
            --bind "$out" /out --proc /proc --dev /dev --tmpfs /tmp --setenv HOME /tmp --chdir /tmp -- "$@"
    }
    logic=()
    while IFS= read -r arg; do logic+=(--logic "$arg"); done < "$out/logic.args"
    echo "Checking three Rattle functions, eight explicit contracts and totality..."
    time box /tool/rattle theorem --threads 2 --crate-name boundedcore --output /out/sample.theorem \
        --logic-hashes /out/logic.hashes "${logic[@]}" --antt Lib.antt=/probe/Lib.antt /probe/main.rt 2>&1 | tee "$out/theorem.log"
    echo "[PASS] Theorem checked without proof bypasses."
    echo "Compiling verified reference verdict (not used as image input)..."
    time box /tool/rattle verdict --fuel 0 --no-fallback --threads 2 --crate-name boundedcore --output /out/sample-linux \
        --logic-hashes /out/logic.hashes "${logic[@]}" --stack-size 1048576 --table-space 1048576 /out/sample.theorem 2>&1 | tee "$out/verdict.log"
    box /out/sample-linux || fail "Reference verdict smoke test failed."
    echo "Compiling native Rattle object before Linux linking..."
    box /tool/rattle bodies --threads 2 --crate-name boundedcore --output /out/sample.bodies /probe/main.rt
    box /tool/rattle object --threads 2 --crate-name boundedcore --output /out/sample.object /out/sample.bodies
    python3 "$src/rfx.py" "$out/sample.object" "$out/sample-linux" "$out/rfx" boundedcore::bounded boundedcore::lower boundedcore::remaining
    python3 "$src/conformance.py" "$out"
    echo "Testing stand-alone code at two addresses (no Rattle Linux runtime)..."
    (
        cd "$out"
        as --64 "$src/native.S" -o native.o
        gcc -O2 -Wall -Wextra -Werror -ffreestanding -fno-builtin -fno-stack-protector -fcf-protection=none \
            -nostdlib -static -no-pie "$src/native-test.c" "$src/start.S" native.o -o native-test
    )
    box /out/native-test || fail "Freestanding native ABI test failed."
    echo "[PASS] 102197 test vectors, 408788 direct calls, including two linked image addresses."
    echo "Checking that a deliberately false implementation cannot obtain a theorem..."
    original_src="$src"
    mkdir -p "$build/bad-src"
    cp "$src/Lib.antt" "$build/bad-src/Lib.antt"
    sed 's/if used > limit { return 0; }/if used > limit { return 1; }/' "$src/main.rt" > "$build/bad-src/main.rt"
    src="$build/bad-src"
    if box /tool/rattle theorem --threads 2 --crate-name boundedcore --output /out/rejected.theorem \
        --logic-hashes /out/logic.hashes "${logic[@]}" --antt Lib.antt=/probe/Lib.antt /probe/main.rt > "$out/rejected.log" 2>&1; then
        fail "Incorrect implementation unexpectedly received a theorem."
    fi
    src="$original_src"
    [[ ! -e "$out/rejected.theorem" ]] && grep -q "goal does not follow" "$out/rejected.log" || fail "Negative proof test did not fail for an expected mathematical reason."
    echo "[PASS] AnTT rejected the false invalid-input and cap contracts."
    echo "Assembling the independent Multiboot test harness..."
    (
        cd "$out"
        as --32 "$src/boot.S" -o boot.o
        ld -m elf_i386 -T "$src/boot.ld" -o rfx-boot.elf boot.o
        objcopy --dump-section .rfx.a=copy-a.bin --dump-section .rfx.b=copy-b.bin rfx-boot.elf
        cmp copy-a.bin rfx/image.bin
        cmp copy-b.bin rfx/image.bin
    )
    echo "[PASS] Both embedded image sections equal the independently linked RFX bytes."
    (
        cd "$build"
        sha256sum src/main.rt src/Lib.antt src/rfx.py src/conformance.py out/sample.theorem out/sample.object out/sample-linux \
            out/rfx/image.bin out/rfx/image.json out/rfx-boot.elf > evidence.sha256
    )
    cp "$out/rfx-boot.elf" "$image.tmp"
    mv "$image.tmp" "$image"
    sha256sum "$image" > "$image.sha256"
    echo "[PASS] Milestone 13 host build and conformance."
    echo "RFX image and manifest: $out/rfx/"
    echo "Proof, source, object, logs, and evidence: $build"
    echo "Bare-metal harness: $image"
    echo "Existing admission kernel and package policy remain unchanged."
    echo "NOTE: RFX-1 is development-only; translation correspondence is tested, not a new formal theorem."
fi
[[ "$mode" == "--build-only" ]] && exit 0
[[ -r "$image" && -r "$image.sha256" ]] || fail "Build milestone 13 first."
sha256sum -c "$image.sha256" || fail "Boot image hash mismatch."
accel="${RATTLEOS_ACCEL:-auto}"
if [[ "$accel" == auto ]]; then
    if [[ -r /dev/kvm && -w /dev/kvm ]]; then accel=kvm; else accel=tcg; fi
fi
case "$accel" in kvm) cpu=host ;; tcg) cpu=max ;; *) fail "RATTLEOS_ACCEL must be auto, kvm, or tcg" ;; esac
echo "Booting offline conformance harness (64 MiB, no disk, no network, no Linux)."
rc=0
timeout --foreground 60s qemu-system-x86_64 -machine q35 -accel "$accel" -cpu "$cpu" -smp 1 -m 64M \
    -kernel "$image" -nic none -no-reboot -nographic \
    -device isa-debug-exit,iobase=0xf4,iosize=0x04 || rc=$?
case "$rc" in
    33) echo "[PASS] Milestone 13 bare-metal conformance; success port." ;;
    35) fail "Bare-metal harness reported failure." ;;
    124) fail "Bare-metal harness timed out." ;;
    *) fail "QEMU exited without the success port (status $rc)." ;;
esac
