"""Check final Multiboot ELF contains the replayed package and raw deny fixture."""
import struct,sys,hashlib
from pathlib import Path
p=Path(sys.argv[1]);b=p.read_bytes()
h=struct.unpack_from('<16sHHIIIIIHHHHHH',b)
assert h[0][:6]==b'\x7fELF\x01\x01' and h[2]==3
sections=[struct.unpack_from('<IIIIIIIIII',b,h[6]+i*h[11]) for i in range(h[12])]
symbols={}
for sec in sections:
    if sec[1]!=2:continue
    stsec=sections[sec[6]];strings=b[stsec[4]:stsec[4]+stsec[5]]
    for i in range(sec[4],sec[4]+sec[5],sec[9]):
        name,val,size,info,other,index=struct.unpack_from('<IIIBBH',b,i)
        if index>=len(sections):continue
        end=strings.find(b'\0',name)
        symbols[strings[name:end].decode()]=(val,index)
for name,file in [('rpk','reference.rpk'),('raw_elf','hello.elf')]:
    lo,idx=symbols[name+'_start'];hi,j=symbols[name+'_end']
    assert idx==j and hi>=lo
    sec=sections[idx]
    assert sec[3]<=lo<=hi<=sec[3]+sec[5]
    actual=b[sec[4]+lo-sec[3]:sec[4]+hi-sec[3]]
    want=(p.parent/file).read_bytes()
    assert actual==want,name
    print('[PASS] Final image contains exact',file,hashlib.sha256(want).hexdigest())
assert "rattle_user_range" not in symbols and "elf_hello_start" not in symbols
assert symbols["__kernel_end"][0]<=0x200000
