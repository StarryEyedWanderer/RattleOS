#!/usr/bin/env bash
# RattleOS milestone 14: exact-code RFX-P1 proof profile, development only.
# No host install, root permissions, kernel changes, disks, or network.
set -euo pipefail
mode="${1:-}"
case "$mode" in ""|--build-only|--boot-only) ;; *) echo "Usage: bash $0 [--build-only|--boot-only]" >&2; exit 2 ;; esac
sandbox="${RATTLE_SANDBOX:-$HOME/src/rattle-sandbox}"
repo="${RATTLE_REPO:-$HOME/src/rattle}"
lab="${RATTLEOS_DIR:-$HOME/src/rattleos-lab}"
tools="$sandbox/rattle-x86_64-unknown-linux-musl"
bwrap_bin="${BWRAP:-bwrap}"
image="$lab/rattleos-rfx-proof.elf"
fail() { echo "ERROR: $*" >&2; exit 1; }
if [[ "$mode" != --build-only ]]; then
    command -v qemu-system-x86_64 >/dev/null || fail "Missing QEMU."
    command -v timeout >/dev/null || fail "Missing timeout."
fi
if [[ "$mode" != --boot-only ]]; then
    for cmd in gcc as ld objcopy python3 sha256sum grep cmp "$bwrap_bin" nice; do
        command -v "$cmd" >/dev/null || fail "Missing $cmd."
    done
    [[ -d "$repo/antt/lib" ]] || fail "Missing Rattle/AnTT source repository."
    printf '%s  %s\n' d0c5009a2caf3a12c0257a93821281ee17e197efe77560d6b2658cbfbcccb6fe "$tools/antt" | sha256sum -c - || fail "Unapproved AnTT checker."
    old=""
    shopt -s nullglob
    for candidate in "$sandbox/output"/target13.*; do
        [[ -r "$candidate/evidence.sha256" && -r "$candidate/out/rfx/image.bin" ]] || continue
        if (cd "$candidate"; sha256sum -c --quiet evidence.sha256) >/dev/null 2>&1 &&
            printf '%s  %s\n' 7fa86b189c684ed1099cbc4e32f0d184d12589194c7892748fa02fed11e9bc6d "$candidate/out/rfx/image.bin" | sha256sum -c --quiet - &&
            printf '%s  %s\n' 3c5278d37f777e2e7a5e07c3d5115eb4984a8bb39be442377f0b8092b7f5e984 "$candidate/src/main.rt" | sha256sum -c --quiet - &&
            printf '%s  %s\n' de1631929e817c550ed6cc72be17627873dd2aed8d9c9f99959b23d94612f15a "$candidate/src/Lib.antt" | sha256sum -c --quiet -; then
            old="$candidate"
        fi
    done
    [[ -n "$old" ]] || fail "No intact milestone 13 RFX-1 build matching the fixed proof profile. Run rattleos-freestanding-backend.sh first."
    mkdir -p "$sandbox/output" "$lab"
    build="$(mktemp -d "$sandbox/output/machine14.XXXXXXXX")"
    src="$build/src"; out="$build/out"; mkdir -p "$src" "$out"
    cp "$old/out/rfx/image.bin" "$out/image.bin"
    cp "$old/evidence.sha256" "$out/milestone13-evidence.sha256"
    echo "===================================="
    echo " RattleOS - Milestone 14"
    echo " RFX-P1 exact-code machine proof lab"
    echo " Development only | strict gate unchanged"
    echo "===================================="
    echo "[PASS] Intact milestone 13 artifact and pinned source identity."
    cat > "$src/model-template.antt" <<'RFX14_SOURCE'
-- RFX-1 restricted x86-64 semantics, proof for one exact image.
from Prim.Native.Nat use ℕ, zero, suc, max, min, ◌+◌, ◌-◌, ◌*◌, ◌≤◌, ◌<◌, compare
from native.Compare use is_eq
from std.Bool use Bool, true, false, false≢true
from std.List use List, [], ◌∷◌
from std.Option use Option, some, none
from std.Path use ◌≡◌, refl, subst
from native.List use drop, length
from native.Decide use dec_le
from native.Nat use lt_of_not-le
abbrev pub bytes : List ℕ
@RFX_IMAGE@

pub data Op : Type 0 where
  reserve : Op
  guard_cmp : Op
  guard_jump : Op
  save_request : Op
  call_remaining : Op
  move_arg : Op
  load_request : Op
  call_lower : Op
  copy_temp : Op
  restore_temp : Op
  release : Op
  ret : Op
  cmp_lower : Op
  jump_lower : Op
  ret_a : Op
  ret_b : Op
  cmp_remaining : Op
  jump_remaining : Op
  zero_result : Op
  subtract : Op
  trap : Op
  ud2 : Op

abbrev pub encoding : Op → List ℕ
encoding reserve = 72 ∷ 131 ∷ 236 ∷ 8 ∷ []
encoding guard_cmp = 76 ∷ 57 ∷ 252 ∷ []
encoding guard_jump = 15 ∷ 140 ∷ 67 ∷ 0 ∷ 0 ∷ 0 ∷ []
encoding save_request = 72 ∷ 137 ∷ 20 ∷ 36 ∷ []
encoding call_remaining = 232 ∷ 42 ∷ 0 ∷ 0 ∷ 0 ∷ []
encoding move_arg = 72 ∷ 139 ∷ 248 ∷ []
encoding load_request = 72 ∷ 139 ∷ 52 ∷ 36 ∷ []
encoding call_lower = 232 ∷ 14 ∷ 0 ∷ 0 ∷ 0 ∷ []
encoding copy_temp = 76 ∷ 139 ∷ 208 ∷ []
encoding restore_temp = 73 ∷ 139 ∷ 194 ∷ []
encoding release = 72 ∷ 131 ∷ 196 ∷ 8 ∷ []
encoding ret = 195 ∷ []
encoding cmp_lower = 72 ∷ 59 ∷ 254 ∷ []
encoding jump_lower = 115 ∷ 4 ∷ []
encoding ret_a = 72 ∷ 139 ∷ 199 ∷ []
encoding ret_b = 72 ∷ 139 ∷ 198 ∷ []
encoding cmp_remaining = 72 ∷ 59 ∷ 247 ∷ []
encoding jump_remaining = 118 ∷ 3 ∷ []
encoding zero_result = 51 ∷ 192 ∷ []
encoding subtract = 72 ∷ 43 ∷ 254 ∷ []
encoding trap = 204 ∷ []
encoding ud2 = 15 ∷ 11 ∷ []

abbrev pub ifb : {A : Type 0} → Bool → A → A → A
ifb true x y = x
ifb false x y = y
abbrev pub prefix : List ℕ → List ℕ → Bool
prefix [] _ = true
prefix (_ ∷ _) [] = false
prefix (x ∷ xs) (y ∷ ys) = ifb (is_eq (compare x y)) (prefix xs ys) false

abbrev pub ops : List Op
ops = reserve ∷ guard_cmp ∷ guard_jump ∷ save_request ∷ call_remaining ∷ move_arg ∷ load_request ∷ call_lower ∷ copy_temp ∷ restore_temp ∷ release ∷ ret ∷ cmp_lower ∷ jump_lower ∷ ret_a ∷ ret_b ∷ cmp_remaining ∷ jump_remaining ∷ zero_result ∷ subtract ∷ trap ∷ ud2 ∷ []
abbrev pub decode : List Op → List ℕ → Option Op
decode [] _ = none
decode (i ∷ rest) b = ifb (prefix (encoding i) b) (some i) (decode rest b)
abbrev pub fetch : ℕ → Option Op
fetch pc = decode ops (drop pc bytes)

