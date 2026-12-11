"""Inspect an app binary inside a .deb: linked frameworks and entitlements.

Used to answer "why does MTLCreateSystemDefaultDevice return nil" without
guessing: first check whether Metal.framework is actually in the load commands
and what the code signature says.
"""

import plistlib
import struct
import sys

sys.path.insert(0, "Scripts")
from verify_package import read_ar, load_tar  # noqa: E402

LC_LOAD_DYLIB = 0xC
LC_LOAD_WEAK_DYLIB = 0x8000001C
LC_CODE_SIGNATURE = 0x1D
CSSLOT_ENTITLEMENTS = 5


def app_binary(deb, suffix):
    members = read_ar(deb)
    data = [n for n in members if n.startswith("data.tar")][0]
    with load_tar(members[data]) as tar:
        for entry in tar.getmembers():
            if entry.name.endswith(suffix):
                return tar.extractfile(entry).read()
    raise SystemExit(f"{suffix} not found in {deb}")


def main(deb, suffix):
    blob = app_binary(deb, suffix)
    print(f"{suffix}: {len(blob):,} bytes")

    magic = struct.unpack("<I", blob[0:4])[0]
    if magic != 0xFEEDFACF:
        raise SystemExit(f"not a 64-bit little-endian Mach-O: {magic:#x}")

    ncmds = struct.unpack("<I", blob[16:20])[0]
    off = 32
    dylibs = []
    sig = None
    for _ in range(ncmds):
        cmd, size = struct.unpack("<II", blob[off:off + 8])
        if cmd in (LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB):
            nameoff = struct.unpack("<I", blob[off + 8:off + 12])[0]
            name = blob[off + nameoff:off + size].split(b"\x00")[0].decode("utf-8", "replace")
            dylibs.append(("weak" if cmd == LC_LOAD_WEAK_DYLIB else "load", name))
        elif cmd == LC_CODE_SIGNATURE:
            sig = struct.unpack("<II", blob[off + 8:off + 16])
        if size < 8:
            break
        off += size

    print("\n=== linked libraries ===")
    for kind, name in dylibs:
        print(f"  {kind:5} {name}")

    metal = [n for _, n in dylibs if "Metal" in n]
    print(f"\nMetal.framework linked: {bool(metal)} {metal}")

    print("\n=== entitlements ===")
    if not sig:
        print("  no LC_CODE_SIGNATURE")
        return
    dataoff, datasize = sig
    sb = blob[dataoff:dataoff + datasize]
    count = struct.unpack(">I", sb[8:12])[0]
    found = False
    for i in range(count):
        btype, boff = struct.unpack(">II", sb[12 + i * 8:20 + i * 8])
        if btype == CSSLOT_ENTITLEMENTS:
            length = struct.unpack(">I", sb[boff + 4:boff + 8])[0]
            raw = sb[boff + 8:boff + length]
            found = True
            try:
                ents = plistlib.loads(raw)
                for k in sorted(ents):
                    print(f"  {k} = {ents[k]!r}")
            except Exception as exc:  # noqa: BLE001
                print(f"  unparsable: {exc}")
    if not found:
        print("  signature carries NO entitlements blob")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else ".app/OriginLiquidEditor")
