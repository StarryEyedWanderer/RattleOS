#!/usr/bin/env bash
# RattleOS 0.0.4: a dedicated persistent 1MiB raw virtual disk with RattleFS.
# Linux-backed experimental OS; never opens a physical host disk.
set -euo pipefail
mode="${1:-}"
case "$mode" in ""|--build-only|--boot-only) ;; *) echo "Usage: bash $0 [--build-only|--boot-only]" >&2; exit 2 ;; esac
sandbox="${RATTLE_SANDBOX:-$HOME/src/rattle-sandbox}"
repo="${RATTLE_REPO:-$HOME/src/rattle}"
lab="${RATTLEOS_DIR:-$HOME/src/rattleos-lab}"
src="$sandbox/experiment/filesystem"
out="$sandbox/output/filesystem"
tools="$sandbox/rattle-x86_64-unknown-linux-musl"
bwrap_bin="${BWRAP:-bwrap}"
disk="$lab/rattlefs.img"
fail() { echo "ERROR: $*" >&2; exit 1; }
[[ -r "$lab/vmlinuz" ]] || fail "Missing $lab/vmlinuz. Complete RattleOS 0.0.3 first."
if [[ "$mode" != "--build-only" ]]; then
    command -v qemu-system-x86_64 >/dev/null || fail "Missing QEMU."
    [[ "$disk" != *,* ]] || fail "QEMU disk path cannot contain a comma."
fi
if [[ "$mode" != "--boot-only" ]]; then
    for cmd in gcc python3 "$bwrap_bin" nice file awk; do
        command -v "$cmd" >/dev/null || fail "Missing $cmd."
    done
    [[ -x "$tools/rattle" ]] || fail "Missing Rattle compiler: $tools/rattle"
    [[ -d "$repo/rattle/build/call-table/src" ]] || fail "Missing Rattle call table."
    for f in "$sandbox/output/process-manager/logic.args" "$sandbox/output/process-manager/logic.hashes" "$lab/rattleos-procman.cpio.gz"; do
        [[ -r "$f" ]] || fail "Missing $f. Complete RattleOS 0.0.3 first."
    done
    mkdir -p "$src" "$out"
    cp "$sandbox/output/process-manager/logic.args" "$sandbox/output/process-manager/logic.hashes" "$out/"
    echo "Building RattleOS 0.0.4 storage update."
    cat > "$src/generate.py" <<'RATTLE_SOURCE'
# The address table used by the C adapter and the verified checker share one source.
from pathlib import Path
import sys
root=Path(sys.argv[1])
rows=[(1+2*s,2+2*s) for s in range(32)]
head='''// One superblock, then 32 pairs of disjoint 4096-byte record pages.
#[total]
fn page(slot: u8, bank: u8) -> u8
    ensures bounded { (result ≡ 255) ⊎ ((0 < result) × (result ≤ 64)) }
    ensures exact { (result ≡ 255) ⊎ ((slot < 32) × (bank < 2) × (result ≡ 1 + 2 * slot + bank)) }
    ensures complete { ((slot < 32) × (bank < 2)) → result ≡ 1 + 2 * slot + bank }
{
    if slot >= 32 { return 255; }
    if bank >= 2 { return 255; }
    1 + 2 * slot + bank
}

#[total]
fn end_offset(block: u8) -> u32
    ensures exact { result ≡ 4096 * (block + 1) }
    ensures fits { result ≤ 1048576 }
{
    ((block as u32) + 1) * 4096
}

#[total]
fn payload_fits(name: u8, bytes: u16) -> bool
    ensures bounded { (result ≡ true) → ((0 < name) × (name ≤ 31) × (bytes ≤ 4000) × (64 + bytes ≤ 4096)) }
    ensures complete { ((0 < name) × (name ≤ 31) × (bytes ≤ 4000)) → result ≡ true }
{
    if name == 0 { return false; }
    if name > 31 { return false; }
    if bytes > 4000 { return false; }
    true
}

fn row(slot: u8, first: u8, second: u8) -> bool {
    page(slot, 0) == first && page(slot, 1) == second
}

fn main() -> u8 {
'''
source=head+''.join(f'    if !row({s}, {a}, {b}) {{ return {s+1}; }}\n' for s,(a,b) in enumerate(rows))+'    0\n}\n'
(root/'main.rt').write_text(source)
(root/'layout.h').write_text('/* Checked layout: block zero is the superblock. */\nstatic const unsigned char page_table[32][2] = {\n'+''.join(f'    {{ {a}, {b} }}, /* slot {s} */\n' for s,(a,b) in enumerate(rows))+'};\n')
RATTLE_SOURCE
    cat > "$src/Lib.antt" <<'RATTLE_SOURCE'
from RattleGenerated.Prelude use ThisTarget
mod proofs ⦃this_target : ThisTarget⦄ where
use Rattle.rfs_layout.crate.needs as needs

pub page {𝓁} : needs.page-needs {𝓁}
page = record {
  returns-then-slot-ge32-clause-bounded = λ known. grind_qf;
  returns-then-slot-ge32-clause-exact = λ known. grind_qf;
  returns-then-slot-ge32-clause-complete = λ known. λ allowed. grind_qf;
  returns-then-bank-ge2-clause-bounded = λ known. grind_qf;
  returns-then-bank-ge2-clause-exact = λ known. grind_qf;
  returns-then-bank-ge2-clause-complete = λ known. λ allowed. grind_qf;
  overflow_mul-result = λ known. grind_qf;
  overflow_add-result = λ known. grind_qf;
  overflow_add-result-2 = λ known. grind_qf;
  returns-clause-bounded = λ known. grind_qf;
  returns-clause-exact = λ known. grind_qf;
  returns-clause-complete = λ known. λ allowed. grind_qf;
}

pub end_offset {𝓁} : needs.end_offset-needs {𝓁}
end_offset = record {
  cast-result = λ known. grind_qf;
  overflow_add-result = λ known. grind_qf;
  overflow_mul-result = λ known. grind_qf;
  returns-clause-exact = λ known. grind_qf;
  returns-clause-fits = λ known. grind_qf;
}

