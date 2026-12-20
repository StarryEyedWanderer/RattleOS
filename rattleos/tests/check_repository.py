#!/usr/bin/env python3
"""Static source checks only. No Rattle executables, proof checker or guest is run."""
import hashlib
import re
import subprocess
import sys
import tokenize
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MILESTONES = ROOT / "milestones"
IMAGE_SHA256 = "7fa86b189c684ed1099cbc4e32f0d184d12589194c7892748fa02fed11e9bc6d"

def require(condition, message):
    if not condition:
        raise SystemExit("FAIL: " + message)

scripts = sorted(MILESTONES.glob("*.sh"))
manifest = {}
for row in (MILESTONES / "SHA256SUMS").read_text().splitlines():
    match = re.fullmatch(r"([a-f0-9]{64})  ([a-z0-9-]+\.sh)", row)
    require(match is not None, "invalid milestone manifest row")
    digest, filename = match.groups()
    require(filename not in manifest, "duplicate manifest path")
    manifest[filename] = digest
require(set(manifest) == {p.name for p in scripts}, "milestone manifest coverage")
for p in scripts:
    require(hashlib.sha256(p.read_bytes()).hexdigest() == manifest[p.name], str(p) + " historical identity mismatch")
for p in sorted(ROOT.rglob("*.sh")):
    subprocess.run(["bash", "-n", str(p)], check=True)
for p in sorted(ROOT.rglob("*.py")):
    with tokenize.open(p) as f:
        compile(f.read(), str(p), "exec")
model = (ROOT / "proofs" / "rattleos-rfx-p1.antt").read_text()
rows = re.findall(r"(?m)^bytes = (.*)$", model)
require(len(rows) == 1, "expected one exact model byte list")
row = rows[0]
require(re.fullmatch(r"(?:[0-9]+ ∷ )+\[\]", row) is not None, "malformed model byte list")
data = bytes(int(n) for n in re.findall(r"[0-9]+", row))
require(len(data) == 83, "RFX-P1 byte count mismatch")
require(hashlib.sha256(data).hexdigest() == IMAGE_SHA256, "RFX-P1 machine image hash mismatch")
print(f"PASS: {len(scripts)} historical script identities; Bash/Python syntax; exact 83-byte RFX-P1 image.")
print("STATIC CHECK ONLY — no theorem checked, executable run, or package admitted.")
