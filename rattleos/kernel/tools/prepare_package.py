"""Bind the exact independently replayed RPK, and create a rehashed negative fixture.
No runtime offsets are accepted from a guest package: the allowlist fixes them.
"""
import hashlib,struct,json,sys
from pathlib import Path
P="c75c191ed4f72429ad49e3bb9c39d5c4b81ea92db7c28b6cf0bd667661dae046"
ELF="d2a6ae2a88bcf02997b0fb9a6918b0d1a6454a13e03c3d869becec046f653909"
def sha(b):return hashlib.sha256(b).hexdigest()
def check(ok,msg):
    if not ok:raise SystemExit(msg)
raw=Path(sys.argv[1]).read_bytes()
check(sha(raw)==P and len(raw)==344925,"Refusing an unknown package identity")
magic,m=struct.unpack_from("<8sI",raw)
check(magic==b"RATTLEP1","incorrect magic")
man=json.loads(raw[12:12+m])
base=12+m
off=base
for r in man["sections"]:
    if r["name"]=="executable":break
    off+=r["size"]
e=raw[off:]
check(sha(e)==ELF and len(e)==r["size"],"incorrect payload")
status=bytes.fromhex("483bf77606b807000000c34885d27506b801000000c3482bfe483bd77606b803000000c333c0c3")
after=bytes.fromhex("483bf77604488bc6c34885d27504488bc6c3482bfe483bd77604488bc6c34803f2488bc6c3")
check(e[0x3000:0x3000+len(status)]==status and e[0x3030:0x3030+len(after)]==after,"unknown leaf")
# Mutate an instruction in status, recompute executable digest in package manifest.
bad=bytearray(raw)
bad[off+0x3000]^=1
new=sha(bad[off:]).encode()
needle=ELF.encode()
pos=raw.index(needle,12,base)
check(raw[12:base].count(needle)==1,"unexpected duplicate digest")
bad[pos:pos+64]=new
check(sha(bad[off:])==new.decode(),"bad test fixture")
def cbytes(b):return "{"+",".join("0x%02x"%v for v in b)+"}"
Path(sys.argv[2]).write_text(f"""#ifndef PACKAGE_ID_H
#define PACKAGE_ID_H
#define RPK_SIZE {len(raw)}u
#define RPK_ID "{P}"
#define LEAF_STATUS_OFF {off+0x3000}u
#define LEAF_STATUS_LEN {len(status)}u
#define LEAF_AFTER_OFF {off+0x3030}u
#define LEAF_AFTER_LEN {len(after)}u
#define FORGE_DIGEST_OFF {pos}u
#define FORGE_BYTE_OFF {off+0x3000}u
static const uint8_t package_id[32]={cbytes(bytes.fromhex(P))};
static const uint8_t forged_digest[64]={cbytes(new)};
#endif
""")
print("[PASS] Exact RPK identity and both executable leaf slices bound.")
