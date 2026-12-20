#!/usr/bin/env bash
# RattleOS milestone 10B: formal contract standard + conformance suite.
# No root, network, QEMU, or changes to the existing kernel or disk.
set -euo pipefail
sandbox="${RATTLE_SANDBOX:-$HOME/src/rattle-sandbox}"
repo="${RATTLE_REPO:-$HOME/src/rattle}"
lab="${RATTLEOS_DIR:-$HOME/src/rattleos-lab}"
src="$sandbox/experiment/contracts"
out="$sandbox/output/contracts"
tools="$sandbox/rattle-x86_64-unknown-linux-musl"
bwrap_bin="${BWRAP:-bwrap}"
fail() { echo "ERROR: $*" >&2; exit 1; }
for cmd in gcc python3 "$bwrap_bin" nice sha256sum; do
    command -v "$cmd" >/dev/null || fail "Missing $cmd."
done
[[ -x "$tools/rattle" && -x "$tools/antt" ]] || fail "Missing audited Rattle/AnTT toolchain."
[[ -d "$repo/antt/lib" && -d "$repo/rattle/build/call-table/src" ]] || fail "Missing Rattle source checkout."
printf '%s  %s\n' f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0 "$tools/rattle" | sha256sum -c - || fail "Rattle compiler differs from pinned build."
printf '%s  %s\n' d0c5009a2caf3a12c0257a93821281ee17e197efe77560d6b2658cbfbcccb6fe "$tools/antt" | sha256sum -c - || fail "AnTT checker differs from pinned build."
for name in logic.args logic.hashes; do
    [[ -r "$sandbox/output/kernel10/$name" ]] || fail "Complete milestone 10A first (missing $name)."
done
mkdir -p "$src/schema/src" "$src/negative-budget/src" "$src/negative-missing/src" "$out" "$lab/contracts"
cp "$sandbox/output/kernel10/logic.args" "$sandbox/output/kernel10/logic.hashes" "$out/"
(
    cd "$out"
    sha256sum -c - <<'PINNED_LOGIC'
491338c86cd94e6d0281df77dcde5a178142684b1954b6b163bc8a1470a5023c  logic.args
7687711a4d6877d1e9086934145c6e92cda9b10fcd5c7fcdbdb13c5b9ca1f985  logic.hashes
PINNED_LOGIC
) || fail "Logic manifests differ from the audited build."
echo "===================================="
echo " RattleOS - Milestone 10B"
echo " RCS-1 contract standard | conformance"
echo "===================================="
cat > "$src/main.rt" <<'RCS_SOURCE'
// RCS-1 reference contract: atomic, positive cumulative resource charge.
// Status: 0=success, 1=invalid-request, 3=resource-limit, 7=integrity.
// An invalid existing ledger must fail-stop; do not commit a new state.
#[inline(never)]
#[total]
pub fn charge_status(limit: u64, used: u64, units: u64) -> u32
    ensures codes { (result ≡ 0) ⊎ (result ≡ 1) ⊎ (result ≡ 3) ⊎ (result ≡ 7) }
    ensures integrity { (limit < used) → result ≡ 7 }
    ensures invalid { ((used ≤ limit) × (units ≡ 0)) → result ≡ 1 }
    ensures exhausted { ((used ≤ limit) × (0 < units) × (limit < used + units)) → result ≡ 3 }
    ensures success { ((used ≤ limit) × (0 < units) × (used + units ≤ limit)) → result ≡ 0 }
    ensures safe_success { (result ≡ 0) → (used ≤ limit) × (0 < units) × (used + units ≤ limit) }
{
    if used > limit { return 7; }
    if units == 0 { return 1; }
    if units > limit - used { return 3; }
    0
}

#[inline(never)]
#[total]
pub fn charge_after(limit: u64, used: u64, units: u64) -> u64
    ensures invariant { (used ≤ limit) → result ≤ limit }
    ensures commit { ((used ≤ limit) × (0 < units) × (used + units ≤ limit)) → result ≡ used + units }
    ensures integrity_unchanged { (limit < used) → result ≡ used }
    ensures invalid_unchanged { (units ≡ 0) → result ≡ used }
    ensures exhausted_unchanged { (limit < used + units) → result ≡ used }
    ensures no_other_change { (result ≡ used) ⊎ ((used < result) × (result ≡ used + units) × (result ≤ limit)) }
{
    if used > limit { return used; }
    if units == 0 { return used; }
    if units > limit - used { return used; }
    used + units
}

fn main() -> u8 {
    if charge_status(100,20,30)!=0 || charge_after(100,20,30)!=50 {return 1;}
    if charge_status(100,20,80)!=0 || charge_after(100,20,80)!=100 {return 2;}
    if charge_status(100,20,81)!=3 || charge_after(100,20,81)!=20 {return 3;}
    if charge_status(100,20,0)!=1 || charge_after(100,20,0)!=20 {return 4;}
    if charge_status(100,101,0)!=7 || charge_after(100,101,0)!=101 {return 5;}
    if charge_status(18446744073709551615,18446744073709551614,2)!=3 || charge_after(18446744073709551615,18446744073709551614,2)!=18446744073709551614 {return 6;}
    if charge_status(18446744073709551615,18446744073709551614,1)!=0 || charge_after(18446744073709551615,18446744073709551614,1)!=18446744073709551615 {return 7;}
    0
}
RCS_SOURCE
cat > "$src/Lib.antt" <<'RCS_SOURCE'
from RattleGenerated.Prelude use ThisTarget
mod proofs ⦃this_target : ThisTarget⦄ where
use Rattle.rcscore.crate.needs as needs

