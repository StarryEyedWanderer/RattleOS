#!/usr/bin/env python3
"""Milestone 20: restricted persistent disk with proof-checked recovery."""
import hashlib,json,os,stat,fcntl
import build as base
import trust_build as trust
K=base.K
STORE=K/"storage20"
require=trust.require
replace_once=trust.replace_once
LEAVES={
    "recover":(bytes.fromhex("8bcf8bd685ff750d85f6750333c0c3b802000000c385f67506b801000000c383ff01750b83fe017506b801000000c33bca76128bf12bf283fe017506b801000000c333c0c33bd1760d2bd183fa017506b802000000c333c0c3"),"acdad07d63767d4e8336b1cec9b54a008f90f0e4c13895a6bf0c4fe4212ccae1"),
    "slot_sector":(bytes.fromhex("8bcf8bd683ff20720333c0c383fe02720333c0c3c1e10183c10103ca488bc1c3"),"c1545952bb4f935bcf0fcec47cd0e94d1d214d7fa42f130e46a55c63aa4d2f1d"),
    "next_version":(bytes.fromhex("8bcf85ff750333c0c383f9ff750333c0c385f6750e85d2740333c0c38d7901488bc7c383fe01740333c0c385d2750333c0c383fa40760333c0c383c101488bc1c3"),"5c3bbd61754f018802f004d4add04553d79dedc6186cd83676ccfdc9a5f6d6d6"),
}
def compose(out):
    src=trust.compose(out).read_text()
    src=replace_once(src,"RattleOS 0.0.13 - Kernel trust foundation","RattleOS 0.0.14 - Persistent record store")
    src=replace_once(src,'#include "commands19.inc"','#include "storage20/guest.inc"\n#include "commands20.inc"')
    src=replace_once(src,'#include "parse19.inc"','#include "parse20.inc"')
    parse=replace_once((out/"parse19.inc").read_text(),'          "poweroff      Exit QEMU\\n"',
        '          "fsstat        Scan persistent record capacity\\n"\n'
        '          "fsget SLOT    Read a record (1..31)\\n"\n'
        '          "fsput SLOT TOKEN  Commit 1..64 printable nonspace bytes\\n"\n'
        '          "fsdel SLOT    Commit a tombstone\\n"\n'
        '          "fstest        Retest dedicated scratch record\\n"\n'
        '          "poweroff      Exit QEMU\\n"')
    (out/"parse20.inc").write_text(parse)
    cmd=replace_once((out/"commands19.inc").read_text(),"    if (!n) return;","    if (!n) return;\n    if(s20_shell(n,a))return;")
    (out/"commands20.inc").write_text(cmd)
    src=replace_once(src,"    trust19_stats();\n    irq18_stats();","    s20_boot();\n    trust19_stats();\n    irq18_stats();")
    p=out/"kernel20.c";p.write_text(src);return p

def link_and_test_build(out,elf_leaf,compose_fn=compose,extra_objects=()):
    for n,(code,sha) in LEAVES.items():base.check_hash(out/(n+".bin"),sha)
    base.run("as","--64",STORE/"leaves.S","-o","storage20-leaves.o",cwd=out)
    trust.link_and_test_build(out,elf_leaf,compose_fn=compose_fn,extra_objects=("storage20-leaves.o",*extra_objects))
    raw=(out/"kernel64.elf").read_bytes()
    for n,(code,sha) in LEAVES.items():elf_leaf(raw,"rattle_store_"+n,code)
    base.run("gcc",*base.NATIVE_FLAGS,*base.INCLUDES,f"-I{K}",STORE/"tests/native.c",base.TESTS/"start.S",
             "storage20-leaves.o","-o","storage20-test",cwd=out)
    print("[PASS] Three exact storage policy leaves in final kernel",flush=True)

def prepare_evidence(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf):
    trust.prepare_evidence(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf)
    src=STORE/"proof"
    prove(base.sandbox_command(bwrap,tools,repo,src,out),out,"storagecore","storage20")
    for n,before,after in (
        ("recover","if b == 0 { return 1; }","if b == 0 { return 2; }"),
        ("sector","if slot >= 32 { return 0; }","if slot >= 32 { return 65; }"),
        ("version","if current == 4294967295 { return 0; }","if current == 4294967295 { return 1; }")):
        negative_proof(repo,tools,bwrap,work,out,src,"storagecore","storage20-"+n,before,after)
    raw=(out/"storage20-linux").read_bytes()
    for n,(code,sha) in LEAVES.items():
        off=elf_leaf(raw,"storagecore::"+n,code)
        actual=raw[off:off+len(code)]
        require(hashlib.sha256(actual).hexdigest()==sha,"Storage20 policy code changed")
        (out/(n+".bin")).write_bytes(actual)
    print("[PASS] Fresh proved bounded recovery, sector mapping and generation advance",flush=True)


def write_contract(out):
    (out/"storage20-contract.json").write_text(json.dumps({
        "profile":"storage20-development-only","disk_bytes":1048576,"writable_sector_range":[1,64],
        "user_slots":31,"scratch_slot":0,"max_payload":64,"commit_writes":1,
        "policy_leaves_sha256":{n:s for n,(_,s) in LEAVES.items()},
        "assumptions":["old selected sector is unaffected by target write",
                       "flush success is durable; CRC detects damaged record, not malicious forgery",
                       "trusted bounded PIO, parser, C transaction adapter and device model"],
        "authorization":"development only; no user executable storage admission"},indent=2)+"\n")


def prepare(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf):
    prepare_evidence(repo,tools,bwrap,work,out,migration,prove,negative_proof,elf_leaf)
    link_and_test_build(out,elf_leaf)
    trust.audit.write_ledger(out,tools,migration)
    write_contract(out)

HEADER=b"RATTLEOS-RFS20-v1".ljust(512,b"\0")
SIZE=1024*1024

def open_disk(path):
    # Never attach a caller-supplied device or arbitrary image. The only
    # persistent disk is this lab-created file under the build directory.
    require(path.parent.resolve()==path.parent and not path.is_symlink(),"Unsafe lab disk path")
    require("," not in str(path),"Lab disk path contains a QEMU option separator")
    flags=os.O_RDWR|os.O_NOFOLLOW|os.O_CLOEXEC
    try:
        fd=os.open(path,flags|os.O_CREAT|os.O_EXCL,0o600)
        fresh=True
    except FileExistsError:
        fd=os.open(path,flags)
        fresh=False
    try:
        fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB)
        st=os.fstat(fd)
        require(stat.S_ISREG(st.st_mode) and st.st_nlink==1,"Not a dedicated regular disk file")
        if fresh:
            require(os.write(fd,HEADER)==len(HEADER),"Short disk header write")
            os.ftruncate(fd,SIZE);os.fsync(fd)
        require(os.fstat(fd).st_size==SIZE and os.pread(fd,512,0)==HEADER,"Unexpected lab disk size or header; refusing to overwrite")
        require(os.path.samestat(os.fstat(fd),path.stat(follow_symlinks=False)),"Lab disk identity changed")
        return fd
    except BaseException:
        os.close(fd);raise

def qemu(image):
    path=K/"build/storage20.img"
    fd=open_disk(path)
    try:
        print(f"Dedicated persistent RFS-20 disk: {path}",flush=True)
        # PIIX IDE legacy ports on the pc machine, no network; prior profiles
        # continue using q35 and no attached disk.
        base.qemu(image,machine="pc",extra_args=("-drive",f"file={path},format=raw,if=ide,index=0,cache=writethrough"))
    finally:
        os.close(fd)