pub payload_fits {𝓁} : needs.payload_fits-needs {𝓁}
payload_fits = record {
  returns-then-name-eq0-clause-bounded = λ known. λ allowed. grind_qf;
  returns-then-name-eq0-clause-complete = λ known. λ allowed. grind_qf;
  returns-then-name-gt31-clause-bounded = λ known. λ allowed. grind_qf;
  returns-then-name-gt31-clause-complete = λ known. λ allowed. grind_qf;
  returns-then-bytes-gt4000-clause-bounded = λ known. λ allowed. grind_qf;
  returns-then-bytes-gt4000-clause-complete = λ known. λ allowed. grind_qf;
  returns-clause-bounded = λ known. λ allowed. grind_qf;
  returns-clause-complete = λ known. λ allowed. grind_qf;
}
RATTLE_SOURCE
    cat > "$src/sys.h" <<'RATTLE_SOURCE'
// x86-64 Linux syscall interface, limited to the calls used by the lab.
typedef unsigned long u64;
static inline long sc(long n, long a, long b, long c, long d, long e, long f) {
    register long r10 __asm__("r10") = d;
    register long r8 __asm__("r8") = e;
    register long r9 __asm__("r9") = f;
    long result;
    __asm__ volatile("syscall" : "=a"(result)
        : "a"(n), "D"(a), "S"(b), "d"(c), "r"(r10), "r"(r8), "r"(r9)
        : "rcx", "r11", "memory");
    return result;
}
static inline long call(long n,long a,long b,long c) { return sc(n,a,b,c,0,0,0); }
static inline void say(const char *s) {
    u64 n=0; while(s[n]) ++n;
    call(1,1,(long)s,n);
}
struct limits { u64 soft, hard; };
static inline int eq(const char *a,const char *b) {
    while (*a && *a==*b) { ++a; ++b; }
    return *a==*b;
}
RATTLE_SOURCE
    cat > "$src/start.S" <<'RATTLE_SOURCE'
.text
.global _start
.type _start, @function
_start:
    xor %ebp, %ebp
    mov (%rsp), %rdi
    lea 8(%rsp), %rsi
    andq $-16, %rsp
    call main
    mov %eax, %edi
    mov $60, %eax
    syscall
    ud2
.section .note.GNU-stack,"",@progbits
RATTLE_SOURCE
    cat > "$src/policy_table.h" <<'RATTLE_SOURCE'
/* Exact same rows as the verified Rattle checker. */
static const unsigned char limits_table[65][2] = {
    { 32, 0 }, /* used=0 */
    { 32, 1 }, /* used=1 */
    { 32, 2 }, /* used=2 */
    { 32, 3 }, /* used=3 */
    { 32, 4 }, /* used=4 */
    { 32, 5 }, /* used=5 */
    { 32, 6 }, /* used=6 */
    { 32, 7 }, /* used=7 */
    { 32, 8 }, /* used=8 */
    { 32, 9 }, /* used=9 */
    { 32, 10 }, /* used=10 */
    { 32, 11 }, /* used=11 */
    { 32, 12 }, /* used=12 */
    { 32, 13 }, /* used=13 */
    { 32, 14 }, /* used=14 */
    { 32, 15 }, /* used=15 */
    { 32, 16 }, /* used=16 */
    { 32, 17 }, /* used=17 */
    { 32, 18 }, /* used=18 */
    { 32, 19 }, /* used=19 */
    { 32, 20 }, /* used=20 */
    { 32, 21 }, /* used=21 */
    { 32, 22 }, /* used=22 */
    { 32, 23 }, /* used=23 */
    { 32, 24 }, /* used=24 */
    { 32, 25 }, /* used=25 */
    { 32, 26 }, /* used=26 */
    { 32, 27 }, /* used=27 */
    { 32, 28 }, /* used=28 */
    { 32, 29 }, /* used=29 */
    { 32, 30 }, /* used=30 */
    { 32, 31 }, /* used=31 */
    { 32, 32 }, /* used=32 */
    { 31, 32 }, /* used=33 */
    { 30, 32 }, /* used=34 */
    { 29, 32 }, /* used=35 */
    { 28, 32 }, /* used=36 */
    { 27, 32 }, /* used=37 */
    { 26, 32 }, /* used=38 */
    { 25, 32 }, /* used=39 */
    { 24, 32 }, /* used=40 */
    { 23, 32 }, /* used=41 */
    { 22, 32 }, /* used=42 */
    { 21, 32 }, /* used=43 */
    { 20, 32 }, /* used=44 */
    { 19, 32 }, /* used=45 */
    { 18, 32 }, /* used=46 */
    { 17, 32 }, /* used=47 */
    { 16, 32 }, /* used=48 */
    { 15, 32 }, /* used=49 */
    { 14, 32 }, /* used=50 */
    { 13, 32 }, /* used=51 */
    { 12, 32 }, /* used=52 */
    { 11, 32 }, /* used=53 */
    { 10, 32 }, /* used=54 */
    { 9, 32 }, /* used=55 */
    { 8, 32 }, /* used=56 */
    { 7, 32 }, /* used=57 */
    { 6, 32 }, /* used=58 */
    { 5, 32 }, /* used=59 */
    { 4, 32 }, /* used=60 */
    { 3, 32 }, /* used=61 */
    { 2, 32 }, /* used=62 */
    { 1, 32 }, /* used=63 */
    { 0, 32 }, /* used=64 */
};
RATTLE_SOURCE
    cat > "$src/procman.c" <<'RATTLE_SOURCE'