pub charge_status {𝓁} : needs.charge_status-needs {𝓁}
charge_status = record {
  returns-then-used-limit-clause-codes = λ known. grind_qf;
  returns-then-used-limit-clause-integrity = λ known. λ allowed. grind_qf;
  returns-then-used-limit-clause-invalid = λ known. λ allowed. grind_qf;
  returns-then-used-limit-clause-exhausted = λ known. λ allowed. grind_qf;
  returns-then-used-limit-clause-success = λ known. λ allowed. grind_qf;
  returns-then-used-limit-clause-safe_success = λ known. λ allowed. grind_qf;
  returns-then-units-eq0-clause-codes = λ known. grind_qf;
  returns-then-units-eq0-clause-integrity = λ known. λ allowed. grind_qf;
  returns-then-units-eq0-clause-invalid = λ known. λ allowed. grind_qf;
  returns-then-units-eq0-clause-exhausted = λ known. λ allowed. grind_qf;
  returns-then-units-eq0-clause-success = λ known. λ allowed. grind_qf;
  returns-then-units-eq0-clause-safe_success = λ known. λ allowed. grind_qf;
  overflow_sub-limit = λ known. grind_qf;
  returns-then-units-limit-clause-codes = λ known. grind_qf;
  returns-then-units-limit-clause-integrity = λ known. λ allowed. grind_qf;
  returns-then-units-limit-clause-invalid = λ known. λ allowed. grind_qf;
  returns-then-units-limit-clause-exhausted = λ known. λ allowed. grind_qf;
  returns-then-units-limit-clause-success = λ known. λ allowed. grind_qf;
  returns-then-units-limit-clause-safe_success = λ known. λ allowed. grind_qf;
  returns-clause-codes = λ known. grind_qf;
  returns-clause-integrity = λ known. λ allowed. grind_qf;
  returns-clause-invalid = λ known. λ allowed. grind_qf;
  returns-clause-exhausted = λ known. λ allowed. grind_qf;
  returns-clause-success = λ known. λ allowed. grind_qf;
  returns-clause-safe_success = λ known. λ allowed. grind_qf;
}

pub charge_after {𝓁} : needs.charge_after-needs {𝓁}
charge_after = record {
  returns-then-used-limit-clause-invariant = λ known. λ allowed. grind_qf;
  returns-then-used-limit-clause-commit = λ known. λ allowed. grind_qf;
  returns-then-used-limit-clause-integrity_unchanged = λ known. λ allowed. grind_qf;
  returns-then-used-limit-clause-invalid_unchanged = λ known. λ allowed. grind_qf;
  returns-then-used-limit-clause-exhausted_unchanged = λ known. λ allowed. grind_qf;
  returns-then-used-limit-clause-no_other_change = λ known. grind_qf;
  returns-then-units-eq0-clause-invariant = λ known. λ allowed. grind_qf;
  returns-then-units-eq0-clause-commit = λ known. λ allowed. grind_qf;
  returns-then-units-eq0-clause-integrity_unchanged = λ known. λ allowed. grind_qf;
  returns-then-units-eq0-clause-invalid_unchanged = λ known. λ allowed. grind_qf;
  returns-then-units-eq0-clause-exhausted_unchanged = λ known. λ allowed. grind_qf;
  returns-then-units-eq0-clause-no_other_change = λ known. grind_qf;
  overflow_sub-limit = λ known. grind_qf;
  returns-then-units-limit-clause-invariant = λ known. λ allowed. grind_qf;
  returns-then-units-limit-clause-commit = λ known. λ allowed. grind_qf;
  returns-then-units-limit-clause-integrity_unchanged = λ known. λ allowed. grind_qf;
  returns-then-units-limit-clause-invalid_unchanged = λ known. λ allowed. grind_qf;
  returns-then-units-limit-clause-exhausted_unchanged = λ known. λ allowed. grind_qf;
  returns-then-units-limit-clause-no_other_change = λ known. grind_qf;
  overflow_add-result = λ known. grind_qf;
  returns-clause-invariant = λ known. λ allowed. grind_qf;
  returns-clause-commit = λ known. λ allowed. grind_qf;
  returns-clause-integrity_unchanged = λ known. λ allowed. grind_qf;
  returns-clause-invalid_unchanged = λ known. λ allowed. grind_qf;
  returns-clause-exhausted_unchanged = λ known. λ allowed. grind_qf;
  returns-clause-no_other_change = λ known. grind_qf;
}
RCS_SOURCE
cat > "$src/bad.rt" <<'RCS_SOURCE'
// RCS-1 reference contract: atomic, positive cumulative resource charge.
// Status: 0=success, 1=invalid-request, 3=resource-limit, 7=integrity.
// An invalid existing ledger must fail-stop; do not commit a new state.
#[inline(never)]
#[total]
pub fn charge_status(limit: u64, used: u64, units: u64) -> u32
    ensures codes { (result ≡ 0) ⊎ (result ≡ 1) ⊎ (result ≡ 3) ⊎ (result ≡ 7) }
    ensures integrity { (limit < used) → result ≡ 7 }
    ensures invalid { ((used ≤ limit) × (units ≡ 0)) → result ≡ 1 }
    ensures exhausted { ((used ≤ limit) × (0 < units) × (limit < used + units)) → result ≡ 3 }
    ensures success { ((used ≤ limit) × (0 < units) × (used + units ≤ limit)) → result ≡ 0 }
    ensures safe_success { (result ≡ 0) → (used ≤ limit) × (0 < units) × (used + units ≤ limit) }
{
    if used > limit { return 7; }
    if units == 0 { return 1; }
    if units > limit - used { return 3; }
    3
}