pub decode_0 : fetch 0 ≡ some reserve
decode_0 = refl
pub decode_4 : fetch 4 ≡ some guard_cmp
decode_4 = refl
pub decode_7 : fetch 7 ≡ some guard_jump
decode_7 = refl
pub decode_13 : fetch 13 ≡ some save_request
decode_13 = refl
pub decode_17 : fetch 17 ≡ some call_remaining
decode_17 = refl
pub decode_22 : fetch 22 ≡ some move_arg
decode_22 = refl
pub decode_25 : fetch 25 ≡ some load_request
decode_25 = refl
pub decode_29 : fetch 29 ≡ some call_lower
decode_29 = refl
pub decode_34 : fetch 34 ≡ some copy_temp
decode_34 = refl
pub decode_37 : fetch 37 ≡ some restore_temp
decode_37 = refl
pub decode_40 : fetch 40 ≡ some release
decode_40 = refl
pub decode_44 : fetch 44 ≡ some ret
decode_44 = refl
pub decode_48 : fetch 48 ≡ some cmp_lower
decode_48 = refl
pub decode_51 : fetch 51 ≡ some jump_lower
decode_51 = refl
pub decode_53 : fetch 53 ≡ some ret_a
decode_53 = refl
pub decode_56 : fetch 56 ≡ some ret
decode_56 = refl
pub decode_57 : fetch 57 ≡ some ret_b
decode_57 = refl
pub decode_60 : fetch 60 ≡ some ret
decode_60 = refl
pub decode_64 : fetch 64 ≡ some cmp_remaining
decode_64 = refl
pub decode_67 : fetch 67 ≡ some jump_remaining
decode_67 = refl
pub decode_69 : fetch 69 ≡ some zero_result
decode_69 = refl
pub decode_71 : fetch 71 ≡ some ret
decode_71 = refl
pub decode_72 : fetch 72 ≡ some subtract
decode_72 = refl
pub decode_75 : fetch 75 ≡ some ret_a
decode_75 = refl
pub decode_78 : fetch 78 ≡ some ret
decode_78 = refl
pub decode_80 : fetch 80 ≡ some trap
decode_80 = refl
pub decode_81 : fetch 81 ≡ some ud2
decode_81 = refl

-- Machine semantics: a typed view of the caller-owned stack, with relative return addresses.
pub data Cell : Type 0 where
  vacant : Cell
  word : ℕ → Cell
  address : ℕ → Cell
  caller : Cell

pub record State : Type 0 where
  pub pc : ℕ
  pub a : ℕ
  pub b : ℕ
  pub d : ℕ
  pub rax : ℕ
  pub temp : ℕ
  pub x : ℕ
  pub y : ℕ
  pub grant : ℕ
  pub peak : ℕ
  pub ticks : ℕ
  pub reads : ℕ
  pub writes : ℕ
  pub stack : List Cell

abbrev pub initial : ℕ → ℕ → ℕ → ℕ → ℕ → State
initial pc a b d grant = record { pc = pc; a = a; b = b; d = d; rax = 0; temp = 0; x = 0; y = 0; grant = grant; peak = 0; ticks = 0; reads = 0; writes = 0; stack = caller ∷ [] }
-- The initial caller return address is not charged to the callee.
abbrev pub depth : List Cell → ℕ
depth st = (length st - 1) * 8

pub data Action : Type 0 where
  more : State → Action
  choose : ℕ → ℕ → State → State → Action
  returned : State → Action
  trapped : State → Action
  invalid : Action

abbrev pub tick : State → State
tick s = record { pc = s.pc; a = s.a; b = s.b; d = s.d; rax = s.rax; temp = s.temp; x = s.x; y = s.y; grant = s.grant; peak = s.peak; ticks = s.ticks + 1; reads = s.reads; writes = s.writes; stack = s.stack }
abbrev pub go : State → ℕ → State
go s n = record { pc = n; a = s.a; b = s.b; d = s.d; rax = s.rax; temp = s.temp; x = s.x; y = s.y; grant = s.grant; peak = s.peak; ticks = s.ticks; reads = s.reads; writes = s.writes; stack = s.stack }
abbrev pub reserve_stack : State → List Cell → State
reserve_stack s st = record { pc = s.pc; a = s.a; b = s.b; d = s.d; rax = s.rax; temp = s.temp; x = s.x; y = s.y; grant = s.grant; peak = max s.peak (depth st); ticks = s.ticks; reads = s.reads; writes = s.writes; stack = st }
abbrev pub save : State → List Cell → Action
save s (vacant ∷ rest) = more (record { pc = s.pc + 4; a = s.a; b = s.b; d = s.d; rax = s.rax; temp = s.temp; x = s.x; y = s.y; grant = s.grant; peak = s.peak; ticks = s.ticks; reads = s.reads; writes = s.writes + 1; stack = word s.d ∷ rest })
save _ _ = invalid
abbrev pub load_request_word : State → List Cell → Action
load_request_word s (word v ∷ rest) = more (record { pc = s.pc + 4; a = s.a; b = v; d = s.d; rax = s.rax; temp = s.temp; x = s.x; y = s.y; grant = s.grant; peak = s.peak; ticks = s.ticks; reads = s.reads + 1; writes = s.writes; stack = s.stack })
load_request_word _ _ = invalid
abbrev pub call_at : State → ℕ → Action
call_at s disp = more (record { pc = s.pc + 5 + disp; a = s.a; b = s.b; d = s.d; rax = s.rax; temp = s.temp; x = s.x; y = s.y; grant = s.grant; peak = max s.peak (depth (address (s.pc + 5) ∷ s.stack)); ticks = s.ticks; reads = s.reads; writes = s.writes + 1; stack = address (s.pc + 5) ∷ s.stack })
abbrev pub release_stack : State → List Cell → Action
release_stack s (word _ ∷ rest) = more (record { pc = s.pc + 4; a = s.a; b = s.b; d = s.d; rax = s.rax; temp = s.temp; x = s.x; y = s.y; grant = s.grant; peak = s.peak; ticks = s.ticks; reads = s.reads; writes = s.writes; stack = rest })
release_stack _ _ = invalid
abbrev pub return_from : State → List Cell → Action
return_from s (address target ∷ rest) = more (record { pc = target; a = s.a; b = s.b; d = s.d; rax = s.rax; temp = s.temp; x = s.x; y = s.y; grant = s.grant; peak = s.peak; ticks = s.ticks; reads = s.reads + 1; writes = s.writes; stack = rest })
return_from s (caller ∷ []) = returned (record { pc = 256; a = s.a; b = s.b; d = s.d; rax = s.rax; temp = s.temp; x = s.x; y = s.y; grant = s.grant; peak = s.peak; ticks = s.ticks; reads = s.reads + 1; writes = s.writes; stack = [] })
return_from _ _ = invalid