// Linux adapter for the Rattle-checked reservation table. No libc, no arbitrary commands.
#include "sys.h"
#include "policy_table.h"
#define SLOTS 16
struct job { long pid; unsigned id, amount, kind; };
static struct job jobs[SLOTS];
static unsigned used, next_id=1;
static const char *const names[]={"hold","allocator"};
static char *const env[]={"PATH=/bin",0};
static void number(u64 v) {
    char b[32]; unsigned i=32;
    do { b[--i]='0'+v%10; v/=10; } while(v);
    call(1,1,(long)(b+i),32-i);
}
static void labelnum(const char *s,u64 v) { say(s); number(v); }
static __attribute__((noreturn)) void finish(int code) {
    call(60,code,0,0); __builtin_unreachable();
}
static int parse(const char *s,unsigned *n) {
    if (!s || !*s) return 0;
    unsigned v=0;
    while(*s) {
        if (*s<'0'||*s>'9'||v>100000000) return 0;
        v=v*10+(unsigned)(*s++-'0');
    }
    *n=v; return 1;
}
static unsigned transition(unsigned op,unsigned current,unsigned amount) {
    if (current>64||amount==0||amount>32||op<1||op>2) return 255;
    if (amount>limits_table[current][op-1]) return 255;
    return op==1 ? current+amount : current-amount;
}
// Exhaustively compare the adapter's finite u8 input domain with a separate direct formula.
// This is testing, not a theorem for the C compiler or Linux adapter.
static int check_adapter(void) {
    for(unsigned op=0;op<4;op++)
        for(unsigned current=0;current<256;current++)
            for(unsigned amount=0;amount<256;amount++) {
                unsigned want=255;
                if(current<=64&&amount>0&&amount<=32) {
                    if(op==1&&current+amount<=64) want=current+amount;
                    if(op==2&&amount<=current) want=current-amount;
                }
                if(transition(op,current,amount)!=want) return 0;
            }
    return 1;
}
static long wait_child(long pid,int *status,int options) {
    long r;
    do { r=sc(61,pid,(long)status,options,0,0,0); } while(r==-4);
    return r;
}
static void terminate_all(void) {
    for (unsigned i=0;i<SLOTS;i++) if (jobs[i].pid>0) call(62,jobs[i].pid,9,0);
    for (unsigned i=0;i<SLOTS;i++) if (jobs[i].pid>0) {
        int status=0; (void)wait_child(jobs[i].pid,&status,0);
        jobs[i].pid=0;
    }
}
static void fatal(const char *message) {
    say("[FAIL] "); say(message); say("\n");
    terminate_all(); finish(1);
}
static void invariant(void) {
    unsigned sum=0;
    for (unsigned i=0;i<SLOTS;i++) if(jobs[i].pid>0) sum+=jobs[i].amount;
    if (sum!=used||used>64) fatal("reservation invariant broken; stopping workers");
}
static void release(unsigned slot,int status) {
    struct job *j=&jobs[slot];
    unsigned after=transition(2,used,j->amount);
    if (after==255||after+j->amount!=used) fatal("release policy rejected a tracked job");
    labelnum("[EXIT] job=",j->id); labelnum(" pid=",j->pid);
    if ((status&127)==0) labelnum(" status=",(unsigned)status>>8);
    else labelnum(" signal=",status&127);
    labelnum(" release=",j->amount); say("MiB\n");
    j->pid=0; used=after; invariant();
}
static unsigned reap(int blocking) {
    unsigned count=0;
    for (unsigned i=0;i<SLOTS;i++) if(jobs[i].pid>0) {
        int status=0;
        long pid=wait_child(jobs[i].pid,&status,blocking?0:1);
        if(pid==jobs[i].pid) { release(i,status); count++; }
        else if(pid<0) fatal("wait4 failed");
    }
    return count;
}
static void list(void) {
    say("ID  PID  PROGRAM  RESERVATION(MiB)\n");
    for (unsigned i=0;i<SLOTS;i++) if(jobs[i].pid>0) {
        number(jobs[i].id); say("  "); number(jobs[i].pid); say("  ");
        say(names[jobs[i].kind]); say("  "); number(jobs[i].amount); say("\n");
    }
    labelnum("Reserved: ",used); labelnum(" / ",64); labelnum(" MiB; available: ",64-used); say(" MiB\n");
}
static int check_policy(void) {
    long pid=call(57,0,0,0);
    if(pid==0) {
        char *const argv[]={"/rattle/proc-policy",0};
        call(59,(long)argv[0],(long)argv,(long)env); finish(125);
    }
    if(pid<0) return 0;
    int st=0; return wait_child(pid,&st,0)==pid && st==0;
}
static __attribute__((noreturn)) void child(unsigned kind,unsigned amount,const char *seconds,long parent) {
    struct limits as={amount*1048576UL,amount*1048576UL}, stack={1048576,1048576};
    if (call(160,9,(long)&as,0)<0||call(160,3,(long)&stack,0)<0) finish(125);
    if (sc(157,38,1,0,0,0,0)<0) finish(125); // no_new_privs
    if (call(107,0,0,0)==0) {
        if(call(116,0,0,0)<0||call(106,65534,0,0)<0||call(105,65534,0,0)<0) finish(125);
    }
    if(call(107,0,0,0)<=0||call(108,0,0,0)<=0) finish(125);
    // Set after dropping privileges (setuid clears PDEATHSIG). Close the parent-death race.
    if(sc(157,1,9,0,0,0,0)<0||call(110,0,0,0)!=parent) finish(125);
    long fd=call(2,(long)"/dev/null",0,0);
    if(fd<0||call(33,fd,0,0)<0) finish(125);
    if(fd!=0) call(3,fd,0,0);
    if (kind==0) {
        char *const argv[]={"/rattle/hold",(char*)seconds,0};
        call(59,(long)argv[0],(long)argv,(long)env);
    } else {
        char *const argv[]={"/rattle/worker",0};
        call(59,(long)argv[0],(long)argv,(long)env);
    }
    finish(125);
}
// Return ID on success, zero on denial. Parent owns the table and only tracks its own children.
static unsigned launch(unsigned kind,unsigned amount,const char *seconds) {
    unsigned after=transition(1,used,amount);
    if(after==255) {
        labelnum("[DENY] request=",amount); say("MiB");
        labelnum(" available=",64-used); say("MiB (limit 32MiB per job)\n"); return 0;
    }
    if(after!=used+amount||after>64) fatal("invalid admission transition");
    unsigned slot=0;
    while(slot<SLOTS&&jobs[slot].pid>0) slot++;
    if(slot==SLOTS||next_id>1000000000) { say("[DENY] no process slots\n"); return 0; }
    long parent=call(39,0,0,0),pid=call(57,0,0,0);
    if(pid==0) child(kind,amount,seconds,parent);
    if(pid<0) { say("[DENY] fork failed; no reservation made\n"); return 0; }
    unsigned id=next_id++;
    jobs[slot]=(struct job){pid,id,amount,kind}; used=after;
    invariant();
    labelnum("[ADMIT] job=",id); labelnum(" pid=",pid);
    labelnum(" cap=",amount); labelnum("MiB reserved=",used); say("MiB\n");
    return id;
}
static int stop(unsigned id) {
    for(unsigned i=0;i<SLOTS;i++) if(jobs[i].pid>0&&jobs[i].id==id) {
        // We haven't reaped this child, so the kernel cannot reuse its PID.
        long r=call(62,jobs[i].pid,9,0);
        if(r<0&&r!=-3) fatal("kill failed");
        int status=0;
        if(wait_child(jobs[i].pid,&status,0)!=jobs[i].pid) fatal("stop wait failed");
        release(i,status); return 1;
    }
    say("No such running job.\n"); return 0;
}
static int self_test(void) {
    unsigned a=launch(0,32,"30"),b=launch(0,32,"30");
    if(!a||!b||used!=64||launch(0,1,"30")!=0||launch(0,33,"30")!=0) fatal("admission test");
    if(!stop(a)||used!=32) fatal("release test");
    unsigned c=launch(0,16,"30");
    if(!c||used!=48||!stop(b)||!stop(c)||used!=0) fatal("readmission test");
    unsigned h=launch(0,16,"1");
    if(!h) fatal("hold admission");
    unsigned hs=0; while(hs<SLOTS&&jobs[hs].id!=h) hs++;
    int hold_status=0;
    if(hs==SLOTS||wait_child(jobs[hs].pid,&hold_status,0)!=jobs[hs].pid||hold_status!=0) fatal("hold memory test");
    release(hs,hold_status);
    unsigned d=launch(1,16,"");
    if(!d) fatal("allocator admission");
    // Check this actual worker's expected exit and release, not just successful fork.
    unsigned slot=0; while(slot<SLOTS&&jobs[slot].id!=d) slot++;
    int st=0;
    if(slot==SLOTS||wait_child(jobs[slot].pid,&st,0)!=jobs[slot].pid||st!=(68<<8)) fatal("allocator checksum");
    release(slot,st);
    if(used!=0) fatal("final capacity");
    say("[PASS] live process admission, denial, stop, exit, and capacity reuse\n");
    return 0;
}
static void help(void) {
    say("Commands:\n"
        "  run hold MIB SECONDS   reserve memory; hold 1MiB for 1-120s\n"
        "  run allocator MIB     run the verified allocator benchmark\n"
        "  jobs                  show managed processes and reservations\n"
        "  stop ID               terminate a managed job; release its reservation\n"
        "  wait                  check jobs; continue accepting commands\n"
        "  exit                  stop all jobs and return to the OS shell\n");
}
static long line(char *buf,u64 cap) {
    unsigned n=0,too_long=0;
    for(;;) {
        struct { int fd; short events,revents; } pfd={0,1,0};
        long ready=call(7,(long)&pfd,1,250);
        if(ready==0||ready==-4) { if(reap(0)&&n==0) say("procman> "); continue; }
        if(ready<0) return -1;
        char c; long r=call(0,0,(long)&c,1);
        if(r==-4) continue;
        if(r<=0) { if(r<0) return -1; if(n==0&&!too_long) return -1; break; }
        if(c=='\n'||c=='\r') break;
        if(n+1<cap) buf[n++]=c; else too_long=1;
    }
    buf[n]=0;
    return too_long?-2:(long)n;
}
static unsigned split(char *s,char **words,unsigned cap) {
    unsigned n=0;
    while(*s) {
        while(*s==' '||*s=='\t'||*s=='\r') s++;
        if(!*s) break;
        if(n==cap) return cap+1;
        words[n++]=s;
        while(*s&&*s!=' '&&*s!='\t'&&*s!='\r') s++;
        if(*s) *s++=0;
    }
    return n;
}
int main(long argc,char **argv) {
    long lock=call(2,(long)"/run/procman.lock",2|64|0x80000,0600);
    if(lock<0||call(73,lock,6,0)<0) {
        say("Another process manager is running (or its lock is unavailable).\n"); return 1;
    }
    if(!check_policy()) fatal("Rattle table checker failed");
    say("[PASS] Rattle reservation table (65 states, both transitions)\n");
    if(!check_adapter()) fatal("C adapter exhaustive transition test");
    say("[PASS] exhaustive adapter check (262144 cases)\n");
    if(argc==2&&eq(argv[1],"--self-test")) return self_test();
    if(argc!=1) { say("Usage: procman [--self-test]\n"); return 2; }
    say("RattleOS process manager | 64MiB pool, 32MiB per job\n");
    help();
    for(;;) {
        reap(0); say("procman> ");
        char buf[160]; long got=line(buf,sizeof buf);
        if(got==-1) { say("\n"); break; }
        if(got==-2) { say("Input too long.\n"); continue; }
        reap(0);
        char *w[5]; unsigned n=split(buf,w,5);
        if(n==0) continue;
        if(n==1&&eq(w[0],"exit")) break;
        if(n==1&&eq(w[0],"jobs")) { list(); continue; }
        if(n==1&&eq(w[0],"help")) { help(); continue; }
        if(n==1&&eq(w[0],"wait")) { reap(0); list(); say("Jobs are reaped automatically; the prompt remains available.\n"); continue; }
        unsigned a=0,t=0;
        if(n==2&&eq(w[0],"stop")&&parse(w[1],&a)) { stop(a); continue; }
        if(n==4&&eq(w[0],"run")&&eq(w[1],"hold")&&parse(w[2],&a)&&parse(w[3],&t)&&t>=1&&t<=120) { launch(0,a,w[3]); continue; }
        if(n==3&&eq(w[0],"run")&&eq(w[1],"allocator")&&parse(w[2],&a)) { launch(1,a,""); continue; }
        say("Invalid command. Type help.\n");
    }
    for(unsigned i=0;i<SLOTS;i++) if(jobs[i].pid>0) stop(jobs[i].id);
    say("Process manager stopped.\n"); return 0;
}
RATTLE_SOURCE
    cat > "$src/rfs.c" <<'RATTLE_SOURCE'
