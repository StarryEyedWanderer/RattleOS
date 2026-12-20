"""Extract only the named literal source heredocs from the historical scripts."""
import re
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[1]
destination = Path(sys.argv[1])
profiles = {
    "contract": ("rattleos-contracts.sh", (
        "main.rt", "Lib.antt", "bad.rt", "schema/antt-project.json",
        "schema/src/Lib.antt", "negative-budget/antt-project.json",
        "negative-budget/src/Lib.antt", "negative-missing/antt-project.json",
        "negative-missing/src/Lib.antt")),
    "rfx": ("rattleos-freestanding-backend.sh", (
        "main.rt", "Lib.antt", "rfx.py")),
    "machine": ("rattleos-machine-proof.sh", (
        "model-template.antt", "deps.sha256", "prepare.py", "check-report.py")),
}
for profile, (script, names) in profiles.items():
    source = (root / "milestones" / script).read_text()
    for name in names:
        pattern = (r'(?m)^\s*cat > "\$src/' + re.escape(name) +
                   r'" <<\'([A-Z0-9_]+)\'\n')
        match = re.search(pattern, source)
        if match is None:
            raise SystemExit(f"Missing literal fixture {script}:{name}")
        end = source.index("\n" + match.group(1) + "\n", match.end())
        path = destination / profile / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(source[match.end():end] + "\n")