abbrev pub execute : Op → State → Action
execute reserve s = more (go (reserve_stack s (vacant ∷ s.stack)) (s.pc + 4))
-- CMP RSP,R15; on low canonical stacks JL is equivalent to grant < 8.
execute guard_cmp s = more (record { pc = s.pc + 3; a = s.a; b = s.b; d = s.d; rax = s.rax; temp = s.temp; x = s.grant; y = 7; grant = s.grant; peak = s.peak; ticks = s.ticks; reads = s.reads; writes = s.writes; stack = s.stack })
execute guard_jump s = choose s.x s.y (go s (s.pc + 6 + 67)) (go s (s.pc + 6))
execute save_request s = save s s.stack
execute call_remaining s = call_at s 42
execute move_arg s = more (record { pc = s.pc + 3; a = s.rax; b = s.b; d = s.d; rax = s.rax; temp = s.temp; x = s.x; y = s.y; grant = s.grant; peak = s.peak; ticks = s.ticks; reads = s.reads; writes = s.writes; stack = s.stack })
execute load_request s = load_request_word s s.stack
execute call_lower s = call_at s 14
execute copy_temp s = more (record { pc = s.pc + 3; a = s.a; b = s.b; d = s.d; rax = s.rax; temp = s.rax; x = s.x; y = s.y; grant = s.grant; peak = s.peak; ticks = s.ticks; reads = s.reads; writes = s.writes; stack = s.stack })
execute restore_temp s = more (record { pc = s.pc + 3; a = s.a; b = s.b; d = s.d; rax = s.temp; temp = s.temp; x = s.x; y = s.y; grant = s.grant; peak = s.peak; ticks = s.ticks; reads = s.reads; writes = s.writes; stack = s.stack })
execute release s = release_stack s s.stack
execute ret s = return_from s s.stack
execute cmp_lower s = more (record { pc = s.pc + 3; a = s.a; b = s.b; d = s.d; rax = s.rax; temp = s.temp; x = s.b; y = s.a; grant = s.grant; peak = s.peak; ticks = s.ticks; reads = s.reads; writes = s.writes; stack = s.stack })
execute jump_lower s = choose s.x s.y (go s (s.pc + 2 + 4)) (go s (s.pc + 2))
execute ret_a s = more (record { pc = s.pc + 3; a = s.a; b = s.b; d = s.d; rax = s.a; temp = s.temp; x = s.x; y = s.y; grant = s.grant; peak = s.peak; ticks = s.ticks; reads = s.reads; writes = s.writes; stack = s.stack })
execute ret_b s = more (record { pc = s.pc + 3; a = s.a; b = s.b; d = s.d; rax = s.b; temp = s.temp; x = s.x; y = s.y; grant = s.grant; peak = s.peak; ticks = s.ticks; reads = s.reads; writes = s.writes; stack = s.stack })
execute cmp_remaining s = more (record { pc = s.pc + 3; a = s.a; b = s.b; d = s.d; rax = s.rax; temp = s.temp; x = s.b; y = s.a; grant = s.grant; peak = s.peak; ticks = s.ticks; reads = s.reads; writes = s.writes; stack = s.stack })
execute jump_remaining s = choose s.x s.y (go s (s.pc + 2 + 3)) (go s (s.pc + 2))
execute zero_result s = more (record { pc = s.pc + 2; a = s.a; b = s.b; d = s.d; rax = 0; temp = s.temp; x = s.x; y = s.y; grant = s.grant; peak = s.peak; ticks = s.ticks; reads = s.reads; writes = s.writes; stack = s.stack })
execute subtract s = more (record { pc = s.pc + 3; a = s.a - s.b; b = s.b; d = s.d; rax = s.rax; temp = s.temp; x = s.x; y = s.y; grant = s.grant; peak = s.peak; ticks = s.ticks; reads = s.reads; writes = s.writes; stack = s.stack })
execute trap s = trapped s
execute ud2 s = trapped s

abbrev pub step : State → Action
step s = elim (fetch s.pc) [ some op ↦ execute op (tick s) | none ↦ invalid ]

-- Every branch is retained, with its mutually exclusive and exhaustive arithmetic guard.
pub data Tree : Type 0 where
  done : State → Tree
  fault : State → Tree
  stuck : Tree
  split : ℕ → ℕ → Tree → Tree → Tree

abbrev pub run : ℕ → State → Tree
run zero _ = stuck
run (suc n) s = elim (step s) [
  more t ↦ run n t |
  choose x y t f ↦ split x y (run n t) (run n f) |
  returned t ↦ done t |
  trapped t ↦ fault t |
  invalid ↦ stuck
]

abbrev pub All : (State → Type 0) → (State → Type 0) → Tree → Type 0
All good bad (done s) = good s
All good bad (fault s) = bad s
All good bad stuck = ⊥
All good bad (split x y t f) = ((x ≤ y) → All good bad t) × ((y < x) → All good bad f)

abbrev pub Success : ℕ → ℕ → ℕ → ℕ → ℕ → State → Type 0
Success answer grant fuel rd wr s =
  (s.rax ≡ answer) × (s.stack ≡ []) × (s.pc ≡ 256) ×
  (s.peak ≤ grant) × (s.ticks ≤ fuel) × (s.reads ≤ rd) × (s.writes ≤ wr)

abbrev pub Forbid : State → Type 0
Forbid _ = ⊥

pub lower_proof : (a b g : ℕ) → All (Success (min a b) 0 4 1 0) Forbid (run 24 (initial 48 a b 0 g))
lower_proof a b g = (λ yes. (omega, refl, refl, omega, omega, omega, omega), λ no. (omega, refl, refl, omega, omega, omega, omega))

pub remaining_proof : (a b g : ℕ) → All (Success (a - b) 0 5 1 0) Forbid (run 24 (initial 64 a b 0 g))
remaining_proof a b g = (λ yes. (refl, refl, refl, omega, omega, omega, omega), λ no. (omega, refl, refl, omega, omega, omega, omega))

pub bounded_proof : (a b q g : ℕ) → 16 ≤ g → All (Success (min (a - b) q) 16 21 4 3) Forbid (run 24 (initial 0 a b q g))
bounded_proof a b q g grant =
  (λ guard. omega,
   λ pass.
     (λ valid. (λ choose_min. (omega,refl,refl,omega,omega,omega,omega),
                λ choose_left. (omega,refl,refl,omega,omega,omega,omega)),
      λ invalid_used. (λ choose_min. (omega,refl,refl,omega,omega,omega,omega),
                       λ choose_left. (omega,refl,refl,omega,omega,omega,omega))))

abbrev pub StackTrap : State → Type 0
StackTrap s = (s.pc ≡ 80) × (s.ticks ≡ 4) × (s.writes ≡ 0) × (s.reads ≡ 0)
pub trap_proof : (a b q g : ℕ) → g ≤ 7 → All Forbid StackTrap (run 24 (initial 0 a b q g))
trap_proof a b q g small = (λ guard. (refl,refl,refl,refl), λ pass. omega)

-- Deterministic execution selects exactly the branch whose inequality holds.
pub data Outcome : Type 0 where
  ok : State → Outcome
  overflow : State → Outcome
  broken : Outcome
abbrev pub evaluate : Tree → Outcome
evaluate (done s) = ok s
evaluate (fault s) = overflow s
evaluate stuck = broken
evaluate (split x y t f) = elim (dec_le x y) [ yes h ↦ evaluate t | no h ↦ evaluate f ]

abbrev pub OutcomeOK : (State → Type 0) → (State → Type 0) → Outcome → Type 0
OutcomeOK good bad (ok s) = good s
OutcomeOK good bad (overflow s) = bad s
OutcomeOK good bad broken = ⊥

pub all_sound : (good bad : State → Type 0) → (t : Tree) → All good bad t → OutcomeOK good bad (evaluate t)
all_sound good bad (done s) p = p
all_sound good bad (fault s) p = p
all_sound good bad stuck p = p
all_sound good bad (split x y t f) p = elim (dec_le x y) as (λ d. OutcomeOK good bad (elim d [ yes h ↦ evaluate t | no h ↦ evaluate f ])) [
  yes h ↦ all_sound good bad t (p.0 h) |
  no h ↦ all_sound good bad f (p.1 (lt_of_not-le h))
]