// RattleFS v0: flat text-file store with two checksummed copies per slot.
// Linux raw block I/O adapter; not formally verified. Never formats a device.
#include "sys.h"
#include "layout.h"
#define PAGE 4096
#define CAP 1048576
#define SLOTS 32
#define MAXDATA 4000
#ifndef RFS_DEVICE
#define RFS_DEVICE "/dev/vda"
#endif
typedef unsigned char byte;
typedef unsigned int u32;
struct record { byte b[PAGE]; unsigned bank; };
static struct record records[SLOTS];
static byte a[PAGE], b[PAGE], next[PAGE];
static long disk;
static unsigned degraded;
static void number(u64 v) {
    char x[32];unsigned i=32;
    do{x[--i]='0'+v%10; v/=10;}while(v);
    call(1,1,(long)(x+i),32-i);
}
static void copy(byte *d,const byte *s,unsigned n) {for(unsigned i=0;i<n;i++)d[i]=s[i];}
static void zero(byte *d,unsigned n) {for(unsigned i=0;i<n;i++)d[i]=0;}
static int equal(const byte *a0,const byte *b0,unsigned n) {
    for(unsigned i=0;i<n;i++)if(a0[i]!=b0[i])return 0;
    return 1;
}
static unsigned length(const char *s,unsigned cap) {
    unsigned n=0;while(n<=cap&&s[n])n++;return n;
}
static u32 read32(const byte *p) {
    return (u32)p[0]|((u32)p[1]<<8)|((u32)p[2]<<16)|((u32)p[3]<<24);
}
static void write32(byte *p,u32 n) {for(unsigned i=0;i<4;i++)p[i]=(byte)(n>>(8*i));}
static u64 read64(const byte *p) {
    u64 n=0;for(unsigned i=0;i<8;i++)n|=(u64)p[i]<<(8*i);return n;
}
static void write64(byte *p,u64 n) {for(unsigned i=0;i<8;i++)p[i]=(byte)(n>>(8*i));}
static unsigned data_len(const byte *p) {return (unsigned)p[18]|((unsigned)p[19]<<8);}
static u32 checksum(const byte *p) {
    // FNV-1a: torn-write/accidental-corruption detection, not authentication.
    u32 h=2166136261u;
    for(unsigned i=0;i<PAGE;i++)h=(h^(i>=20&&i<24?0:p[i]))*16777619u;
    return h;
}
static int name_ok(const byte *name,unsigned n) {
    if(n==0||n>31)return 0;
    if((n==1&&name[0]=='.')||(n==2&&name[0]=='.'&&name[1]=='.'))return 0;
    for(unsigned i=0;i<n;i++){
        byte c=name[i];
        if(!((c>='a'&&c<='z')||(c>='A'&&c<='Z')||(c>='0'&&c<='9')||c=='.'||c=='_'||c=='-'))return 0;
    }
    return 1;
}
static int valid(const byte *p) {
    if(!equal(p,(const byte*)"RFSREC01",8)||read32(p+20)!=checksum(p))return 0;
    if(p[16]==0)return p[17]==0&&data_len(p)==0;
    if(p[16]!=1||read64(p+8)==0)return 0;
    return name_ok(p+24,p[17])&&data_len(p)<=MAXDATA;
}
static int super_ok(const byte *p) {
    return equal(p,(const byte*)"RATTLEFS",8)&&read32(p+8)==1&&read32(p+12)==PAGE
        &&read32(p+16)==SLOTS&&read32(p+20)==checksum(p)&&read32(p+24)==CAP;
}
static int transfer(long callno,byte *p,u64 pos,unsigned n) {
    while(n) {
        long r=sc(callno,disk,(long)p,n,pos,0,0);
        if(r==-4)continue;
        if(r<=0||(u64)r>n)return 0;
        p+=r;pos+=(u64)r;n-=(unsigned)r;
    }
    return 1;
}
static u64 offset(unsigned slot,unsigned bank) {
    return (u64)page_table[slot][bank]*PAGE;
}
static int layout_test(void) {
    unsigned used[65]={0};used[0]=1;
    for(unsigned i=0;i<SLOTS;i++)for(unsigned k=0;k<2;k++){
        unsigned p=page_table[i][k];
        if(p!=1+2*i+k||p==0||p>64||used[p]||offset(i,k)+PAGE>CAP)return 0;
        used[p]=1;
    }
    for(unsigned i=0;i<65;i++)if(!used[i])return 0;
    return 1;
}
static int verify_policy(void) {
    long pid=call(57,0,0,0);
    if(pid==0){
        char *const av[]={"/rattle/rfs-layout",0};char *const env[]={"PATH=/bin",0};
        call(59,(long)av[0],(long)av,(long)env);call(60,125,0,0);__builtin_unreachable();
    }
    if(pid<0)return 0;
    int st=0;long r;
    do{r=sc(61,pid,(long)&st,0,0,0,0);}while(r==-4);
    return r==pid&&st==0;
}
static int load(void) {
    if(call(8,disk,0,2)!=CAP||!transfer(17,a,0,PAGE)||!super_ok(a)){
        say("[FAIL] disk size or RattleFS superblock mismatch; no writes made\n");return 0;
    }
    degraded=0;
    for(unsigned i=0;i<SLOTS;i++){
        if(!transfer(17,a,offset(i,0),PAGE)||!transfer(17,b,offset(i,1),PAGE)){
            say("[FAIL] disk read error\n");return 0;
        }
        int av=valid(a),bv=valid(b);
        if(!av&&!bv){say("[FAIL] both copies invalid in slot ");number(i);say("\n");return 0;}
        if(!av||!bv)degraded++;
        if(av&&bv&&read64(a+8)==read64(b+8)&&!equal(a,b,PAGE)){
            say("[FAIL] conflicting copies with equal generation\n");return 0;
        }
        records[i].bank=(!av||(bv&&read64(b+8)>read64(a+8)))?1:0;
        copy(records[i].b,records[i].bank?b:a,PAGE);
        if(records[i].b[16])for(unsigned j=0;j<i;j++){
            byte *p=records[i].b,*q=records[j].b;
            if(q[16]&&p[17]==q[17]&&equal(p+24,q+24,p[17])){
                say("[FAIL] duplicate live filename\n");return 0;
            }
        }
    }
    return 1;
}
static int lookup(const char *name,unsigned n) {
    for(unsigned i=0;i<SLOTS;i++) {
        byte *p=records[i].b;
        if(p[16]&&p[17]==n&&equal(p+24,(const byte*)name,n))return (int)i;
    }
    return -1;
}
static int write_all(const byte *p,unsigned n) {
    while(n){long r=call(1,1,(long)p,n);if(r==-4)continue;if(r<=0)return 0;p+=r;n-=(unsigned)r;}
    return 1;
}
static int commit(unsigned slot,const char *name,unsigned n,const char *data,unsigned size,int live) {
    u64 gen=read64(records[slot].b+8);
    if(gen==~0UL){say("[FAIL] generation exhausted\n");return 1;}
    zero(next,PAGE);
    copy(next,(const byte*)"RFSREC01",8);write64(next+8,gen+1);
    next[16]=live?1:0;next[17]=(byte)n;next[18]=(byte)size;next[19]=(byte)(size>>8);
    if(n)copy(next+24,(const byte*)name,n);
    if(size)copy(next+64,(const byte*)data,size);
    write32(next+20,checksum(next));
    if(!valid(next)){say("[FAIL] refusing malformed record\n");return 1;}
    unsigned bank=1-records[slot].bank;
    // Write only the inactive copy, flush, and verify it. The previous valid copy remains.
    if(!transfer(18,next,offset(slot,bank),PAGE)||call(74,disk,0,0)<0||
       !transfer(17,a,offset(slot,bank),PAGE)||!valid(a)||!equal(a,next,PAGE)){
        say("[FAIL] commit status uncertain; run rfs check before another write\n");return 1;
    }
    say("[OK] ");say(live?"saved ":"removed ");if(live)say(name);else say("file");
    say(" (generation ");number(gen+1);say(")\n");return 0;
}
static void usage(void) {
    say("RattleFS: persistent flat text-file store\n"
        "  rfs ls                     list files\n"
        "  rfs put NAME 'TEXT'         create or replace (max 4000 bytes)\n"
        "  rfs cat NAME               display a file\n"
        "  rfs rm NAME                delete a file\n"
        "  rfs check                  check both banks and layout\n"
        "  rfs info                   capacity and recovery state\n");
}
int main(long argc,char **argv) {
    if(argc==1||(argc==2&&eq(argv[1],"help"))){usage();return 0;}
    int put=argc==4&&eq(argv[1],"put"),rm=argc==3&&eq(argv[1],"rm"),cat=argc==3&&eq(argv[1],"cat");
    int ls=argc==2&&eq(argv[1],"ls"),check=argc==2&&eq(argv[1],"check"),info=argc==2&&eq(argv[1],"info");
    if(!(put||rm||cat||ls||check||info)){usage();return 2;}
    if(!verify_policy()||!layout_test()){say("[FAIL] Rattle or adapter layout check\n");return 1;}
    long lock=call(2,(long)"/run/rfs.lock",2|64|0x80000,0600);
    if(lock<0||call(73,lock,6,0)<0){say("[FAIL] filesystem busy or lock unavailable\n");return 1;}
    disk=call(2,(long)RFS_DEVICE,(put||rm)?2:0,0);
    if(disk<0){say("[FAIL] RattleFS virtual disk unavailable: " RFS_DEVICE "\n");return 1;}
    if(!load())return 1;
    if(check||info||ls){
        unsigned count=0,total=0;
        for(unsigned i=0;i<SLOTS;i++)if(records[i].b[16]){
            byte *p=records[i].b;count++;total+=data_len(p);
            if(ls){write_all(p+24,p[17]);say("  ");number(data_len(p));say(" bytes\n");}
        }
        if(check)say("[PASS] Rattle layout checker; all slots have at least one valid copy, no duplicates\n");
        if(!ls||count==0){number(count);say(" / 32 file slots, ");number(total);say(" payload bytes stored\n");}
        if(!ls){say("Disk: 1048576 bytes; maximum file: 4000 bytes; degraded slots: ");number(degraded);say("\n");}
        if(degraded)say("[WARN] one copy invalid in at least one slot; latest valid copy selected\n");
        return 0;
    }
    unsigned n=length(argv[2],31);
    if(!name_ok((const byte*)argv[2],n)){say("[DENY] invalid filename (1-31 letters, digits, . _ -)\n");return 2;}
    int slot=lookup(argv[2],n);
    if(cat||rm){
        if(slot<0){say("File not found.\n");return 1;}
        if(rm)return commit((unsigned)slot,0,0,0,0,0);
        byte *p=records[slot].b;unsigned len=data_len(p);
        if(!write_all(p+64,len))return 1;
        if(!len||p[63+len]!='\n')say("\n");
        return 0;
    }
    unsigned size=length(argv[3],MAXDATA);
    if(size>MAXDATA){say("[DENY] maximum payload 4000 bytes\n");return 2;}
    if(slot<0)for(unsigned i=0;i<SLOTS;i++)if(!records[i].b[16]){slot=(int)i;break;}
    if(slot<0){say("[DENY] filesystem full (32 files)\n");return 1;}
    return commit((unsigned)slot,argv[2],n,argv[3],size,1);
}
RATTLE_SOURCE
    cat > "$src/mkimage.py" <<'RATTLE_SOURCE'