#[inline(never)]
#[total]
pub fn charge_after(limit: u64, used: u64, units: u64) -> u64
    ensures invariant { (used ≤ limit) → result ≤ limit }
    ensures commit { ((used ≤ limit) × (0 < units) × (used + units ≤ limit)) → result ≡ used + units }
    ensures integrity_unchanged { (limit < used) → result ≡ used }
    ensures invalid_unchanged { (units ≡ 0) → result ≡ used }
    ensures exhausted_unchanged { (limit < used + units) → result ≡ used }
    ensures no_other_change { (result ≡ used) ⊎ ((used < result) × (result ≡ used + units) × (result ≤ limit)) }
{
    if used > limit { return used; }
    if units == 0 { return used; }
    if units > limit - used { return used; }
    used + units
}

fn main() -> u8 {
    if charge_status(100,20,30)!=0 || charge_after(100,20,30)!=50 {return 1;}
    if charge_status(100,20,80)!=0 || charge_after(100,20,80)!=100 {return 2;}
    if charge_status(100,20,81)!=3 || charge_after(100,20,81)!=20 {return 3;}
    if charge_status(100,20,0)!=1 || charge_after(100,20,0)!=20 {return 4;}
    if charge_status(100,101,0)!=7 || charge_after(100,101,0)!=101 {return 5;}
    if charge_status(18446744073709551615,18446744073709551614,2)!=3 || charge_after(18446744073709551615,18446744073709551614,2)!=18446744073709551614 {return 6;}
    if charge_status(18446744073709551615,18446744073709551614,1)!=0 || charge_after(18446744073709551615,18446744073709551614,1)!=18446744073709551615 {return 7;}
    0
}
RCS_SOURCE
cat > "$src/schema/antt-project.json" <<'RCS_SOURCE'
{"name":"RCS1","mounts":{"std":"/src/antt/lib"}}
RCS_SOURCE
cat > "$src/schema/src/Lib.antt" <<'RCS_SOURCE'
-- RattleOS Contract Standard 1: core proof obligation interface.
-- The OS supplies Model, not the executable author. In 10B Model is abstract.
-- Later the Model is instantiated with actual machine semantics and OS policy.
from std.Nat use ℕ, zero, suc, zero-le, le_refl, not-suc-le-zero, ◌≤◌
from std.Path use ◌≡◌, refl
from std.Bool use Bool, true, false

pub data FailureCode : Type 0 where
  invalid_request : FailureCode
  denied : FailureCode
  resource_limit : FailureCode
  external_io : FailureCode
  dependency_failed : FailureCode
  cancelled : FailureCode
  integrity_error : FailureCode
  deadline : FailureCode

pub data Outcome (Value : Type 0) : Type 0 where
  succeeded : Value → Outcome Value
  failed : FailureCode → Outcome Value

-- Cumulative quantities and high-water marks, not caller-supplied reports.
-- elapsed_ticks is measured only in the clock defined by the machine model.
pub record Resources : Type 0 where
  pub fuel : ℕ
  pub peak_pages : ℕ
  pub stack_bytes : ℕ
  pub durable_bytes : ℕ
  pub io_bytes : ℕ
  pub messages : ℕ
  pub elapsed_ticks : ℕ

abbrev pub Within : Resources → Resources → Type 0
Within actual cap =
    (actual.fuel ≤ cap.fuel)
    × (actual.peak_pages ≤ cap.peak_pages)
    × (actual.stack_bytes ≤ cap.stack_bytes)
    × (actual.durable_bytes ≤ cap.durable_bytes)
    × (actual.io_bytes ≤ cap.io_bytes)
    × (actual.messages ≤ cap.messages)
    × (actual.elapsed_ticks ≤ cap.elapsed_ticks)

-- State is at a modeled observable boundary, not arbitrary register contents.
pub record Contract (State Input Value Trace : Type 0) : Type 1 where
  pub invariant : State → Type 0
  pub precondition : State → Input → Type 0
  pub success : State → Input → State → Value → Type 0
  pub declared_failure : FailureCode → Type 0
  pub failure : State → Input → State → FailureCode → Type 0
  pub budget : Resources
  pub effects : State → Input → Trace → Type 0

