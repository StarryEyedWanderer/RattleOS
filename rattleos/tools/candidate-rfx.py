#!/usr/bin/env python3
"""Candidate-only RFX-1 compatibility adapter; never an admission certificate."""

import hashlib
import importlib.util
from pathlib import Path
import sys

# Observed for the independently bootstrapped 4e520eef2 candidate.
CANDIDATE_HEADER = b"rattle b742238308a7295c object\n"
HISTORICAL_HEADER = b"rattle 178810e5606b0129 object\n"
LINKER_SHA256 = "282bd356b49ddff63e11c50f8a32e164a5446af95727466e6c151adf45f36579"
IMAGE_SHA256 = "7fa86b189c684ed1099cbc4e32f0d184d12589194c7892748fa02fed11e9bc6d"
ROOTS = ("boundedcore::bounded", "boundedcore::lower", "boundedcore::remaining")


def main():
    if len(sys.argv) != 5:
        raise SystemExit("Usage: candidate-rfx.py HISTORICAL_LINKER OBJECT VERDICT OUTDIR")
    linker, obj, verdict, out = map(Path, sys.argv[1:])
    if hashlib.sha256(linker.read_bytes()).hexdigest() != LINKER_SHA256:
        raise SystemExit("DENIED: historical linker identity differs")
    spec = importlib.util.spec_from_file_location("rfx_historical_fixture", linker)
    rfx = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = rfx
    spec.loader.exec_module(rfx)
    if rfx.HEADER != HISTORICAL_HEADER:
        raise SystemExit("DENIED: historical header differs")
    # Select exactly one version, never infer the accepted header from the input.
    # All original parser, relocation and object/verdict checks remain in force.
    rfx.HEADER = CANDIDATE_HEADER
    if not 0 < obj.stat().st_size < 8 * 1024 * 1024:
        raise SystemExit("DENIED: candidate object size")
    if not 0 < verdict.stat().st_size < 16 * 1024 * 1024:
        raise SystemExit("DENIED: candidate verdict size")
    items, _ = rfx.parse(obj.read_bytes())
    reference = rfx.elf_functions(verdict.read_bytes())
    image, _ = rfx.link(items, reference, ROOTS)
    if len(image) != 83 or hashlib.sha256(image).hexdigest() != IMAGE_SHA256:
        raise SystemExit("DENIED: exact machine image changed; new proof required")
    # Use the original writer for the development manifest; no code is executed.
    rfx.write_image(obj, verdict, out, ROOTS)
    print("[PASS] Pinned candidate object header and exact historical image")
    print("Development compatibility evidence only; NOT authorized for execution.")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, UnicodeError) as e:
        raise SystemExit("DENIED: " + str(e))