# Initialize a new, dedicated regular-file disk; never truncate an existing one.
from pathlib import Path
import os, struct, stat, sys
path=Path(sys.argv[1])
SIZE=1048576; PAGE=4096
def checksum(b):
    h=2166136261
    for i,v in enumerate(b):
        h=((h^(0 if 20<=i<24 else v))*16777619)&0xffffffff
    return h
def signed(b):
    struct.pack_into('<I',b,20,checksum(b))
    return b
if path.exists() or path.is_symlink():
    info=path.lstat()
    if not stat.S_ISREG(info.st_mode) or info.st_size!=SIZE:
        raise SystemExit("Refusing existing non-regular or wrong-sized image: "+str(path))
    with path.open('rb') as f: b=f.read(PAGE)
    if b[:8]!=b'RATTLEFS' or struct.unpack_from('<I',b,20)[0]!=checksum(b):
        raise SystemExit("Existing image has invalid superblock; refusing to overwrite it")
    print("Preserved existing persistent disk:",path)
else:
    image=bytearray(SIZE)
    sb=bytearray(PAGE);sb[:8]=b'RATTLEFS'
    struct.pack_into('<III',sb,8,1,PAGE,32);struct.pack_into('<I',sb,24,SIZE)
    image[:PAGE]=signed(sb)
    blank=bytearray(PAGE);blank[:8]=b'RFSREC01';signed(blank)
    for i in range(1,65):image[i*PAGE:(i+1)*PAGE]=blank
    fd=os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
    with os.fdopen(fd,'wb') as f:
        f.write(image);f.flush();os.fsync(f.fileno())
    print("Created 1 MiB persistent RattleFS disk:",path)