pub bounded_exec : (a b q g : ℕ) → 16 ≤ g →
  OutcomeOK (Success (min (a - b) q) 16 21 4 3) Forbid (evaluate (run 24 (initial 0 a b q g)))
bounded_exec a b q g grant = all_sound (Success (min (a - b) q) 16 21 4 3) Forbid (run 24 (initial 0 a b q g)) (bounded_proof a b q g grant)

-- Exact result refinement implies milestone 13's three source contracts.
pub source_cap : (a b q r : ℕ) → r ≡ min (a - b) q → (r ≤ a) × (r ≤ q)
source_cap a b q r e = (omega, omega)
pub source_available : (a b q r : ℕ) → r ≡ min (a - b) q → b ≤ a → r ≤ a - b
source_available a b q r e good = omega
pub source_invalid : (a b q r : ℕ) → r ≡ min (a - b) q → a < b → r ≡ 0
source_invalid a b q r e bad = omega

-- Before a call, a low-half canonical entry stack pointer RSP is above its
-- floor R15. These arithmetic lemmas justify the guard comparison abstraction.
pub guard_taken : (sp floor grant : ℕ) → 8 ≤ sp → floor ≤ sp → grant ≡ sp - floor → grant ≤ 7 → sp - 8 < floor
guard_taken sp floor grant wide above eq small = omega
pub guard_clear : (sp floor grant : ℕ) → 8 ≤ sp → floor ≤ sp → grant ≡ sp - floor → 8 ≤ grant → floor ≤ sp - 8
guard_clear sp floor grant wide above eq enough = omega
pub call_stack_fit : (sp floor grant : ℕ) → floor ≤ sp → grant ≡ sp - floor → 16 ≤ grant → floor ≤ sp - 16
call_stack_fit sp floor grant above eq enough = omega

-- Natural arithmetic agrees with unsigned 64-bit SUB on the valid branch.
pub sub_in_range : (a b : ℕ) → a < 18446744073709551616 → b ≤ a → (a - b < 18446744073709551616) × (a - b + b ≡ a)
sub_in_range a b width valid = (omega,omega)
pub result_in_range : (a b q : ℕ) → a < 18446744073709551616 → min (a - b) q < 18446744073709551616
result_in_range a b q width = omega

pub bytes_length : length bytes ≡ 83
bytes_length = refl

-- The admission wrapper must establish this grant BEFORE entering the code.
-- Identity is a supplied evidence bit, not an assertion of a cryptographic check.
abbrev pub Qualified : Bool → ℕ → ℕ → ℕ → ℕ → Type 0
Qualified identity stack fuel reads writes =
  (identity ≡ true) × (16 ≤ stack) × (21 ≤ fuel) × (4 ≤ reads) × (3 ≤ writes)

pub admission : (identity : Bool) → (stack fuel reads writes : ℕ) → Dec (Qualified identity stack fuel reads writes)
admission false stack fuel reads writes = no λ p. false≢true p.0
admission true stack fuel reads writes =
  elim (dec_le 16 stack) [
    no ns ↦ no λ p. ns p.1 |
    yes ss ↦ elim (dec_le 21 fuel) [
      no nf ↦ no λ p. nf p.2 |
      yes ff ↦ elim (dec_le 4 reads) [
        no nr ↦ no λ p. nr p.3 |
        yes rr ↦ elim (dec_le 3 writes) [
          no nw ↦ no λ p. nw p.4 |
          yes ww ↦ yes (refl,ss,ff,rr,ww)
        ]
      ]
    ]
  ]
pub qualified_exec : (a b q : ℕ) → (identity : Bool) → (stack fuel reads writes : ℕ) →
  Qualified identity stack fuel reads writes →
  OutcomeOK (Success (min (a - b) q) 16 21 4 3) Forbid (evaluate (run 24 (initial 0 a b q stack)))
qualified_exec a b q identity stack fuel reads writes approved = bounded_exec a b q stack approved.1

pub deny_small_stack : (identity : Bool) → (g f r w : ℕ) → g < 16 → Qualified identity g f r w → ⊥
deny_small_stack identity g f r w small approved = omega (approved.1)
pub deny_small_fuel : (identity : Bool) → (g f r w : ℕ) → f < 21 → Qualified identity g f r w → ⊥
deny_small_fuel identity g f r w small approved = omega (approved.2)

-- Prefix accounting: every supported transition is monotonic in the high-water
-- mark and cumulative instruction/read/write counters.
abbrev pub Counts : State → State → Type 0
Counts s t = (s.peak ≤ t.peak) × (s.ticks ≤ t.ticks) × (s.reads ≤ t.reads) × (s.writes ≤ t.writes)
abbrev pub ActionCounts : State → Action → Type 0
ActionCounts s (more t) = Counts s t
ActionCounts s (choose x y t f) = Counts s t × Counts s f
ActionCounts s (returned t) = Counts s t
ActionCounts s (trapped t) = Counts s t
ActionCounts s invalid = Unit {0}

pub save_counts : (s : State) → (st : List Cell) → ActionCounts s (save s st)
save_counts s (vacant ∷ rest) = (omega,omega,omega,omega)
save_counts s (word _ ∷ _) = tt
save_counts s (address _ ∷ _) = tt
save_counts s (caller ∷ _) = tt
save_counts s [] = tt
pub load_counts : (s : State) → (st : List Cell) → ActionCounts s (load_request_word s st)
load_counts s (word _ ∷ _) = (omega,omega,omega,omega)
load_counts s (vacant ∷ _) = tt
load_counts s (address _ ∷ _) = tt
load_counts s (caller ∷ _) = tt
load_counts s [] = tt
pub release_counts : (s : State) → (st : List Cell) → ActionCounts s (release_stack s st)
release_counts s (word _ ∷ _) = (omega,omega,omega,omega)
release_counts s (vacant ∷ _) = tt
release_counts s (address _ ∷ _) = tt
release_counts s (caller ∷ _) = tt
release_counts s [] = tt
pub return_counts : (s : State) → (st : List Cell) → ActionCounts s (return_from s st)
return_counts s (address _ ∷ _) = (omega,omega,omega,omega)
return_counts s (caller ∷ []) = (omega,omega,omega,omega)
return_counts s (caller ∷ _ ∷ _) = tt
return_counts s (vacant ∷ _) = tt
return_counts s (word _ ∷ _) = tt
return_counts s [] = tt

pub execute_counts : (op : Op) → (s : State) → ActionCounts s (execute op s)
execute_counts reserve s = (omega,omega,omega,omega)
execute_counts guard_cmp s = (omega,omega,omega,omega)
execute_counts guard_jump s = ((omega,omega,omega,omega),(omega,omega,omega,omega))
execute_counts save_request s = save_counts s s.stack
execute_counts call_remaining s = (omega,omega,omega,omega)
execute_counts move_arg s = (omega,omega,omega,omega)
execute_counts load_request s = load_counts s s.stack
execute_counts call_lower s = (omega,omega,omega,omega)
execute_counts copy_temp s = (omega,omega,omega,omega)
execute_counts restore_temp s = (omega,omega,omega,omega)
execute_counts release s = release_counts s s.stack
execute_counts ret s = return_counts s s.stack
execute_counts cmp_lower s = (omega,omega,omega,omega)
execute_counts jump_lower s = ((omega,omega,omega,omega),(omega,omega,omega,omega))
execute_counts ret_a s = (omega,omega,omega,omega)
execute_counts ret_b s = (omega,omega,omega,omega)
execute_counts cmp_remaining s = (omega,omega,omega,omega)
execute_counts jump_remaining s = ((omega,omega,omega,omega),(omega,omega,omega,omega))
execute_counts zero_result s = (omega,omega,omega,omega)
execute_counts subtract s = (omega,omega,omega,omega)
execute_counts trap s = (omega,omega,omega,omega)
execute_counts ud2 s = (omega,omega,omega,omega)