-- Model is pinned by the OS and connects proofs to real instructions,
-- observable traces, grants, and accounting. Bad includes modeled stuck,
-- divergent, uncontrolled-fault and unauthorized execution paths.
pub record Model (State Input Value Trace : Type 0) : Type 1 where
  pub runs : State → Input → State → Outcome Value → Resources → Trace → Type 0
  pub prefix : State → Input → State → Resources → Trace → Type 0
  pub bad : State → Input → Type 0
  pub grant : Resources
  pub authorized : State → Input → Trace → Type 0

abbrev pub OutcomeOK : {S I V T : Type 0} → Contract S I V T → S → I → S → Outcome V → Type 0
OutcomeOK spec old input next (succeeded value) =
    spec.precondition old input × spec.success old input next value
OutcomeOK spec old input next (failed code) =
    spec.declared_failure code × spec.failure old input next code

-- Every field is required. No optional proof or author-defined default.
-- Terminal existence alone does NOT imply termination for all paths: that is
-- why no_bad and prefix obligations against the pinned Model are separate.
pub record Evidence (S I V T : Type 0) (spec : Contract S I V T) (model : Model S I V T) : Type 1 where
  pub budget_within_grant : Within spec.budget model.grant
  pub terminal_exists : (old : S) → (input : I) → spec.invariant old →
      (next : S) × (outcome : Outcome V) × (used : Resources) × (trace : T) × model.runs old input next outcome used trace
  pub no_bad : (old : S) → (input : I) → spec.invariant old → model.bad old input → ⊥
  pub terminal_sound : (old : S) → (input : I) → (next : S) → (outcome : Outcome V) → (used : Resources) → (trace : T) →
      spec.invariant old → model.runs old input next outcome used trace →
      spec.invariant next × OutcomeOK spec old input next outcome × Within used spec.budget × spec.effects old input trace × model.authorized old input trace
  pub invalid_input : (old : S) → (input : I) → (next : S) → (outcome : Outcome V) → (used : Resources) → (trace : T) →
      spec.invariant old → (spec.precondition old input → ⊥) → model.runs old input next outcome used trace →
      outcome ≡ failed invalid_request
  pub prefix_sound : (old : S) → (input : I) → (partial : S) → (used : Resources) → (trace : T) →
      spec.invariant old → model.prefix old input partial used trace →
      spec.invariant partial × Within used spec.budget × spec.effects old input trace × model.authorized old input trace

-- Consequences of evidence: these are not extra author promises.
pub prefix_budget : (S I V T : Type 0) → (spec : Contract S I V T) → (model : Model S I V T)
    → Evidence S I V T spec model
    → (old : S) → (input : I) → (partial : S) → (used : Resources) → (trace : T)
    → spec.invariant old → model.prefix old input partial used trace → Within used spec.budget
prefix_budget S I V T spec model evidence old input partial used trace valid ran =
    (evidence.prefix_sound old input partial used trace valid ran).1

pub terminal_policy : (S I V T : Type 0) → (spec : Contract S I V T) → (model : Model S I V T)
    → Evidence S I V T spec model → (old : S) → (input : I) → (next : S) → (result : Outcome V)
    → (used : Resources) → (trace : T) → spec.invariant old
    → model.runs old input next result used trace → model.authorized old input trace
terminal_policy S I V T spec model evidence old input next result used trace valid ran =
    (evidence.terminal_sound old input next result used trace valid ran).4

abbrev pub ZeroResources : Resources
ZeroResources = record {
    fuel = zero; peak_pages = zero; stack_bytes = zero;
    durable_bytes = zero; io_bytes = zero; messages = zero; elapsed_ticks = zero
}
abbrev pub OneFuel : Resources
OneFuel = record {
    fuel = suc zero; peak_pages = zero; stack_bytes = zero;
    durable_bytes = zero; io_bytes = zero; messages = zero; elapsed_ticks = zero
}
pub exact_one : Within OneFuel OneFuel
exact_one = (le_refl (suc zero), zero-le, zero-le, zero-le, zero-le, zero-le, zero-le)
pub no_fuel_from_zero : Within OneFuel ZeroResources → ⊥
no_fuel_from_zero proof = not-suc-le-zero proof.0

-- A small complete logical model demonstrates that all six evidence fields
-- can be populated. This model is not a proof about any machine executable.

pub data DemoRun : Bool → Outcome (Unit {0}) → Resources → Type 0 where
  accepts : DemoRun true (succeeded tt) OneFuel
  rejects : DemoRun false (failed invalid_request) OneFuel
pub data DemoPrefix : Resources → Type 0 where
  begin : DemoPrefix ZeroResources
  end : DemoPrefix OneFuel

abbrev pub DemoSpec : Contract (Unit {0}) Bool (Unit {0}) (Unit {0})
DemoSpec = record {
  invariant = λ _. Unit {0};
  precondition = λ _ i. i ≡ true;
  success = λ _ _ _ _. Unit {0};
  declared_failure = λ code. code ≡ invalid_request;
  failure = λ _ _ _ code. code ≡ invalid_request;
  budget = OneFuel;
  effects = λ _ _ _. Unit {0}
}
abbrev pub DemoModel : Model (Unit {0}) Bool (Unit {0}) (Unit {0})
DemoModel = record {
  runs = λ _ i _ outcome used _. DemoRun i outcome used;
  prefix = λ _ _ _ used _. DemoPrefix used;
  bad = λ _ _. ⊥;
  grant = OneFuel;
  authorized = λ _ _ _. Unit {0}
}
pub demo_exists : (i : Bool) → (next : Unit {0}) × (o : Outcome (Unit {0})) × (used : Resources) × (trace : Unit {0}) × DemoRun i o used
demo_exists true = (tt, succeeded tt, OneFuel, tt, accepts)
demo_exists false = (tt, failed invalid_request, OneFuel, tt, rejects)

