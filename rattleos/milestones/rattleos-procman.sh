#!/usr/bin/env bash
# RattleOS 0.0.3: dynamic process management on the existing offline VM.
# No host root privileges, network, kernel changes or disk attachments.
set -euo pipefail
mode="${1:-}"
case "$mode" in ""|--build-only|--boot-only) ;; *) echo "Usage: bash $0 [--build-only|--boot-only]" >&2; exit 2 ;; esac
sandbox="${RATTLE_SANDBOX:-$HOME/src/rattle-sandbox}"
repo="${RATTLE_REPO:-$HOME/src/rattle}"
lab="${RATTLEOS_DIR:-$HOME/src/rattleos-lab}"
src="$sandbox/experiment/process-manager"
out="$sandbox/output/process-manager"
tools="$sandbox/rattle-x86_64-unknown-linux-musl"
bwrap_bin="${BWRAP:-bwrap}"
fail() { echo "ERROR: $*" >&2; exit 1; }
if [[ "$mode" != "--build-only" ]]; then
    command -v qemu-system-x86_64 >/dev/null || fail "Missing QEMU."
    [[ -r "$lab/vmlinuz" ]] || fail "Missing $lab/vmlinuz. Boot RattleOS 0.0.2 first."
fi
if [[ "$mode" != "--boot-only" ]]; then
    for cmd in gcc python3 "$bwrap_bin" nice; do
        command -v "$cmd" >/dev/null || fail "Missing $cmd."
    done
    [[ -x "$tools/rattle" ]] || fail "Missing Rattle compiler: $tools/rattle"
    [[ -d "$repo/rattle/build/call-table/src" ]] || fail "Missing Rattle call table."
    for f in "$sandbox/output/supervisor/logic.args" "$sandbox/output/supervisor/logic.hashes" "$lab/rattleos-supervisor.cpio.gz"; do
        [[ -r "$f" ]] || fail "Missing $f. Complete RattleOS 0.0.2 first."
    done
    mkdir -p "$src" "$out"
    cp "$sandbox/output/supervisor/logic.args" "$sandbox/output/supervisor/logic.hashes" "$out/"
    echo "Building RattleOS 0.0.3 process manager."
    cat > "$src/generate.py" <<'RATTLE_SOURCE'
# One source of data for the C lookup table and its verified Rattle checker.
from pathlib import Path
import sys
root=Path(sys.argv[1])
rows=[(min(32,64-u),min(32,u)) for u in range(65)]
head='''// RattleOS reservation accounting. Denial is 255; reservations range 0..64 MiB.
#[total]
fn reserve_limit(used: u8) -> u8
    ensures bound { result ≤ 32 }
    ensures exact { ((used ≤ 32) × (result ≡ 32)) ⊎ ((32 < used) × (used ≤ 64) × (used + result ≡ 64)) ⊎ ((64 < used) × (result ≡ 0)) }
{
    if used > 64 { return 0; }
    if used > 32 { return 64 - used; }
    32
}

#[total]
fn release_limit(used: u8) -> u8
    ensures bound { result ≤ 32 }
    ensures exact { ((used ≤ 32) × (result ≡ used)) ⊎ ((32 < used) × (used ≤ 64) × (result ≡ 32)) ⊎ ((64 < used) × (result ≡ 0)) }
{
    if used > 64 { return 0; }
    if used > 32 { return 32; }
    used
}

#[total]
fn transition(op: u8, used: u8, amount: u8) -> u8
    ensures bounded { (result ≡ 255) ⊎ (result ≤ 64) }
    ensures valid { (result ≡ 255) ⊎ ((used ≤ 64) × (0 < amount) × (amount ≤ 32)) }
    ensures delta { (result ≡ 255) ⊎ (((op ≡ 1) × (result ≡ used + amount)) ⊎ ((op ≡ 2) × (used ≡ result + amount))) }
    ensures admits { ((op ≡ 1) × (used ≤ 64) × (0 < amount) × (amount ≤ 32) × (used + amount ≤ 64)) → result ≡ used + amount }
    ensures releases { ((op ≡ 2) × (used ≤ 64) × (0 < amount) × (amount ≤ 32) × (amount ≤ used)) → used ≡ result + amount }
{
    if used > 64 { return 255; }
    if amount == 0 { return 255; }
    if amount > 32 { return 255; }
    if op == 1 {
        if amount > 64 - used { return 255; }
        return used + amount;
    }
    if op == 2 {
        if amount > used { return 255; }
        return used - amount;
    }
    255
}

fn row_ok(used: u8, add: u8, sub: u8) -> bool {
    reserve_limit(used) == add && release_limit(used) == sub
}

fn main() -> u8 {
'''
# Validate every table row against the universally proved functions.
source=head+''.join(f'    if !row_ok({u}, {a}, {r}) {{ return {u+1}; }}\n' for u,(a,r) in enumerate(rows))+'    0\n}\n'
(root/'main.rt').write_text(source)
(root/'policy_table.h').write_text('/* Exact same rows as the verified Rattle checker. */\nstatic const unsigned char limits_table[65][2] = {\n'+''.join(f'    {{ {a}, {r} }}, /* used={u} */\n' for u,(a,r) in enumerate(rows))+'};\n')
RATTLE_SOURCE
    cat > "$src/Lib.antt" <<'RATTLE_SOURCE'
