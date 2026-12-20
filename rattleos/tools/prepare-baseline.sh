#!/usr/bin/env bash
# Independent initial demo setup for the historical toolchain. No network or root.
set -euo pipefail
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
repo="${RATTLE_REPO:-$HOME/src/rattle}"
sandbox="${RATTLE_SANDBOX:-$HOME/src/rattle-sandbox}"
tools="$sandbox/rattle-x86_64-unknown-linux-musl"
src="$sandbox/experiment/verified"
out="$sandbox/output/verified"
for c in python3 sha256sum bwrap; do command -v "$c" >/dev/null; done
printf '%s  %s\n' f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0 "$tools/rattle" \
 d0c5009a2caf3a12c0257a93821281ee17e197efe77560d6b2658cbfbcccb6fe "$tools/antt" | sha256sum -c -
[[ ! -e "$out/demo" ]] || { echo "Demo already exists; not overwriting. Use your existing lab or a fresh sandbox."; exit 1; }
mkdir -p "$src" "$out"
cp "$here/proofs/demo.rt" "$src/main.rt"
cp "$here/proofs/demo.antt" "$src/Lib.antt"
python3 "$here/tools/logic-setup.py" "$repo" "$out"
(cd "$out"; sha256sum -c - <<'HASHES'
491338c86cd94e6d0281df77dcde5a178142684b1954b6b163bc8a1470a5023c  logic.args
7687711a4d6877d1e9086934145c6e92cda9b10fcd5c7fcdbdb13c5b9ca1f985  logic.hashes
HASHES
)
box() {
    bwrap --unshare-all --die-with-parent --new-session --clearenv --cap-drop ALL \
      --ro-bind "$tools" /tool --ro-bind "$src" /probe --ro-bind "$repo" /src \
      --bind "$out" /out --proc /proc --dev /dev --tmpfs /tmp --setenv HOME /tmp --chdir /tmp -- "$@"
}
logic=()
while IFS= read -r arg; do logic+=(--logic "$arg"); done < "$out/logic.args"
box /tool/rattle theorem --threads 2 --crate-name demo --output /out/demo.theorem \
 --logic-hashes /out/logic.hashes "${logic[@]}" --antt Lib.antt=/probe/Lib.antt /probe/main.rt
box /tool/rattle verdict --fuel 0 --threads 2 --crate-name demo --output /out/demo \
 --logic-hashes /out/logic.hashes "${logic[@]}" /out/demo.theorem
box /out/demo
echo "[PASS] Baseline proof demo; now run the allocator benchmark."
