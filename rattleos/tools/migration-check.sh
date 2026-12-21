#!/usr/bin/env bash
# Milestone 14.5: candidate-only compatibility check; does not authorize anything.
set -euo pipefail
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
revision=4e520eef2f93859aea061e858b5d61e2b1b38e5c
fail() { echo "CANDIDATE NOT QUALIFIED: $*" >&2; exit 1; }
[[ $# == 1 ]] || fail "Usage: bash $0 /absolute/path/to/independently-bootstrapped-open-rattle"
repo="$(cd -- "$1" && pwd)"
for c in git python3 sha256sum bwrap timeout; do command -v "$c" >/dev/null || fail "Missing $c"; done
threads="$(python3 -E -B "$here/kernel/tools/proof_threads.py")" || fail "Invalid proof worker setting"
echo "Host proof workers: $threads"
[[ "$(git -C "$repo" rev-parse HEAD)" == "$revision" ]] || fail "Checkout must be at $revision"
[[ -z "$(git -C "$repo" status --porcelain --untracked-files=no)" ]] || fail "Candidate has tracked modifications"
rattle="$repo/rattle/build/rattle"
antt="$repo/rattle/build/cargo/release/antt"
[[ -x "$rattle" && -x "$antt" && -d "$repo/rattle/build/call-table/src" ]] || fail "Complete independent bootstrap first"
build="$(mktemp -d "${TMPDIR:-/tmp}/rattleos-migration.XXXXXXXX")"
echo "Candidate logs and artifacts: $build"
mkdir -p "$build/tools" "$build/fixtures" "$build/out"
cp -- "$rattle" "$build/tools/rattle"
cp -- "$antt" "$build/tools/antt"
sha256sum "$build/tools/rattle" "$build/tools/antt" | tee "$build/toolchain.sha256"
printf '%s\n' "$revision" > "$build/revision.txt"
printf '%s\n' "$threads" > "$build/proof-threads.txt"
python3 "$here/tools/extract-fixtures.py" "$build/fixtures"
python3 "$here/tools/logic-setup.py" "$repo" "$build/out"
logic=()
while IFS= read -r arg; do logic+=(--logic "$arg"); done < "$build/out/logic.args"
src="$build/fixtures/contract"
box() {
    timeout --foreground "${CHECK_TIMEOUT:-600}" bwrap --unshare-all --die-with-parent --new-session --clearenv --cap-drop ALL \
      --ro-bind "$build/tools" /tool --ro-bind "$src" /probe --ro-bind "$repo" /src \
      --bind "$build/out" /out --proc /proc --dev /dev --tmpfs /tmp --setenv HOME /tmp --chdir /tmp -- "$@"
}
reject() {
    local log="$1" pattern="$2"; shift 2
    if box "$@" >"$log" 2>&1; then fail "Negative control was accepted: $log"; fi
    grep -Fq "$pattern" "$log" || fail "Negative control failed unexpectedly: $log"
}
proof() {
    local name="$1" artifact="$2" path="$3"
    box /tool/rattle theorem --threads "$threads" --crate-name "$name" --output "/out/$artifact.theorem" \
      --logic-hashes /out/logic.hashes "${logic[@]}" --antt Lib.antt=/probe/Lib.antt "$path"
}
verdict() {
    local name="$1" artifact="$2"
    box /tool/rattle verdict --fuel 0 --no-fallback --threads "$threads" --crate-name "$name" --output "/out/$artifact-linux" \
      --logic-hashes /out/logic.hashes "${logic[@]}" --stack-size 1048576 --table-space 1048576 "/out/$artifact.theorem"
}
echo "[1/4] RCS-1 schema and negative controls"
# AnTT writes human-readable check summaries to stderr; retain both streams.
box /tool/antt check --no-cache -j "$threads" /probe/schema/src 2>&1 | tee "$build/out/schema.log"
grep -Fq '23 declaration(s) admitted, 0 rejected, 0 with holes' "$build/out/schema.log" || fail "Schema verdict changed"
for n in negative-budget negative-missing; do
    reject "$build/out/$n.log" TypeMismatch /tool/antt check --no-cache -j "$threads" "/probe/$n/src"
    grep -Fq '1 rejected, 0 with holes' "$build/out/$n.log" || fail "Unexpected schema rejection: $n"
done
grep -Fq 'OneFuel.fuel ≤ ZeroResources.fuel' "$build/out/negative-budget.log" || fail "Wrong budget failure"
grep -Fq 'missing field(s) of `Evidence`' "$build/out/negative-missing.log" || fail "Wrong missing-evidence failure"
proof rcscore contracts /probe/main.rt
verdict rcscore contracts
reject "$build/out/contract-negative.log" 'the goal does not follow' /tool/rattle theorem --threads "$threads" \
  --crate-name rcscore --output /out/bad.theorem --logic-hashes /out/logic.hashes "${logic[@]}" --antt Lib.antt=/probe/Lib.antt /probe/bad.rt
[[ ! -e "$build/out/bad.theorem" ]] || fail "Invalid theorem artifact exists"
echo "[2/4] RFX source proof and direct-object compatibility"
src="$build/fixtures/rfx"
proof boundedcore sample /probe/main.rt
verdict boundedcore sample
box /tool/rattle bodies --threads "$threads" --crate-name boundedcore --output /out/sample.bodies /probe/main.rt
box /tool/rattle object --threads "$threads" --crate-name boundedcore --output /out/sample.object /out/sample.bodies
mkdir -p "$build/fixtures/rfx-bad"
cp "$src/Lib.antt" "$build/fixtures/rfx-bad/Lib.antt"
sed 's/if used > limit { return 0; }/if used > limit { return 1; }/' "$src/main.rt" > "$build/fixtures/rfx-bad/main.rt"
src="$build/fixtures/rfx-bad"
reject "$build/out/rfx-negative.log" 'goal does not follow' /tool/rattle theorem --threads "$threads" \
  --crate-name boundedcore --output /out/rejected.theorem --logic-hashes /out/logic.hashes "${logic[@]}" --antt Lib.antt=/probe/Lib.antt /probe/main.rt
[[ ! -e "$build/out/rejected.theorem" ]] || fail "Invalid RFX theorem artifact exists"
src="$build/fixtures/rfx"
python3 -E -B "$here/tools/candidate-rfx.py" "$src/rfx.py" "$build/out/sample.object" "$build/out/sample-linux" "$build/out/rfx" \
  || fail "Object/verdict format or code changed; review required"
printf '%s  %s\n' 7fa86b189c684ed1099cbc4e32f0d184d12589194c7892748fa02fed11e9bc6d "$build/out/rfx/image.bin" | sha256sum -c - || fail "Exact machine image changed; new proof required"
echo "[3/4] Exact-image machine proof, with pinned dependency hashes"
src="$build/fixtures/machine"
(cd "$repo"; sha256sum -c --quiet "$src/deps.sha256") || fail "Machine model dependencies changed; review required"
cp "$build/out/rfx/image.bin" "$build/out/image.bin"
python3 "$src/prepare.py" "$src" "$build/out"
box /tool/antt report --no-cache -j "$threads" /probe/model/src > "$build/out/proof-report.json"
python3 "$src/check-report.py" "$build/out/proof-report.json" "$src/deps.sha256" "$build/out/proof-profile.json"
for n in relocation truncation opcode stack fuel reads writes result; do
    case "$n" in relocation|truncation|opcode) why='TypeMismatch: in `decode_';; *) why='TacticRefused: in `bounded_proof`';; esac
    reject "$build/out/machine-$n.log" "$why" /tool/antt check --no-cache -j "$threads" "/probe/negative-$n/src"
done
echo "[4/4] Record candidate evidence (never an admission certificate)"
sha256sum "$build/proof-threads.txt" "$build/out/"{contracts.theorem,contracts-linux,sample.theorem,sample.object,sample-linux,proof-report.json,proof-profile.json} "$build/out/rfx/image.bin" > "$build/evidence.sha256"
echo "[PASS] Restricted candidate compatibility probes; no candidate executable was run."
echo "NOT AUTHORIZED for kernel execution. Review toolchain and logic changes, re-prove packages,"
echo "replay all original negative suites and boot tests before adopting any new identities."
echo "Evidence: $build"