pub demo_sound : (i : Bool) → (o : Outcome (Unit {0})) → (used : Resources) → DemoRun i o used →
    Unit {0} × OutcomeOK DemoSpec tt i tt o × Within used OneFuel × Unit {0} × Unit {0}
demo_sound _ _ _ accepts = (tt, (refl,tt), exact_one, tt, tt)
demo_sound _ _ _ rejects = (tt, (refl,refl), exact_one, tt, tt)

pub demo_invalid : (i : Bool) → (o : Outcome (Unit {0})) → (used : Resources) → (i ≡ true → ⊥) → DemoRun i o used → o ≡ failed invalid_request
demo_invalid _ _ _ bad accepts = absurd (bad refl)
demo_invalid _ _ _ bad rejects = refl

pub demo_prefix : (used : Resources) → DemoPrefix used → Within used OneFuel
demo_prefix _ begin = (zero-le,zero-le,zero-le,zero-le,zero-le,zero-le,zero-le)
demo_prefix _ end = exact_one

pub demo_evidence : Evidence (Unit {0}) Bool (Unit {0}) (Unit {0}) DemoSpec DemoModel
demo_evidence = record {
  budget_within_grant = exact_one;
  terminal_exists = λ old i valid. demo_exists i;
  no_bad = λ old i valid bad. bad;
  terminal_sound = λ old i next o used trace valid ran. demo_sound i o used ran;
  invalid_input = λ old i next o used trace valid bad ran. demo_invalid i o used bad ran;
  prefix_sound = λ old i partial used trace valid ran. (tt, demo_prefix used ran,tt,tt)
}
RCS_SOURCE
cat > "$src/negative-budget/antt-project.json" <<'RCS_SOURCE'
{"name":"NegativeBudget","mounts":{"RCS1":"/probe/schema","std":"/src/antt/lib"}}
RCS_SOURCE
cat > "$src/negative-budget/src/Lib.antt" <<'RCS_SOURCE'
-- Intentionally invalid: claim one unit of actual fuel fits zero granted fuel.
from RCS1 use Within, OneFuel, ZeroResources
from std.Nat use zero-le
pub impossible : Within OneFuel ZeroResources
impossible = (zero-le, zero-le, zero-le, zero-le, zero-le, zero-le, zero-le)
RCS_SOURCE
cat > "$src/negative-missing/antt-project.json" <<'RCS_SOURCE'
{"name":"NegativeMissing","mounts":{"RCS1":"/probe/schema","std":"/src/antt/lib"}}
RCS_SOURCE
cat > "$src/negative-missing/src/Lib.antt" <<'RCS_SOURCE'
-- Intentionally incomplete: an application cannot supply an empty evidence record.
from RCS1 use Contract, Model, Evidence
pub missing : (S I V T : Type 0) → (spec : Contract S I V T) → (model : Model S I V T) → Evidence S I V T spec model
missing S I V T spec model = record { }
RCS_SOURCE
cat > "$src/export_contracts.py" <<'RCS_SOURCE'
import hashlib, struct, sys
from pathlib import Path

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


APPROVED = {'charge_status': '483bf77606b807000000c34885d27506b801000000c3482bfe483bd77606b803000000c333c0c3', 'charge_after': '483bf77604488bc6c34885d27504488bc6c3482bfe483bd77604488bc6c34803f2488bc6c3'}
for name, expected in APPROVED.items():
    blob = symbol(sys.argv[1], "rcscore::"+name, 62, 64)
    if blob.hex() != expected:
        raise SystemExit("Unaudited code change: "+name)
    Path(sys.argv[2],name+".bin").write_bytes(blob)
    print("[PASS] Exact Rattle leaf:",name,len(blob),"bytes",hashlib.sha256(blob).hexdigest())