RATTLE_SOURCE
    cat > "$src/collect-modules.sh" <<'RATTLE_SOURCE'
#!/usr/bin/env bash
# Collect exactly the dependencies for the two virtio drivers; no host module loads.
set -euo pipefail
kver="$1"
dest="$2"
mkdir -p "$dest"
modprobe_bin="$(command -v modprobe || true)"
if [[ -z "$modprobe_bin" ]]; then
    for p in /usr/sbin/modprobe /sbin/modprobe; do
        if [[ -x "$p" ]]; then modprobe_bin="$p"; break; fi
    done
fi
[[ -n "$modprobe_bin" ]] || { echo "Cannot find modprobe (kmod)." >&2; exit 1; }
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
for name in virtio_pci virtio_blk; do
    "$modprobe_bin" --set-version "$kver" --show-depends "$name" >> "$tmp" ||
        { echo "Cannot locate $name dependencies for kernel $kver. Set RATTLEOS_KVER if needed." >&2; exit 1; }
done
: > "$dest/order"
declare -A seen
while read -r action path rest; do
    case "$action" in
        ''|builtin) continue ;;
        insmod)
            [[ -f "$path" ]] || { echo "Missing kernel module $path" >&2; exit 1; }
            name="${path##*/}"
            name="${name%.zst}"; name="${name%.xz}"; name="${name%.gz}"
            [[ "$name" == *.ko && "$name" =~ ^[A-Za-z0-9_.-]+$ ]] || { echo "Unexpected module filename: $name" >&2; exit 1; }
            [[ -z "${seen[$name]:-}" ]] || continue
            seen[$name]=1
            case "$path" in
                *.zst) zstd -q -d -c -- "$path" > "$dest/$name" ;;
                *.xz) xz -dc -- "$path" > "$dest/$name" ;;
                *.gz) gzip -dc -- "$path" > "$dest/$name" ;;
                *) cp -- "$path" "$dest/$name" ;;
            esac
            printf '%s\n' "$name" >> "$dest/order"
            ;;
        *) echo "Unexpected modprobe directive: $action $path $rest" >&2; exit 1 ;;
    esac