pub counts_trans : (a b c : State) → Counts a b → Counts b c → Counts a c
counts_trans a b c p q = (omega,omega,omega,omega)
pub weaken_action : (a b : State) → Counts a b → (action : Action) → ActionCounts b action → ActionCounts a action
weaken_action a b p (more t) q = counts_trans a b t p q
weaken_action a b p (choose x y t f) q = (counts_trans a b t p q.0, counts_trans a b f p q.1)
weaken_action a b p (returned t) q = counts_trans a b t p q
weaken_action a b p (trapped t) q = counts_trans a b t p q
weaken_action a b p invalid q = tt
pub step_counts : (s : State) → ActionCounts s (step s)
step_counts s = elim (fetch s.pc) as (λ f. ActionCounts s (elim f [ some op ↦ execute op (tick s) | none ↦ invalid ])) [
  some op ↦ weaken_action s (tick s) (omega,omega,omega,omega) (execute op (tick s)) (execute_counts op (tick s)) |
  none ↦ tt
]

-- Every actual finite chain of supported transitions is monotone. The caller
-- can combine the terminal bound with this theorem for any prefix.
pub data Edge : State → State → Type 0 where
  linear : (s t : State) → step s ≡ more t → Edge s t
  taken : (s t f : State) → (x y : ℕ) → x ≤ y → step s ≡ choose x y t f → Edge s t
  not_taken : (s t f : State) → (x y : ℕ) → y < x → step s ≡ choose x y t f → Edge s f
  finishes : (s t : State) → step s ≡ returned t → Edge s t
  traps : (s t : State) → step s ≡ trapped t → Edge s t

pub edge_counts : (s t : State) → Edge s t → Counts s t
edge_counts s t (linear _ _ eq) = subst (ActionCounts s) eq (step_counts s)
edge_counts s t (taken _ _ f x y cond eq) = (subst (ActionCounts s) eq (step_counts s)).0
edge_counts s f (not_taken _ t _ x y cond eq) = (subst (ActionCounts s) eq (step_counts s)).1
edge_counts s t (finishes _ _ eq) = subst (ActionCounts s) eq (step_counts s)
edge_counts s t (traps _ _ eq) = subst (ActionCounts s) eq (step_counts s)

pub data Chain : State → State → Type 0 where
  zero_steps : (s : State) → Chain s s
  one_more : (s t u : State) → Edge s t → Chain t u → Chain s u
pub chain_counts : (s t : State) → Chain s t → Counts s t
chain_counts s _ (zero_steps _) = (omega,omega,omega,omega)
chain_counts s u (one_more _ t _ e rest) = counts_trans s t u (edge_counts s t e) (chain_counts t u rest)
pub prefix_bounds : (p end : State) → Chain p end →
  (end.peak ≤ 16) → (end.ticks ≤ 21) → (end.reads ≤ 4) → (end.writes ≤ 3) →
  (p.peak ≤ 16) × (p.ticks ≤ 21) × (p.reads ≤ 4) × (p.writes ≤ 3)
prefix_bounds p end path stack fuel reads writes =
  let c = chain_counts p end path in (omega (c.0),omega (c.1),omega (c.2),omega (c.3))
RFX14_SOURCE
    cat > "$src/deps.sha256" <<'RFX14_SOURCE'