RCS_SOURCE
cat > "$src/native-leaves.S" <<'RCS_SOURCE'
.text
.global rattle_charge_status
.type rattle_charge_status,@function
rattle_charge_status:
.incbin "charge_status.bin"
.size rattle_charge_status,.-rattle_charge_status
.global rattle_charge_after
.type rattle_charge_after,@function
rattle_charge_after:
.incbin "charge_after.bin"
.size rattle_charge_after,.-rattle_charge_after
.section .note.GNU-stack,"",@progbits
RCS_SOURCE
cat > "$src/native-test.c" <<'RCS_SOURCE'
typedef unsigned long long u64;
typedef unsigned int u32;
extern u32 rattle_charge_status(u64 limit,u64 used,u64 amount);
extern u64 rattle_charge_after(u64 limit,u64 used,u64 amount);
static int test(u64 limit,u64 used,u64 amount) {
    __uint128_t sum=(__uint128_t)used+amount;
    u32 status=used>limit?7:amount==0?1:sum>limit?3:0;
    u64 after=status?used:(u64)sum;
    return rattle_charge_status(limit,used,amount)!=status ||
           rattle_charge_after(limit,used,amount)!=after;
}
static u64 rng=0xc68b2d9bc378fe35ULL;
static u64 next(void) {rng^=rng<<13;rng^=rng>>7;rng^=rng<<17;return rng;}
int main(void) {
    static const u64 edges[]={0,1,2,3,100,101,4095,4096,4097,4294967294ULL,
        4294967295ULL,4294967296ULL,1ULL<<63,~0ULL-2,~0ULL-1,~0ULL};
    for(unsigned i=0;i<16;i++) for(unsigned j=0;j<16;j++)
        for(unsigned k=0;k<16;k++) if(test(edges[i],edges[j],edges[k])) return 1;
    for(unsigned i=0;i<100000;i++) {
        u64 a=next(),b=next(),c=next();
        if(test(a,b,c))return 2;
        if(test(a&0xffff,b&0xffff,c&0xffff))return 3;
        b&=a;
        u64 remaining=a-b;
        if(test(a,b,remaining))return 4;
        if(test(a,b,remaining+1))return 5;
    }
    return 0;
}
RCS_SOURCE
cat > "$src/start.S" <<'RCS_SOURCE'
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
RCS_SOURCE
cat > "$src/RCS-1.md" <<'RCS_STANDARD'
# RattleOS Contract Standard 1 (RCS-1)
Version 0.1 — Milestone 10B, normative target

## 1. Scope and constitutional rule

Every executable component MUST have a machine-checkable contract and a proof
of compliance before it may execute in RCS-1 trusted mode. This includes the
kernel, boot code, system services, drivers, libraries, plug-ins, applications,
and generated machine code. Dependencies are subject to the same rule. Being
privileged, signed, installed by root, or part of a recovery image is not an
exemption. Unproved execution, including ordinary Linux-compatible binaries,
MUST NOT be available as a fallback in trusted mode.

An explicitly identified, minimal root of trust is unavoidable: hardware and
its assumptions, the initial proof-checking/boot mechanism, and the logical
foundation used to interpret proofs. Its size and assumptions MUST be published,
and its software implementation MUST itself be a verification target. No
unrestricted kernel or language runtime may be hidden in this root.

The current 0.0.7a kernel is a development environment, NOT an RCS-1 trusted
system. This standard establishes requirements, not a claim of present
whole-system verification.

## 2. Contract

A component MUST specify each externally invocable operation as a typed
transition over an explicitly defined state, input, result, and effect trace.
A service or kernel may run indefinitely, but each admitted bounded operation
or scheduling quantum MUST satisfy its own progress and resource contract.
In particular, a finite operation may not silently hang forever.

The contract contains:
- **Invariant:** legal initial and subsequent modeled states, including ownership.
- **Precondition:** valid inputs, required authority, and environmental assumptions.
- **Success:** a predicate connecting the initial state, input, final state, and result.
- **Declared failure:** the exact set of permissible failure categories.
- **Failure:** a predicate connecting the initial state, input, final state, and failure category. Specify what may already have changed, rollback or recovery duties, and permitted externally observable consequences.
- **Budget:** a maximum for each required resource, including transient use.
- **Effects:** permitted observable interactions with memory, devices, files,
  other components, and the outside world. Authority comes from OS-defined
  capabilities, not from the component's own assertion.

A successful outcome MUST establish the precondition and success predicate. An
invalid input in a valid starting state MUST return INVALID_REQUEST, with the
declared failure behavior. The precondition may not be used to avoid checking
arbitrary input at the entry boundary. Failure MUST be explicit and preserve
required invariants; an uncontrolled crash, trap, or infinite loop is not a
failure result. When integrity is already lost, fail-stop under a separately
specified recovery contract rather than pretending to restore an invariant.

The OS selects acceptable specifications. A tautological or irrelevant success
predicate does not establish useful functionality merely because it is provable.

## 3. Canonical outcomes

Success and failure are distinct tagged outcomes in the formal schema. The
following numeric values are the preliminary status-code encoding for leaf
interfaces, not a general application exit status ABI.

| Value | Meaning |
|---:|---|
| 0 | SUCCESS |
| 1 | INVALID_REQUEST |
| 2 | DENIED |
| 3 | RESOURCE_LIMIT |
| 4 | EXTERNAL_IO |
| 5 | DEPENDENCY_FAILED |
| 6 | CANCELLED |
| 7 | INTEGRITY_ERROR |
| 8 | DEADLINE |

A program declares only failures that its implementation and model allow.
Asynchronous faults, clock expiry, and cancellation need explicit semantics,
including how the OS stops a component and safely releases its reservations.
Failure handlers and recovery operations are executable components too.

## 4. Resource accounting

Every field is a nonnegative integer. A zero budget means zero permission, not
unlimited. The actual use MUST be within the declared budget at every modeled
prefix, and that budget MUST be within the OS grant.

