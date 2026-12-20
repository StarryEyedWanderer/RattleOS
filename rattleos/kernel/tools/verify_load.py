# Compare loaded segments before and after ELF64 -> ELF32 conversion.
import struct,sys
from pathlib import Path

def read(path,bits):
    b=Path(path).read_bytes()
    assert b[:4]==b'\x7fELF' and b[4]==(2 if bits==64 else 1) and b[5]==1
    if bits==64:
        h=struct.unpack_from('<16sHHIQQQIHHHHHH',b)
        fmt='<IIQQQQQQ'
    else:
        h=struct.unpack_from('<16sHHIIIIIHHHHHH',b)
        fmt='<IIIIIIII'
    assert h[1]==2 and h[2]==(62 if bits==64 else 3)
    assert h[9]==struct.calcsize(fmt)
    loads=[]
    for i in range(h[10]):
        v=struct.unpack_from(fmt,b,h[5]+i*h[9])
        if bits==64: typ,flags,off,va,pa,filesz,memsz,align=v
        else: typ,off,va,pa,filesz,memsz,flags,align=v
        if typ!=1: continue
        assert va==pa and 0x100000<=pa and pa+memsz<=0x200000
        assert filesz<=memsz and off+filesz<=len(b)
        loads.append((pa,filesz,memsz,flags,b[off:off+filesz]))
    assert len(loads)==2
    assert any(flags&1 and pa<=h[4]<pa+filesz for pa,filesz,memsz,flags,_ in loads)
    return h[4],loads

assert read(sys.argv[1],64)==read(sys.argv[2],32), "Loaded segments changed during ELF conversion"
print("[PASS] Multiboot ELF32 preserves the exact linked segments and leaves the page pool untouched.")