done < "$tmp"
echo "Virtio module files included: $(wc -l < "$dest/order")"
RATTLE_SOURCE
    cat > "$src/rfs" <<'RATTLE_SOURCE'
#!/bin/busybox sh
if ! /bin/busybox sha256sum -c /etc/rattle-rfs.sha256 >/dev/null; then
    echo "[FAIL] storage executable integrity check"
    exit 1
fi
exec /rattle/rfs-bin "$@"
RATTLE_SOURCE
    cat > "$src/init" <<'RATTLE_SOURCE'
#!/bin/busybox sh
export PATH=/bin
export PS1='rattleos# '
/bin/busybox mount -t proc proc /proc
/bin/busybox mount -t sysfs sysfs /sys
/bin/busybox mount -t devtmpfs devtmpfs /dev 2>/dev/null || :
/bin/busybox hostname rattleos 2>/dev/null || :
printf '\n====================================\n RattleOS 0.0.4 - Persistent storage\n Offline guest | dedicated virtual disk\n====================================\n\n'
printf 'Kernel: '
/bin/busybox uname -r
if [ ! -b /dev/vda ] && [ -f /rfs-modules/order ]; then
    while IFS= read -r name; do
        [ -z "$name" ] && continue
        /bin/busybox insmod "/rfs-modules/$name" || echo "[WARN] module could not load: $name"
    done < /rfs-modules/order
    for n in 1 2 3 4 5; do
        [ -b /dev/vda ] && break
        /bin/busybox sleep 1
    done
fi
if [ -b /dev/vda ]; then
    /bin/rfs check || echo "[FAIL] RattleFS storage check"
else
    echo "[FAIL] /dev/vda not available; no disk writes attempted"
fi
printf '\nType rfs help, procman (nonblocking wait), or poweroff -f.\n'
while :; do
    if /bin/busybox --list | /bin/busybox grep -qx setsid && /bin/busybox --list | /bin/busybox grep -qx cttyhack; then
        /bin/busybox setsid /bin/busybox cttyhack /bin/busybox sh -i
    else
        /bin/busybox sh -i
    fi
    printf '\nShell exited; restarting. Use poweroff -f to shut down.\n'
done
RATTLE_SOURCE
    cat > "$src/upgrade.py" <<'RATTLE_SOURCE'
# Repack the locally generated 0.0.3 archive, keeping its device metadata.
import gzip, sys, stat, hashlib
from pathlib import Path

original, output, policy, rfs, manager, wrapper, init, modules = map(Path,sys.argv[1:])
data=gzip.decompress(original.read_bytes())
pos=0
entries={}
while pos+110<=len(data):
    h=data[pos:pos+110]
    if h[:6]!=b'070701': raise ValueError("Expected newc archive")
    v=[int(h[6+i*8:14+i*8],16) for i in range(13)]
    name=data[pos+110:pos+110+v[11]-1].decode("ascii")
    pos=(pos+110+v[11]+3)&~3
    body=data[pos:pos+v[6]]
    pos=(pos+v[6]+3)&~3
    if name=='TRAILER!!!': break
    if name in entries or name.startswith('/') or '..' in name.split('/'):
        raise ValueError(f"Unexpected archive path: {name}")
    entries[name]=(v[1],body,v[9],v[10])
else:
    raise ValueError("Missing archive trailer")

for required in ('rattle/proc-policy','rattle/procman-bin','bin/procman','run','bin/busybox','rattle/worker','rattle/hold'):
    if required not in entries: raise ValueError(f"Expected RattleOS 0.0.3 image, missing {required}")
entries['init']=(stat.S_IFREG|0o755,init.read_bytes(),0,0)
entries['etc/issue']=(stat.S_IFREG|0o644,b'RattleOS 0.0.4 - Persistent storage\n',0,0)
new={'rattle/rfs-layout':policy,'rattle/rfs-bin':rfs,'rattle/procman-bin':manager,'bin/rfs':wrapper}
for name,path in new.items():
    entries[name]=(stat.S_IFREG|0o755,path.read_bytes(),0,0)