| Field | Unit and meaning |
|---|---|
| fuel | Cumulative model-defined abstract steps; not a promise of wall time |
| peak_pages | High-water mark of resident/reserved 4 KiB pages, including accounted mappings |
| stack_bytes | High-water mark of stack bytes |
| durable_bytes | High-water mark of charged persistent storage occupancy/reservations |
| io_bytes | Cumulative transferred bytes |
| messages | Cumulative delivered/attempted messages as defined in the pinned model |
| elapsed_ticks | Cumulative elapsed ticks of the named model clock |

The model defines precisely what each counter charges, its starting baseline,
ownership, sharing, and transfer rules. Charge or reserve before use; no
overflow, wraparound, double allocation, or double counting of released
resources. Refund and replenishment require explicitly authorized transitions.
Budgets for concurrent operations compose within the parent grant. Fuel and
elapsed time are independent: a real-minute guarantee requires a justified
hardware, scheduler, and clock model.

The resource reference leaf in 10B covers a positive cumulative charge on a
single 64-bit ledger. It checks remaining capacity before addition, denies
over-limit and zero requests without modifying the ledger, and flags an
already-invalid ledger for fail-stop. A concurrent caller will need synchronization
and a proof of atomic commit; two separate leaf calls are not a transaction.

## 5. Required proof obligations

The formal AnTT interface is parameterized by a Contract and the OS-supplied
Model. It requires an Evidence record with all six fields:

1. budget_within_grant — declared resources fit the authoritative grant.
2. terminal_exists — there is a terminal modeled execution from every valid
   starting state and every input.
3. no_bad — no modeled divergent, stuck, unauthorized, or uncontrolled-fault
   execution path is possible from those states.
4. terminal_sound — every modeled terminal execution satisfies its outcome,
   final invariant, resource budget, effect predicate, and OS authority.
5. invalid_input — failure to meet the precondition implies INVALID_REQUEST,
   not successful execution.
6. prefix_sound — every modeled observable execution prefix preserves the
   invariant, resource limits, permitted effects, and OS authority.

The Model MUST be chosen, versioned, and pinned by the OS, covering every
reachable executable path, including interrupts, concurrency and external
inputs as applicable. A component may not invent a model that omits unwanted
paths. Terminal existence alone is not a universal termination proof.
A logical proof about an abstract model is not a proof about machine code
until a refinement/correspondence theorem establishes that connection.

## 6. Proof-carrying executable requirement

A future RCS package MUST bind the precise executable bytes, contract,
reference semantics/model, target architecture and ABI, dependency identities,
proof evidence, and relevant toolchain/logic identities. The admission checker
MUST verify the binding, evaluate the proof under the approved root of trust,
and validate grants and policy before mapping any pages executable. Dependencies
must be admitted as well. Hashes establish identity, not correctness; signatures
establish provenance, not correctness. Missing, stale, incomplete, or invalid
proofs and modified executables MUST be rejected. Any writable-to-executable
transition also requires admission.

No holes, admitted axioms outside the approved logical foundation, unchecked
native/foreign proof extensions, or bypass flag are allowed. Compiler correctness
or independently validated machine-code correspondence is required. Hardware
behavior, model limitations and any remaining native trust assumptions MUST
be recorded explicitly. Testing is complementary evidence, never a substitute.

## 7. 10B conformance deliverable and limits

10B provides the formal schema (Contract, Model, Evidence), a fully populated
small abstract Boolean-operation example and negative proof fixtures, plus a
separate, formally checked Rattle resource-accounting reference. The reference
is checked using the pinned Rattle compiler and logic set, and exact leaf
machine-code bytes are tested against an independent full-width arithmetic
oracle. These are separate proofs/tests: the executable is not yet an
instantiation of the full RCS-1 Evidence interface over actual OS instructions.
The Rattle verdict is a Linux-target verdict under the toolchain's assumptions,
with a 1 MiB stack and 1 MiB table-space reservation. The existing kernel,
hardware, boot chain and C/assembly test harness remain unverified.

Passing the 10B conformance suite demonstrates the standard and its reference
artifacts. It does not grant trusted status to the current OS.

Next:
- 11: proof-carrying executable package format, binding all required artifacts.
- 12: fail-closed admission gate; remove the unchecked execution path from
  the trusted-mode design.
- Subsequent milestones: machine semantics, freestanding compiler/runtime,
  verified boot, kernel subsystems, drivers and userspace, and whole-system
  composition. Only declare trusted mode complete when its root and all
  reachable executable paths satisfy these obligations.
RCS_STANDARD

