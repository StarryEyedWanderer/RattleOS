"""Restricted direct-object layouts and exact-byte model specialization for RFX-2.

The historic linker and source proof are unchanged. No candidate verdict is run.
The two layouts have fixed, reviewed offsets and no runtime except the trap.
"""
import hashlib
import importlib.util
import re
import sys
from pathlib import Path

ROOTS = ("boundedcore::bounded", "boundedcore::lower", "boundedcore::remaining")
LINKER_SHA = "282bd356b49ddff63e11c50f8a32e164a5446af95727466e6c151adf45f36579"
MODEL_SHA = "03adfefc471979af0f965a251cadfb110588f6a87e8b6b33be313defa0332977"
MODEL_B_SHA = "b7c80bcb83152b9fa89f19432a4f2134a12090ff81d1158dd02bc8d499555a81"
IMAGE_A_SHA = "7fa86b189c684ed1099cbc4e32f0d184d12589194c7892748fa02fed11e9bc6d"
IMAGE_B_SHA = "63f0e3a5b5f368d7ebf977c3590d757e58d4e5a81a24100a4c364495e53970cd"
OFFSETS_A = (0, 48, 64)
OFFSETS_B = (0, 64, 48)


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def load_linker(path, candidate=True):
    require(digest(path.read_bytes()) == LINKER_SHA, "RFX linker identity changed")
    spec = importlib.util.spec_from_file_location("milestone16_historical_rfx", path)
    rfx = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = rfx
    spec.loader.exec_module(rfx)
    require(rfx.HEADER == b"rattle 178810e5606b0129 object\n", "Unexpected historic header")
    if candidate:
        rfx.HEADER = b"rattle b742238308a7295c object\n"
    return rfx


def direct_images(linker, obj, verdict, candidate=True):
    rfx = load_linker(linker, candidate)
    items, _ = rfx.parse(obj.read_bytes())
    reference = rfx.elf_functions(verdict.read_bytes())
    # Original linker checks the entire reachable graph and verifies every
    # relocated function at its independently checked verdict address.
    a, manifest = rfx.link(items, reference, ROOTS)
    require(len(a) == 83 and digest(a) == IMAGE_A_SHA and manifest["relocations"] == 3,
            "Original layout drift")
    require(manifest["entries"] == dict(zip(ROOTS, OFFSETS_A)), "Original offsets changed")
    names = {item.name: sym for sym, item in items.items() if sym[0] == 0}
    syms = [names[n] for n in ROOTS]
    offsets = {**dict(zip(syms, OFFSETS_B)), rfx.OVERFLOW: 80}
    b = bytearray(b"\xcc" * 83)
    occupied = set()
    for sym, size in zip(syms + [rfx.OVERFLOW], (45, 13, 15, 3)):
        start = offsets[sym]
        code = rfx.TRAP if sym == rfx.OVERFLOW else rfx.patch(items[sym], offsets)
        require(len(code) == size and 0 <= start <= 83-size, "Invalid layout extent")
        span = set(range(start, start+size))
        require(not span & occupied, "Overlapping image functions")
        occupied |= span
        b[start:start+size] = code
    require(digest(b) == IMAGE_B_SHA, "Alternate layout differs from reviewed proof image")
    return a, bytes(b)


def bytes_line(data):
    return "bytes = " + " ∷ ".join(str(x) for x in data) + " ∷ []"


def replace_once(text, old, new):
    require(text.count(old) == 1, "Unexpected machine proof template: " + old[:80])
    return text.replace(old, new, 1)


def relocated_model(original, a, b):
    # Change exactly the function layout and the two rel32 call operands.
    # All instruction semantics, safety/functional contracts and proof bodies
    # remain those of the checked RFX-P1 model. The verifier checks again.
    require(digest(original.encode()) == MODEL_SHA, "Historical model identity changed")
    require(digest(a) == IMAGE_A_SHA and digest(b) == IMAGE_B_SHA and len(b) == 83, "Unexpected model input")
    text = replace_once(original, bytes_line(a), bytes_line(b))
    for name, old, new in (("call_remaining", 42, 26), ("call_lower", 14, 30)):
        text = replace_once(text, f"encoding {name} = 232 ∷ {old} ∷ 0 ∷ 0 ∷ 0 ∷ []",
                           f"encoding {name} = 232 ∷ {new} ∷ 0 ∷ 0 ∷ 0 ∷ []")
        text = replace_once(text, f"execute {name} s = call_at s {old}",
                           f"execute {name} s = call_at s {new}")
    # Relocate decode equalities as a simultaneous substitution, not a chain.
    def relocate(pc):
        return pc+16 if 48 <= pc < 64 else pc-16 if 64 <= pc < 80 else pc
    text = re.sub(r"(?m)^pub decode_(\d+) : fetch (\d+) ≡ some (\w+)\ndecode_\1 = refl$",
                  lambda m: f"pub decode_{relocate(int(m[1]))} : fetch {relocate(int(m[2]))} ≡ some {m[3]}\ndecode_{relocate(int(m[1]))} = refl", text)
    text = replace_once(text, "initial 48 a b 0 g", "initial 64 a b 0 g")
    text = replace_once(text, "initial 64 a b 0 g))\nremaining_proof", "initial 48 a b 0 g))\nremaining_proof")
    require(digest(text.encode()) == MODEL_B_SHA, "Alternate machine model identity differs")
    return text


def wrong_relocation(model, b):
    bad = bytearray(b)
    bad[18] ^= 1
    return replace_once(model, bytes_line(b), bytes_line(bad))