f13328def2a45b99abe51d852660deeb82a42b6a17dae76b692f3db9dce80586  antt/lib/native/src/Bridge.antt
539f9298c8dd4ba1436c46f93cb2f72431fcdde70c52f4263f64909b5a1da8bc  antt/lib/native/src/Compare.antt
a0938c4d21e26f8f15d4e9f3d7e0036a5a9a3e22d99f780f14e6772d40ab76e3  antt/lib/native/src/Decide.antt
07b6c13f57f17b9a3e043f0763010f0e4530ee6dc94d0d40df5c22a78e5540f3  antt/lib/native/src/DivMod.antt
554d6a379fea6d76953faa4ceb2c4316d67e06e635417b2d99a0a13b5e7d9b3d  antt/lib/native/src/Fin.antt
e18094f96996b32a366cc6e3d2546962db642c8768912caa1bba1ed19427c156  antt/lib/native/src/Laws.antt
153d118318159ee6a34c052deb80400e9e4a768dcdaed2ad47df446d72ec65d6  antt/lib/native/src/List.antt
b3a6c48679a78b585b8894d547421d7b9a592658a68f1b07ee991c5151cde1f1  antt/lib/native/src/Nat.antt
d511727d1e5806cd09c45f29760e9a1e779bdb29d35baaf6a09597db0f6fc82e  antt/lib/native/src/Str.antt
32ccf905131a1775adc9bf04b418af8dc01f32e33a067e947d2681d4dbea7fde  antt/lib/src/Bool.antt
b5a85d016ee34994c55f4ebd894e9d012c88bb68f25d6b2152cef9d6e68976bc  antt/lib/src/Equiv.antt
e85867ccd5525745872f423e94c2a9da86cd3084f7824a585fe13cbd1e0a0d32  antt/lib/src/HLevel.antt
bede393cf9fc10ba9144cf488595ec240f6e02dc959e2feaf6b0a967e0f0583e  antt/lib/src/HLevel/Hierarchy.antt
ad605f5a82bfb3bb3b4cdfbe0f095c5aaf51bc7bc0f99b70713bbc43d9c5143c  antt/lib/src/HProp.antt
4378c6537aaa315fcae50044b7bbfd8c0c2d41bc18fa6a98cde0520099a98a78  antt/lib/src/List.antt
8ef056278a7aab37583e54cbbb5200b906c46fc660ee293482874dbc222d8f13  antt/lib/src/List/Base.antt
d97c932f889d83deed3656290f241a4cc56033b57dc5b22847b6484d5d3311ea  antt/lib/src/List/Basic.antt
8c015fafc0d20ce908ee92d24a0b641e31799ee436a3d0d3716fb3a4eb967b41  antt/lib/src/List/Defs.antt
90f7677d281f8c202aa74fc26c5b84a890c55dd35ad0aca1d67365f8be4eab53  antt/lib/src/List/Defs/Forall2.antt
430237607d940ff17179fad52ca6c8aa0ec3791548bb6d5bc9377f0ab25af901  antt/lib/src/List/Defs/IsChain.antt
c055892baf719a0685ad8c9c66df3e71d8ea86683bb407fad0c5a53c3b1af9b1  antt/lib/src/List/Defs/IsChainCore.antt
4c940ed6d6adc1918e43a4f08a3479144821ce6407b90624c768414c63c7a10f  antt/lib/src/List/Defs/IsChainMore.antt
d8fa2e75876283f30fef1c665fb24b4cd39b47bbd2a262a9c4e5fc83ade72d6a  antt/lib/src/List/Defs/Lex.antt
c0097e73ef0bc4cd0262369d9e4c99a790a44272614bda536a36c6cbffa8abd0  antt/lib/src/List/Defs/LexD.antt
2dd6e1a46dd4202a81c48560b9871d7024f5902923e0b2ee4ecd66ea7d0d4865  antt/lib/src/List/Defs/MemD.antt
c3bad409d279dea71cfc85455dee4b59e43b2b45382fb2840c127a56a51a60a7  antt/lib/src/List/Defs/Nodup.antt
3dea7e3bfd4933100fc805cdc47fcfd12cc852a7bf8fe0f95ff05115d748c000  antt/lib/src/List/Defs/Pairwise.antt
0b854feff4de2f71915f35a55b14e4487e2729e2e1d2df37c004e81cf1a96b97  antt/lib/src/List/Defs/Perm.antt
7cc47d607e1c23cdf3b025bd9f934f8f82a40fc1747a03ead1e1f88be7f8b219  antt/lib/src/List/Defs/PermD.antt
e397a724ecc73e518479e18f4ab989e969d20976673c25533ccc4365d4fc518b  antt/lib/src/List/Defs/Sublist.antt
9f564f9ee29479580f419f7aa400bd09439aed5fc3667982353f17652ef6a629  antt/lib/src/List/Defs/SublistD.antt
b25965f8d8008d258c7c4de0c0175dd40fb43f3e012cee1e83e45d5d0f2c92b8  antt/lib/src/List/Defs/Subperm.antt
6afbfb172f6b565c2f57c38b47221c2f25b71a9a4170c3cfc3a7788978843a33  antt/lib/src/List/Defs/SubpermCore.antt
d5dcaad2de1c94123bc5fd7bea1beddfc1a1e69cf3940fbcf8ab77aebe2d749f  antt/lib/src/List/Defs/SubpermMore.antt
21ee847e4f509553bb5c4a45816f27ad75197e3e3764365a78f30a4199c76fcb  antt/lib/src/List/Lemmas.antt
6d96ed4e17b2e6ac2520e82487800da8c29cac017d2d88f3d4e620ab4a1e9de2  antt/lib/src/List/Membership.antt
090ee431b1f6cf2adb55238a294255d85080603653520c86ac06f47502bb2a90  antt/lib/src/List/More.antt
76b9935522fe9ead89182bbb1d56cefe42a884781faba98ab1db47f06586defe  antt/lib/src/List/Permutation.antt
ae744f2f4d6f572488b7be60706c49d73a1b6cff5bdc449031431b91d8e9318d  antt/lib/src/Logic.antt
43488859005e95c4c01966300a3ccc21418267de0a667a5f5610096e7b87b72d  antt/lib/src/Logic/Dec.antt
f236714b113c099d19f55536581bc2c4803c4fb7794f86716ab38003a39311c8  antt/lib/src/Logic/Iff.antt
390b17c2ec4998f8f96a97de47727871b2aa68f5b2c004eae7794304f9c50f41  antt/lib/src/Logic/Or.antt
872ceecbc549e5d691422f8f6f9dd95e5f30c3d42d39f1dcaa2042e3500b38e4  antt/lib/src/Nat.antt
2f8436f934244f77faaedab471a3abf9af21a402d88c0015ec46243020319e14  antt/lib/src/Nat/Fin.antt
7506ad2984fc0a14a9da9465bbfe75e98f0c6e09e7aafd87fc36f783e3fd3ace  antt/lib/src/Option.antt
f01a15d2e611e5d00a71042674ed28a85bc1f2db062495f1823a09265cbd29c5  antt/lib/src/Path.antt
d3f3ee99b333b1f515695d0e95f740f1da93d81e293b9b3bcbb5c892a2c736d7  antt/lib/src/Sip.antt
84213f24d0d993e31c3aec31eb2eb34e5b736453b5af95769e2fa73f59a804a7  antt/lib/src/Univalence.antt
f648b52b642925e102c3fc28a619d5cc8b21c65305fe107a1227288cc4fce1f3  antt/lib/antt-project.json
801e80c9203d83d87cc99369e823228a8361b1394e74165ffc211992d0325d0b  antt/lib/native/antt-project.json
RFX14_SOURCE
    cat > "$src/prepare.py" <<'RFX14_SOURCE'
import hashlib, json, re, random, struct, sys
from itertools import product
from pathlib import Path

src,out=map(Path,sys.argv[1:3])
code=(out/'image.bin').read_bytes()
expected='7fa86b189c684ed1099cbc4e32f0d184d12589194c7892748fa02fed11e9bc6d'
if len(code)!=83 or hashlib.sha256(code).hexdigest()!=expected:
    sys.exit('DENIED: Milestone 13 RFX image does not match the only proof profile.')
def bytes_line(data):
    return 'bytes = '+' ∷ '.join(str(x) for x in data)+' ∷ []'
template=(src/'model-template.antt').read_text()
assert template.count('@RFX_IMAGE@')==1
def model(data):
    return template.replace('@RFX_IMAGE@',bytes_line(data))
def save(name,body):
    p=src/name
    (p/'src').mkdir(parents=True,exist_ok=True)
    (p/'antt-project.json').write_text('{"name":"RFX14","native-extensions":["nat"],"mounts":{"std":"/src/antt/lib","native":"/src/antt/lib/native"}}\n')
    (p/'src'/'Lib.antt').write_text(body)
base=model(code)
save('model',base)
bad=bytearray(code);bad[18]^=1
(out/'bad.bin').write_bytes(bad)
save('negative-relocation',model(bad))
save('negative-truncation',model(code[:-1]))
bad_op=bytearray(code);bad_op[69]=0x90
save('negative-opcode',model(bad_op))
# Modify only the admitted implementation's expected contract. No changed proof.
def changed(label,old,new):
    if old not in base:raise ValueError('negative fixture absent')
    save(label,base.replace(old,new))
changed('negative-stack','Success (min (a - b) q) 16 21 4 3','Success (min (a - b) q) 15 21 4 3')
changed('negative-fuel','Success (min (a - b) q) 16 21 4 3','Success (min (a - b) q) 16 20 4 3')
changed('negative-reads','Success (min (a - b) q) 16 21 4 3','Success (min (a - b) q) 16 21 3 3')
changed('negative-writes','Success (min (a - b) q) 16 21 4 3','Success (min (a - b) q) 16 21 4 2')
changed('negative-result','Success (min (a - b) q) 16 21 4 3','Success (min (a - b) q + 1) 16 21 4 3')
edge=[0,1,2,31,32,255,256,1023,1024,(1<<63)-1,1<<63,(1<<64)-2,(1<<64)-1]
rng=random.Random(14)
vectors=list(product(edge, repeat=3))+[tuple(rng.getrandbits(64) for _ in range(3)) for _ in range(1000)]
(out/'vectors.bin').write_bytes(b''.join(struct.pack('<4Q',a,b,q,min(max(a-b,0),q)) for a,b,q in vectors))
manifest={
    'profile':'RFX-P1 fixed RFX-1 fixture, development only',
    'machine_code_sha256':expected,'machine_code_bytes':83,
    'model_source_sha256':hashlib.sha256(base.encode()).hexdigest(),
    'entry_offsets':{'bounded':0, 'lower':48, 'remaining':64},
    'bounded':{'max_instructions':21,'additional_stack_bytes':16,'max_stack_reads':4,'max_stack_writes':3},
    'lower':{'max_instructions':4,'additional_stack_bytes':0,'max_stack_reads':1,'max_stack_writes':0},
    'remaining':{'max_instructions':5,'additional_stack_bytes':0,'max_stack_reads':1,'max_stack_writes':0},
    'guard':{'grant_0_through_7':'modeled INT3 at offset 80; no stack read/write',
             'grant_8_through_15':'denied by preflight, no execution'},
    'trusted_kernel_admission':False,
    'model':'restricted sequential x86-64 scalar/stack semantics',
    'trusted_math_extension':'native nat',
}
(out/'proof-profile.json').write_text(json.dumps(manifest,indent=2)+'\n')
print('[PASS] Exact 83-byte image bound to formal source; 8 negative proof fixtures prepared')
RFX14_SOURCE
    cat > "$src/check-report.py" <<'RFX14_SOURCE'