box() {
    nice -n 10 "$bwrap_bin" --unshare-all --die-with-parent --new-session --clearenv --cap-drop ALL \
        --ro-bind "$tools" /tool --ro-bind "$src" /probe --ro-bind "$repo" /src \
        --bind "$out" /out --proc /proc --dev /dev --tmpfs /tmp --setenv HOME /tmp --chdir /tmp -- "$@"
}
logic=()
while IFS= read -r arg; do logic+=(--logic "$arg"); done < "$out/logic.args"
rm -f "$out/contracts.theorem" "$out/contracts-linux" "$out/bad.theorem" "$out/charge_status.bin" "$out/charge_after.bin" "$out/native-test" "$out/manifest.txt"
echo "Checking RCS-1 formal schema and complete abstract example..."
box /tool/antt check --no-cache /probe/schema/src 2>&1 | tee "$out/schema.log"
grep -Fq '23 declaration(s) admitted, 0 rejected, 0 with holes' "$out/schema.log" || fail "Formal schema not fully admitted."
echo "[PASS] 23 formal declarations; six mandatory proof fields instantiated in the abstract example."
for project in negative-budget negative-missing; do
    if box /tool/antt check --no-cache "/probe/$project/src" >"$out/$project.log" 2>&1; then
        fail "$project was incorrectly accepted"
    fi
    grep -Fq 'TypeMismatch' "$out/$project.log" || fail "$project did not fail on its intended proof."
    grep -Fq '1 rejected, 0 with holes' "$out/$project.log" || fail "$project did not reject exactly one declaration."
    case "$project" in
        negative-budget)
            grep -Fq 'OneFuel.fuel ≤ ZeroResources.fuel' "$out/$project.log" || fail "Unexpected negative-budget error."
            echo "[PASS] Rejected spending one unit from a zero budget."
            ;;
        negative-missing)
            grep -Fq 'missing field(s) of `Evidence`: budget_within_grant, terminal_exists, no_bad, terminal_sound, invalid_input, prefix_sound' "$out/$project.log" || fail "Unexpected missing-evidence error."
            echo "[PASS] Rejected incomplete proof evidence."
            ;;
    esac
done
echo "Checking resource-accounting reference theorem (2 threads)..."
time box /tool/rattle theorem --threads 2 --crate-name rcscore --output /out/contracts.theorem \
    --logic-hashes /out/logic.hashes "${logic[@]}" --antt Lib.antt=/probe/Lib.antt /probe/main.rt 2>&1 | tee "$out/theorem.log"
[[ -s "$out/contracts.theorem" ]] || fail "No theorem produced."
echo "[PASS] Full 64-bit resource charge: twelve ensures clauses plus totality."
echo "Compiling verified verdict with fuel=0..."
time box /tool/rattle verdict --fuel 0 --threads 2 --crate-name rcscore --output /out/contracts-linux \
    --logic-hashes /out/logic.hashes "${logic[@]}" --table-space 1048576 --stack-size 1048576 /out/contracts.theorem 2>&1 | tee "$out/verdict.log"
box /out/contracts-linux || fail "Verified reference smoke test failed."
echo "[PASS] Verified Linux-target reference executable."
echo "Trying a deliberately incorrect Rattle implementation..."
if box /tool/rattle theorem --threads 2 --crate-name rcscore --output /out/bad.theorem \
    --logic-hashes /out/logic.hashes "${logic[@]}" --antt Lib.antt=/probe/Lib.antt /probe/bad.rt >"$out/bad.log" 2>&1; then
    fail "Incorrect Rattle implementation was accepted."
fi
grep -Fq 'the goal does not follow' "$out/bad.log" || fail "Negative Rattle test did not fail on its proof."
grep -Fq 'returns-clause-success' "$out/bad.log" || fail "Unexpected negative Rattle failure."
echo "[PASS] Prover rejected an implementation that denies a valid resource charge."
python3 "$src/export_contracts.py" "$out/contracts-linux" "$out"
(
    cd "$out"
    gcc -c "$src/native-leaves.S" -o native-leaves.o
    gcc -O2 -Wall -Wextra -Werror -ffreestanding -fno-builtin -fno-stack-protector -fcf-protection=none \
        -nostdlib -static -no-pie -Wl,-z,noexecstack "$src/native-test.c" "$src/start.S" native-leaves.o -o native-test
)
box /out/native-test || fail "Native cross-check failed."
echo "[PASS] 404096 resource transitions cross-checked (808192 leaf calls)."
# Identity inventory only, NOT an admission certificate.
{
    echo "RCS-1 milestone 10B identity manifest (not an admission certificate)"
    echo "Compiler and checker:"
    sha256sum "$tools/rattle" "$tools/antt"
    echo "Sources, formal schema, and standard:"
    (cd "$src"; sha256sum RCS-1.md main.rt Lib.antt bad.rt schema/antt-project.json schema/src/Lib.antt negative-budget/antt-project.json negative-budget/src/Lib.antt negative-missing/antt-project.json negative-missing/src/Lib.antt export_contracts.py native-leaves.S native-test.c start.S)
    echo "Proof and verdict artifacts:"
    (cd "$out"; sha256sum logic.args logic.hashes contracts.theorem contracts-linux charge_status.bin charge_after.bin native-test)
} > "$out/manifest.txt"
cp "$src/RCS-1.md" "$lab/contracts/RCS-1.md"
cp "$src/schema/src/Lib.antt" "$lab/contracts/RCS-1.antt"
cp "$out/manifest.txt" "$lab/contracts/manifest.txt"
echo
echo "[PASS] Milestone 10B contract conformance suite."
echo "Standard: $lab/contracts/RCS-1.md"
echo "Formal schema: $lab/contracts/RCS-1.antt"
echo "Evidence and logs: $out"
echo "NOTE: The existing kernel is still a development lab; no system-wide admission enforcement yet."