from RattleGenerated.Prelude use ThisTarget
mod proofs ⦃this_target : ThisTarget⦄ where
use Rattle.proc_policy.crate.needs as needs

pub reserve_limit {𝓁} : needs.reserve_limit-needs {𝓁}
reserve_limit = record {
  returns-then-used-gt64-clause-bound = λ known. grind_qf;
  returns-then-used-gt64-clause-exact = λ known. grind_qf;
  overflow_sub-result = λ known. grind_qf;
  returns-then-used-gt32-clause-bound = λ known. grind_qf;
  returns-then-used-gt32-clause-exact = λ known. grind_qf;
  returns-clause-bound = λ known. grind_qf;
  returns-clause-exact = λ known. grind_qf;
}

pub release_limit {𝓁} : needs.release_limit-needs {𝓁}
release_limit = record {
  returns-then-used-gt64-clause-bound = λ known. grind_qf;
  returns-then-used-gt64-clause-exact = λ known. grind_qf;
  returns-then-used-gt32-clause-bound = λ known. grind_qf;
  returns-then-used-gt32-clause-exact = λ known. grind_qf;
  returns-clause-bound = λ known. grind_qf;
  returns-clause-exact = λ known. grind_qf;
}

pub transition {𝓁} : needs.transition-needs {𝓁}
transition = record {
  returns-then-used-gt64-clause-bounded = λ known. grind_qf;
  returns-then-used-gt64-clause-valid = λ known. grind_qf;
  returns-then-used-gt64-clause-delta = λ known. grind_qf;
  returns-then-used-gt64-clause-admits = λ known. λ allowed. grind_qf;
  returns-then-used-gt64-clause-releases = λ known. λ allowed. grind_qf;
  returns-then-amount-eq0-clause-bounded = λ known. grind_qf;
  returns-then-amount-eq0-clause-valid = λ known. grind_qf;
  returns-then-amount-eq0-clause-delta = λ known. grind_qf;
  returns-then-amount-eq0-clause-admits = λ known. λ allowed. grind_qf;
  returns-then-amount-eq0-clause-releases = λ known. λ allowed. grind_qf;
  returns-then-amount-gt32-clause-bounded = λ known. grind_qf;
  returns-then-amount-gt32-clause-valid = λ known. grind_qf;
  returns-then-amount-gt32-clause-delta = λ known. grind_qf;
  returns-then-amount-gt32-clause-admits = λ known. λ allowed. grind_qf;
  returns-then-amount-gt32-clause-releases = λ known. λ allowed. grind_qf;
  overflow_sub-used = λ known. grind_qf;
  returns-then-amount-used-clause-bounded = λ known. grind_qf;
  returns-then-amount-used-clause-valid = λ known. grind_qf;
  returns-then-amount-used-clause-delta = λ known. grind_qf;
  returns-then-amount-used-clause-admits = λ known. λ allowed. grind_qf;
  returns-then-amount-used-clause-releases = λ known. λ allowed. grind_qf;
  overflow_add-result = λ known. grind_qf;
  returns-then-op-eq1-clause-bounded = λ known. grind_qf;
  returns-then-op-eq1-clause-valid = λ known. grind_qf;
  returns-then-op-eq1-clause-delta = λ known. grind_qf;
  returns-then-op-eq1-clause-admits = λ known. λ allowed. grind_qf;
  returns-then-op-eq1-clause-releases = λ known. λ allowed. grind_qf;
  returns-then-amount-used-2-clause-bounded = λ known. grind_qf;
  returns-then-amount-used-2-clause-valid = λ known. grind_qf;
  returns-then-amount-used-2-clause-delta = λ known. grind_qf;
  returns-then-amount-used-2-clause-admits = λ known. λ allowed. grind_qf;
  returns-then-amount-used-2-clause-releases = λ known. λ allowed. grind_qf;
  overflow_sub-result = λ known. grind_qf;
  returns-then-op-eq2-clause-bounded = λ known. grind_qf;
  returns-then-op-eq2-clause-valid = λ known. grind_qf;
  returns-then-op-eq2-clause-delta = λ known. grind_qf;
  returns-then-op-eq2-clause-admits = λ known. λ allowed. grind_qf;
  returns-then-op-eq2-clause-releases = λ known. λ allowed. grind_qf;
  returns-clause-bounded = λ known. grind_qf;
  returns-clause-valid = λ known. grind_qf;
  returns-clause-delta = λ known. grind_qf;
  returns-clause-admits = λ known. λ allowed. grind_qf;
  returns-clause-releases = λ known. λ allowed. grind_qf;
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
static void reap(int blocking) {
    for (unsigned i=0;i<SLOTS;i++) if(jobs[i].pid>0) {
        int status=0;
        long pid=wait_child(jobs[i].pid,&status,blocking?0:1);
        if(pid==jobs[i].pid) release(i,status);
        else if(pid<0) fatal("wait4 failed");
    }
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
        "  wait                  wait for all running jobs to finish\n"
        "  exit                  stop all jobs and return to the OS shell\n");
}
static long line(char *buf,u64 cap) {
    unsigned n=0,too_long=0;
    for(;;) {
        char c; long r=call(0,0,(long)&c,1);
        if(r==-4) continue;
        if(r<=0) { if(r<0) return -1; if(n==0&&!too_long) return -1; break; }
        if(c=='\n') break;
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
        if(n==1&&eq(w[0],"wait")) { reap(1); list(); continue; }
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
    cat > "$src/hold.c" <<'RATTLE_SOURCE'
#include "sys.h"
// This built-in workload holds and touches one MiB, then sleeps for a bounded duration.
int main(long argc,char **argv) {
    if(argc!=2||call(107,0,0,0)<=0||call(108,0,0,0)<=0) return 125;
    long seconds=0;
    for(const char *p=argv[1];*p;p++) {
        if(*p<'0'||*p>'9'||seconds>120) return 2;
        seconds=seconds*10+*p-'0';
    }
    if(seconds<1||seconds>120) return 2;
    struct limits as;
    if(call(97,9,(long)&as,0)<0||as.soft!=as.hard||as.hard>32UL*1048576) return 5;
    long denied=sc(9,0,64UL*1048576,0,0x22,-1,0);
    if(denied!=-12) {
        if(denied>=0) call(11,denied,64UL*1048576,0);
        return 6;
    }
    long m=sc(9,0,1048576,3,0x22,-1,0);
    if(m<0&&m>=-4095) return 3;
    volatile unsigned char *data=(volatile unsigned char*)m;
    for(unsigned i=0;i<1048576;i+=4096) data[i]=1;
    struct { long sec,nsec; } time={seconds,0};
    long r;
    do { r=call(35,(long)&time,(long)&time,0); } while(r==-4);
    call(11,m,1048576,0);
    return r<0?4:0;
}
RATTLE_SOURCE
    cat > "$src/procman" <<'RATTLE_SOURCE'
#!/bin/busybox sh
# All paths are internal to the RAM-only guest.
if ! sha256sum -c /etc/rattle-procman.sha256; then
    echo "[FAIL] process manager integrity check"
    exit 1
fi
exec /rattle/procman-bin "$@"
RATTLE_SOURCE
    cat > "$src/init" <<'RATTLE_SOURCE'
#!/bin/busybox sh
export PATH=/bin
export PS1='rattleos# '
/bin/busybox mount -t proc proc /proc
/bin/busybox mount -t sysfs sysfs /sys
/bin/busybox mount -t devtmpfs devtmpfs /dev 2>/dev/null || :
/bin/busybox hostname rattleos 2>/dev/null || :
printf '\n====================================\n RattleOS 0.0.3 - Process manager\n RAM-only guest | offline\n====================================\n\n'
printf 'Kernel: '
/bin/busybox uname -r
/bin/procman --self-test || echo "[FAIL] process manager boot test"
printf '\nType procman to manage jobs, supervisor start for the old test, or poweroff -f.\n'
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
# Repack the locally generated 0.0.2 archive, keeping its device metadata.
import gzip, sys, stat, hashlib
from pathlib import Path

original, output, policy, manager, hold, wrapper, init = map(Path,sys.argv[1:])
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

for required in ('rattle/worker','rattle/policy','bin/supervisor','run','bin/busybox'):
    if required not in entries: raise ValueError(f"Expected RattleOS 0.0.2 image, missing {required}")
entries['init']=(stat.S_IFREG|0o755,init.read_bytes(),0,0)
entries['etc/issue']=(stat.S_IFREG|0o644,b'RattleOS 0.0.3 - Process manager\n',0,0)
new={'rattle/proc-policy':policy,'rattle/procman-bin':manager,
     'rattle/hold':hold,'bin/procman':wrapper}
manifest=[]
for name,path in new.items():
    b=path.read_bytes()
    entries[name]=(stat.S_IFREG|0o755,b,0,0)
    manifest.append(f'{hashlib.sha256(b).hexdigest()}  /{name}\n')
manifest.append(f'{hashlib.sha256(entries["rattle/worker"][1]).hexdigest()}  /rattle/worker\n')
entries['etc/rattle-procman.sha256']=(stat.S_IFREG|0o644,''.join(manifest).encode('ascii'),0,0)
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
    box() {
        nice -n 10 "$bwrap_bin" --unshare-all --die-with-parent --new-session --clearenv --cap-drop ALL \
            --ro-bind "$tools" /tool --ro-bind "$src" /probe --ro-bind "$repo" /src \
            --bind "$out" /out --proc /proc --dev /dev --tmpfs /tmp --setenv HOME /tmp --chdir /tmp -- "$@"
    }
    logic=()
    while IFS= read -r arg; do logic+=(--logic "$arg"); done < "$out/logic.args"
    rm -f "$out/proc-policy" "$out/policy.theorem" "$out/procman" "$out/hold"
    echo "Checking the reservation and release theorem (2 threads)..."
    time box /tool/rattle theorem --threads 2 --crate-name proc_policy --output /out/policy.theorem \
        --logic-hashes /out/logic.hashes "${logic[@]}" --antt Lib.antt=/probe/Lib.antt /probe/main.rt
    echo "Compiling verified reservation-table checker..."
    time box /tool/rattle verdict -O3 --threads 2 --crate-name proc_policy --output /out/proc-policy \
        --logic-hashes /out/logic.hashes "${logic[@]}" --table-space 1048576 --stack-size 1048576 /out/policy.theorem
    box /out/proc-policy || fail "Rattle table checker returned failure."
    echo "[PASS] Verified checker validated all 65 reservation states."
    echo "Building the Linux adapter and bounded hold workload (freestanding C)..."
    for f in procman hold; do
        gcc -O2 -march=x86-64-v3 -Wall -Wextra -Werror -nostdlib -static -no-pie \
            -ffreestanding -fno-stack-protector "$src/$f.c" "$src/start.S" -o "$out/$f"
    done
    python3 "$src/upgrade.py" "$lab/rattleos-supervisor.cpio.gz" "$lab/rattleos-procman.cpio.gz" \
        "$out/proc-policy" "$out/procman" "$out/hold" "$src/procman" "$src/init"
    echo "Existing 0.0.1 and 0.0.2 images preserved."
fi
[[ "$mode" == "--build-only" ]] && exit 0
[[ -r "$lab/rattleos-procman.cpio.gz" ]] || fail "Build the process manager first."
accel="${RATTLEOS_ACCEL:-auto}"
if [[ "$accel" == auto ]]; then
    if [[ -r /dev/kvm && -w /dev/kvm ]]; then accel=kvm; else accel=tcg; fi
fi
case "$accel" in kvm) cpu=host ;; tcg) cpu=max ;; *) fail "RATTLEOS_ACCEL must be auto, kvm, or tcg" ;; esac
echo "Booting RattleOS 0.0.3 (512 MiB, 1 vCPU, $accel, offline)."
echo "Shutdown: poweroff -f; emergency QEMU exit: Ctrl-a then x."
exec qemu-system-x86_64 -machine q35 -accel "$accel" -cpu "$cpu" -smp 1 -m 512M \
    -kernel "$lab/vmlinuz" -initrd "$lab/rattleos-procman.cpio.gz" \
    -append 'console=ttyS0,115200 rdinit=/init quiet loglevel=3' \
    -nic none -no-reboot -nographic