import json,sys,hashlib
from pathlib import Path
report_path=Path(sys.argv[1]); report=json.loads(report_path.read_text())
def need(ok,msg):
    if not ok:raise SystemExit('DENIED: '+msg)
need(report['verdict']=='accepted' and report['exit_status']==0,'AnTT did not accept model')
need(report['sums']['admitted']==94 and report['sums']['not_admitted']==0,'unexpected declaration count')
trust=report['trust']
need(trust['assumed']==[] and trust['cached_with_natives']==[],'unexpected assumptions or cached native evidence')
need(trust['native_extensions']==['nat'] and trust['native_warnings']==[],'unexpected trusted extension')
need(all(m['verdict']=='accepted' and m['kernel_checked'] and m['elaborated_this_run'] and m['counts']['axioms']==0 and m['counts']['with_holes']==0 and m['counts']['rejected']==0 for m in report['modules']), 'unchecked module, axiom, or hole')
expected={x.split('  ',1)[1] for x in Path(sys.argv[2]).read_text().splitlines() if x.endswith('.antt')}
actual={m['file'].removeprefix('/src/') for m in report['modules'] if m['file'].startswith('/src/')}
need(expected==actual,'dependency set differs from pinned source')
need(len(report['modules'])==49,'unexpected module count')
p=Path(sys.argv[3])
profile=json.loads(p.read_text())
profile['antt_report_sha256']=hashlib.sha256(report_path.read_bytes()).hexdigest()
profile['checker_kernel_build']=report['antt']['kernel_build']
profile['admitted_declarations']=report['sums']['admitted']
profile['checked_dependency_modules']=48
profile['assumed_axioms']=0
profile['holes']=0
p.write_text(json.dumps(profile,indent=2)+'\n')
print('[PASS] 94 declarations, 48 freshly checked dependencies, zero axioms/holes; native nat extension disclosed')
RFX14_SOURCE
    cat > "$src/gate.inc" <<'RFX14_SOURCE'
/* Fixed sealed-fixture development gate.
   SysV: a,b,q,stack,fuel,reads,writes,selector.
   Return pair (RAX=value, RDX=0 admitted / 1 denied).
   Always grants the proven exact 16-byte callee stack floor. */
.global gate
.type gate,@function
gate:
    cmpq $16,%rcx
    jb denied
    cmpq $21,%r8
    jb denied
    cmpq $4,%r9
    jb denied
    cmpq $3,8(%rsp)
    jb denied
    movq 16(%rsp),%rax
    cmpq $0,%rax
    je candidate_a
    cmpq $1,%rax
    je candidate_b
    cmpq $2,%rax
    je candidate_bad
    jmp denied
candidate_a:
    movl $image_a,%r11d
    jmp identify
candidate_b:
    movl $image_b,%r11d
    jmp identify
candidate_bad:
    movl $image_bad,%r11d
identify:
    movl $image_ref,%r9d
    xorl %ecx,%ecx
identity_next:
    movb (%r9,%rcx),%r10b
    cmpb %r10b,(%r11,%rcx)
    jne denied
    incl %ecx
    cmpl $83,%ecx
    jb identity_next
    /* No arbitrary candidate pointers. Never enter the negative fixture. */
    movl $image_bad,%eax
    cmpq %rax,%r11
    je denied
    pushq %r15
    /* RSP before internal CALL is 8 above entry RSP; floor is entry - 16. */
    leaq -24(%rsp),%r15
    call *%r11
    popq %r15
    xorl %edx,%edx
    ret
denied:
    xorl %eax,%eax
    movl $1,%edx
    ret
.size gate,.-gate
RFX14_SOURCE
    cat > "$src/native.S" <<'RFX14_SOURCE'
.text
.include "gate.inc"
.balign 4096
image_a:
.incbin "image.bin"
.balign 4096
image_b:
.incbin "image.bin"
.section .rodata
image_ref:
.incbin "image.bin"
image_bad:
.incbin "bad.bin"
.section .note.GNU-stack,"",@progbits
RFX14_SOURCE
    cat > "$src/native-test.c" <<'RFX14_SOURCE'
typedef unsigned long long u64;
typedef struct { u64 value, status; } result;
extern result gate(u64,u64,u64,u64,u64,u64,u64,u64);
static int good(u64 a,u64 b,u64 q,u64 selector) {
    u64 left=b<=a?a-b:0, want=left<=q?left:q;
    result r=gate(a,b,q,16,21,4,3,selector);
    return r.status==0 && r.value==want;
}
static int deny(u64 g,u64 f,u64 r,u64 w,u64 selector) {
    result x=gate(100,20,30,g,f,r,w,selector);
    return x.status==1 && x.value==0;
}
static u64 random64(u64 *s) {
    *s ^= *s<<13; *s ^= *s>>7; *s ^= *s<<17;
    return *s;
}
int run(void) {
    if(!deny(0,21,4,3,0)||!deny(7,21,4,3,0)||
       !deny(8,21,4,3,0)||!deny(15,21,4,3,0)||
       !deny(16,20,4,3,0)||!deny(16,21,3,3,0)||
       !deny(16,21,4,2,0)||!deny(16,21,4,3,2)||
       !deny(16,21,4,3,3)||!deny(16,21,4,3,~0ULL)) return 1;
    u64 edge[]={0,1,2,31,32,255,256,1023,1024,0x7fffffffffffffffULL,
        0x8000000000000000ULL,0xfffffffffffffffeULL,~0ULL};
    for(unsigned i=0;i<13;i++) for(unsigned j=0;j<13;j++) for(unsigned k=0;k<13;k++)
        if(!good(edge[i],edge[j],edge[k],0)||!good(edge[i],edge[j],edge[k],1))return 2;
    u64 s=0xd27eb2f3ae559477ULL;
    for(unsigned i=0;i<100000;i++) {
        u64 a=random64(&s),b=random64(&s),q=random64(&s);
        if(!good(a,b,q,0)||!good(a,b,q,1))return 3;
    }
    return 0;
}
RFX14_SOURCE
    cat > "$src/start.S" <<'RFX14_SOURCE'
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
RFX14_SOURCE
    cat > "$src/boot.S" <<'RFX14_SOURCE'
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
    /* All calls use the fixed-identity development gate. */
    .macro deny_test stack,fuel,reads,writes,sel
      movl $100,%edi
      movl $20,%esi
      movl $30,%edx
      movl $\stack,%ecx
      movl $\fuel,%r8d
      movl $\reads,%r9d
      pushq $\sel
      pushq $\writes
      call gate
      addq $16,%rsp
      cmpq $1,%rdx
      jne failed
      testq %rax,%rax
      jne failed
    .endm
    deny_test 0,21,4,3,0
    deny_test 7,21,4,3,0
    deny_test 8,21,4,3,0
    deny_test 15,21,4,3,0
    deny_test 16,20,4,3,0
    deny_test 16,21,3,3,0
    deny_test 16,21,4,2,0
    deny_test 16,21,4,3,2
    deny_test 16,21,4,3,3
    deny_test 16,21,4,3,-1
    movl $denied_ok,%esi
    call print

    movl $vectors,%r12d
    movl $VECTOR_COUNT,%r13d
    .macro check_vector selector
      movq 0(%r12),%rdi
      movq 8(%r12),%rsi
      movq 16(%r12),%rdx
      movl $16,%ecx
      movl $21,%r8d
      movl $4,%r9d
      pushq $\selector
      pushq $3
      call gate
      addq $16,%rsp
      testq %rdx,%rdx
      jne failed
      cmpq 24(%r12),%rax
      jne failed
    .endm