entries['rfs-modules']=(stat.S_IFDIR|0o755,b'',0,0)
order=(modules/'order').read_text().splitlines()
entries['rfs-modules/order']=(stat.S_IFREG|0o644,('\n'.join(order)+'\n').encode(),0,0)
for name in order:
    if not name.endswith('.ko') or '/' in name or '..' in name: raise ValueError("invalid module path")
    entries['rfs-modules/'+name]=(stat.S_IFREG|0o644,(modules/name).read_bytes(),0,0)
def manifest(paths):
    return ''.join(f'{hashlib.sha256(entries[n][1]).hexdigest()}  /{n}\n' for n in paths).encode('ascii')
entries['etc/rattle-procman.sha256']=(stat.S_IFREG|0o644,manifest(['rattle/proc-policy','rattle/procman-bin','rattle/hold','bin/procman','rattle/worker']),0,0)
entries['etc/rattle-rfs.sha256']=(stat.S_IFREG|0o644,manifest(['rattle/rfs-layout','rattle/rfs-bin','bin/rfs']),0,0)
# Keep parent dirs before their descendants. All members retain type/mode.
archive=bytearray()
def add(name,mode,body,rmajor,rminor,ino):
    n=name.encode("ascii")+b"\0"
    v=(ino,mode,0,0,2 if stat.S_ISDIR(mode) else 1,0,len(body),0,0,rmajor,rminor,len(n),0)
    archive.extend(b'070701'+b''.join(f'{i:08x}'.encode('ascii') for i in v)+n)
    archive.extend(b'\0'*(-len(archive)%4))
    archive.extend(body)
    archive.extend(b'\0'*(-len(archive)%4))
for i,(name,entry) in enumerate(sorted(entries.items(), key=lambda kv:(kv[0].count('/'),kv[0])),1):
    add(name,*entry,i)
add('TRAILER!!!',0,b'',0,0,len(entries)+1)
temp=output.with_suffix('.tmp')
with temp.open('wb') as f:
    with gzip.GzipFile(filename='',fileobj=f,mode='wb',mtime=0) as z: z.write(archive)
temp.replace(output)
print(f"Created {output} ({output.stat().st_size:,} bytes)")
print("SHA-256:",hashlib.sha256(output.read_bytes()).hexdigest())
RATTLE_SOURCE

    python3 "$src/generate.py" "$src"
    # Identify the exact previous guest kernel rather than assuming it matches
    # the running host following a distro upgrade.
    detected="$(file -b "$lab/vmlinuz" | awk '{for(i=1;i<NF;i++)if($i=="version"){print $(i+1);exit}}')"
    kver="${RATTLEOS_KVER:-${detected:-$(uname -r)}}"
    echo "Collecting boot modules for guest kernel $kver (no host module loads)..."
    bash "$src/collect-modules.sh" "$kver" "$out/modules"
    box() {
        nice -n 10 "$bwrap_bin" --unshare-all --die-with-parent --new-session --clearenv --cap-drop ALL \
            --ro-bind "$tools" /tool --ro-bind "$src" /probe --ro-bind "$repo" /src \
            --bind "$out" /out --proc /proc --dev /dev --tmpfs /tmp --setenv HOME /tmp --chdir /tmp -- "$@"
    }
    logic=()
    while IFS= read -r arg; do logic+=(--logic "$arg"); done < "$out/logic.args"
    rm -f "$out/rfs-layout" "$out/layout.theorem" "$out/rfs" "$out/procman"
    echo "Checking layout and payload-bound theorem (2 threads)..."
    time box /tool/rattle theorem --threads 2 --crate-name rfs_layout --output /out/layout.theorem \
        --logic-hashes /out/logic.hashes "${logic[@]}" --antt Lib.antt=/probe/Lib.antt /probe/main.rt
    echo "Compiling verified layout checker..."
    time box /tool/rattle verdict -O3 --threads 2 --crate-name rfs_layout --output /out/rfs-layout \
        --logic-hashes /out/logic.hashes "${logic[@]}" --table-space 1048576 --stack-size 1048576 /out/layout.theorem
    box /out/rfs-layout || fail "Rattle layout checker returned failure."
    echo "[PASS] Verified checker validated all 64 record pages."
    echo "Building the storage adapter and responsive procman (freestanding C)..."
    for f in rfs procman; do
        gcc -O2 -march=x86-64-v3 -Wall -Wextra -Werror -nostdlib -static -no-pie \
            -ffreestanding -fno-stack-protector "$src/$f.c" "$src/start.S" -o "$out/$f"
    done
    python3 "$src/upgrade.py" "$lab/rattleos-procman.cpio.gz" "$lab/rattleos-storage.cpio.gz" \
        "$out/rfs-layout" "$out/rfs" "$out/procman" "$src/rfs" "$src/init" "$out/modules"
    python3 "$src/mkimage.py" "$disk"
    echo "Prior boot images preserved. The RattleFS disk is separate."
fi
[[ "$mode" == "--build-only" ]] && exit 0
[[ -r "$lab/rattleos-storage.cpio.gz" ]] || fail "Build the storage update first."
[[ -f "$disk" && ! -L "$disk" && -r "$disk" && -w "$disk" ]] || fail "Expected a regular, writable RattleFS image, not a physical disk or symlink."
[[ $(stat -c %s "$disk") == 1048576 ]] || fail "Unexpected RattleFS image size."
accel="${RATTLEOS_ACCEL:-auto}"
if [[ "$accel" == auto ]]; then
    if [[ -r /dev/kvm && -w /dev/kvm ]]; then accel=kvm; else accel=tcg; fi
fi
case "$accel" in kvm) cpu=host ;; tcg) cpu=max ;; *) fail "RATTLEOS_ACCEL must be auto, kvm, or tcg" ;; esac
echo "Booting RattleOS 0.0.4 (512 MiB, 1 vCPU, $accel, offline)."
echo "Dedicated persistent disk: $disk"
echo "Shutdown: poweroff -f; QEMU emergency exit: Ctrl-a then x (avoid during disk writes)."
exec qemu-system-x86_64 -machine q35 -accel "$accel" -cpu "$cpu" -smp 1 -m 512M \
    -kernel "$lab/vmlinuz" -initrd "$lab/rattleos-storage.cpio.gz" \
    -append 'console=ttyS0,115200 rdinit=/init quiet loglevel=3' \
    -drive "if=none,id=rfs,file=$disk,format=raw,cache=writeback" \
    -device virtio-blk-pci,drive=rfs,serial=RATTLEFS \
    -nic none -no-reboot -nographic