test_next:
    check_vector 0
    check_vector 1
    addq $32,%r12
    decl %r13d
    jnz test_next
    movl $tests_ok,%esi
    call print
    jmp passed
.include "gate.inc"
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

banner: .asciz "\r\n====================================\r\n RattleOS - Milestone 14 RFX-P1\r\n Machine-path proof gate lab\r\n No Linux | offline | development only\r\n====================================\r\n"
long_ok: .asciz "[PASS] 64-bit mode; exact-image gate\r\n"
tests_ok: .asciz "[PASS] 3197 vectors, two gated calls each, exact 16-byte stack floor\r\n[PASS] Two separately placed copies of the same proved image\r\n"
denied_ok: .asciz "[PASS] 10 insufficient-grant/identity requests denied before execution\r\n"
error_text: .asciz "[FAIL] Bare-metal RFX-1 test\r\n"
bye: .asciz "[PASS] Proof-carrying fixture passed offline gate conformance.\r\n"
.balign 16
vectors:
.incbin "vectors.bin"
image_ref:
.incbin "image.bin"
image_bad:
.incbin "bad.bin"
.section .bss,"aw",@nobits
.balign 4096
page_tables:
pml4: .skip 4096
pdpt: .skip 4096
pd: .skip 4096
.balign 16
stack_bottom: .skip 16384
stack_top:


.set VECTOR_COUNT,3197
.section .rfx.a,"ax",@progbits
.balign 4096
image_a:
.incbin "image.bin"
.section .rfx.b,"ax",@progbits
.balign 4096
image_b:
.incbin "image.bin"
.section .note.GNU-stack,"",@progbits
RFX14_SOURCE
    cat > "$src/boot.ld" <<'RFX14_SOURCE'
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
RFX14_SOURCE
    echo "Checking all 50 pinned logic source/project files..."
    (cd "$repo"; sha256sum --quiet -c "$src/deps.sha256") || fail "Logic source identity mismatch."
    python3 "$src/prepare.py" "$src" "$out"
    box() {
        nice -n 10 "$bwrap_bin" --unshare-all --die-with-parent --new-session --clearenv --cap-drop ALL \
            --ro-bind "$tools" /tool --ro-bind "$src" /probe --ro-bind "$repo" /src \
            --bind "$out" /out --proc /proc --dev /dev --tmpfs /tmp --setenv HOME /tmp --chdir /tmp -- "$@"
    }
    echo "Checking exact-byte decoder, all paths, resource and prefix proofs..."
    box /tool/antt report --no-cache /probe/model/src > "$out/proof-report.json" || fail "Formal machine proof rejected (see $out/proof-report.json)."
    python3 "$src/check-report.py" "$out/proof-report.json" "$src/deps.sha256" "$out/proof-profile.json"
    echo "[PASS] All modeled inputs: exact result, return restoration, 21 instruction / 16 extra stack-byte ceiling."
    echo "[PASS] At most four stack reads and three writes; cumulative prefix theorem."
    echo "[PASS] Grant 0-7: modeled INT3 with no stack read/write. Grant 8-15: admission denied."
    for negative in relocation truncation opcode stack fuel reads writes result; do
        name="negative-$negative"
        if box /tool/antt check --no-cache "/probe/$name/src" > "$out/$name.log" 2>&1; then
            fail "False proof accepted: $negative"
        fi
        case "$negative" in
            relocation|truncation|opcode) grep -q 'TypeMismatch: in `decode_' "$out/$name.log" || fail "Unexpected failure for $negative" ;;
            *) grep -q 'TacticRefused: in `bounded_proof`' "$out/$name.log" || fail "Unexpected failure for $negative" ;;
        esac
        echo "[DENY] False proof: $negative"
    done
    echo "[PASS] All eight false proof attempts rejected by AnTT."
    echo "Testing fixed-image admission wrapper with exact resource grants..."
    (
        cd "$out"
        as --64 -I "$src" "$src/native.S" -o native.o
        gcc -O2 -Wall -Wextra -Werror -ffreestanding -fno-builtin -fno-stack-protector -fcf-protection=none \
            -nostdlib -static -no-pie "$src/native-test.c" "$src/start.S" native.o -o native-test
    )
    box /out/native-test || fail "Native gate conformance failed."
    echo "[PASS] 204394 admitted calls at two image addresses; ten negative gate cases."
    (
        cd "$out"
        as --32 -I "$src" "$src/boot.S" -o boot.o
        ld -m elf_i386 -T "$src/boot.ld" -o rfx-proof.elf boot.o
        objcopy --dump-section .rfx.a=copy-a.bin --dump-section .rfx.b=copy-b.bin rfx-proof.elf
        cmp image.bin copy-a.bin
        cmp image.bin copy-b.bin
    )
    echo "[PASS] Both boot executable sections equal the exact formally modeled bytes."
    (
        cd "$build"
        sha256sum src/model/src/Lib.antt src/model/antt-project.json src/deps.sha256 src/gate.inc src/boot.S src/boot.ld \
            out/image.bin out/proof-profile.json out/proof-report.json out/rfx-proof.elf > evidence.sha256
    )
    cp "$out/rfx-proof.elf" "$image.tmp"
    mv "$image.tmp" "$image"
    sha256sum "$image" > "$image.sha256"
    echo "[PASS] Milestone 14 host proof, rejection, and conformance."
    echo "Proof profile: $out/proof-profile.json"
    echo "Formal model, proof report, sources and evidence: $build"
    echo "Boot image: $image"
    echo "NOTE: restricted sequential instruction model; trusted native nat arithmetic."
    echo "NOTE: proof is for exact fixture only; the wrapper, full x86 ISA refinement and boot trust are not proved."
fi
[[ "$mode" == "--build-only" ]] && exit 0
[[ -r "$image" && -r "$image.sha256" ]] || fail "Build milestone 14 first."
sha256sum -c "$image.sha256" || fail "Boot image hash mismatch."
accel="${RATTLEOS_ACCEL:-auto}"
if [[ "$accel" == auto ]]; then
    if [[ -r /dev/kvm && -w /dev/kvm ]]; then accel=kvm; else accel=tcg; fi
fi
case "$accel" in kvm) cpu=host ;; tcg) cpu=max ;; *) fail "RATTLEOS_ACCEL must be auto, kvm, or tcg" ;; esac
echo "Booting offline fixed-image gate conformance (64 MiB; no Linux, disk, or network)."
rc=0
timeout --foreground 60s qemu-system-x86_64 -machine q35 -accel "$accel" -cpu "$cpu" -smp 1 -m 64M \
    -kernel "$image" -nic none -no-reboot -nographic \
    -device isa-debug-exit,iobase=0xf4,iosize=0x04 || rc=$?
case "$rc" in
    33) echo "[PASS] Milestone 14 bare-metal gate conformance; success port." ;;
    35) fail "Bare-metal harness reported failure." ;;
    124) fail "Bare-metal harness timed out." ;;
    *) fail "QEMU exited without the success port (status $rc)." ;;
esac
