#!/usr/bin/env python3
"""Static verifier for an OriginLiquid .deb.

Checks the things that have actually broken during development, so the package
is never handed to a device on trust:

  * control archive parses and carries every expected field
  * maintainer scripts exist and are executable (0755)
  * the preference bundle is complete (Info.plist + binary + Root.plist)
  * Root.plist is XML-parseable and every `defaults` domain matches the code
  * every Mach-O binary carries LC_CODE_SIGNATURE

Pure standard library; runs on Windows/Linux without `ar`, `dpkg` or `ldid`.
"""

import io
import os
import plistlib
import struct
import sys
import tarfile
import zlib

# ---------------------------------------------------------------- ar reader

AR_MAGIC = b"!<arch>\n"


def read_ar(path):
    """Return {name: bytes} for a System V / GNU / BSD ar archive."""
    with open(path, "rb") as fh:
        blob = fh.read()
    if not blob.startswith(AR_MAGIC):
        raise SystemExit(f"{path}: not an ar archive")

    out = {}
    pos = len(AR_MAGIC)
    while pos + 60 <= len(blob):
        header = blob[pos:pos + 60]
        name = header[0:16].decode("utf-8", "replace").rstrip()
        try:
            size = int(header[48:58].decode("ascii").strip() or 0)
        except ValueError:
            break
        data = blob[pos + 60:pos + 60 + size]
        pos += 60 + size
        if pos % 2:
            pos += 1

        if name in ("/", "//", "__.SYMDEF", "__.SYMDEF SORTED"):
            continue
        if name.startswith("#1/"):  # BSD long name
            nlen = int(name[3:])
            name = data[:nlen].decode("utf-8", "replace").rstrip("\x00")
            data = data[nlen:]
        out[name] = data
    return out


# ------------------------------------------------------------ Mach-O check

LC_CODE_SIGNATURE = 0x1D


def macho_has_code_signature(blob):
    """True if a thin or fat Mach-O contains an LC_CODE_SIGNATURE load command."""
    if len(blob) < 32:
        return False, "too small to be Mach-O"

    magic = struct.unpack(">I", blob[0:4])[0]
    if magic in (0xCAFEBABE, 0xCAFEBABF):
        # Universal binary: walk the fat_arch table and check each slice.
        nfat = struct.unpack(">I", blob[4:8])[0]
        if magic == 0xCAFEBABE:
            entry = 20
            is64 = False
        else:
            entry = 32
            is64 = True
        results = []
        for i in range(nfat):
            off = 8 + i * entry
            if off + entry > len(blob):
                break
            if is64:
                _, _, slice_off, slice_size = struct.unpack(">iiQQ", blob[off:off + 24])
            else:
                _, _, slice_off, slice_size = struct.unpack(">iiII", blob[off:off + 16])
            ok, _ = macho_has_code_signature(blob[slice_off:slice_off + slice_size])
            results.append(ok)
        return (all(results) if results else False), f"fat x{len(results)}"

    # Thin Mach-O, either byte order.
    for endian in ("<", ">"):
        m = struct.unpack(endian + "I", blob[0:4])[0]
        if m in (0xFEEDFACE, 0xFEEDFACF):
            is64 = m == 0xFEEDFACF
            ncmds = struct.unpack(endian + "I", blob[16:20])[0]
            header_size = 32 if is64 else 28
            off = header_size
            for _ in range(ncmds):
                if off + 8 > len(blob):
                    break
                cmd, cmdsize = struct.unpack(endian + "II", blob[off:off + 8])
                if cmd == LC_CODE_SIGNATURE:
                    return True, "thin"
                if cmdsize < 8:
                    break
                off += cmdsize
            return False, "thin, no LC_CODE_SIGNATURE"
    return False, f"unknown magic 0x{magic:08x}"


# ------------------------------------------------------------------ helpers

OK = "  ok   "
BAD = "  FAIL "
WARN = "  warn "


class Report:
    def __init__(self):
        self.failures = 0
        self.warnings = 0

    def ok(self, msg):
        print(OK + msg)

    def fail(self, msg):
        self.failures += 1
        print(BAD + msg)

    def warn(self, msg):
        self.warnings += 1
        print(WARN + msg)


def load_tar(data):
    return tarfile.open(fileobj=io.BytesIO(data), mode="r:*")


def strip_dot(name):
    return name[2:] if name.startswith("./") else name


# --------------------------------------------------------------------- main

EXPECTED_CONTROL = ["Package", "Name", "Version", "Architecture", "Description"]

# Keys the preference bundle may set. `homeScreen` is intentionally absent from
# Root.plist because the home-screen layer is not implemented yet.
KNOWN_KEYS = {
    "enabled", "lockScreen", "homeScreen", "motion", "touch", "adaptiveFPS",
    "idleFreeze", "respectLowPower", "debugLogging", "experimentalLockScreen",
    "profile", "motionSensitivity", "effectIntensity", "refraction", "damping",
}


def main(argv):
    if len(argv) != 2:
        raise SystemExit("usage: verify_package.py <package.deb>")

    deb_path = argv[1]
    rep = Report()
    print(f"verifying {os.path.basename(deb_path)}")
    print(f"  size {os.path.getsize(deb_path):,} bytes\n")

    members = read_ar(deb_path)
    print("ar members:", ", ".join(sorted(members)))

    if "debian-binary" not in members:
        rep.fail("missing debian-binary member")
    elif not members["debian-binary"].startswith(b"2.0"):
        rep.fail(f"unexpected deb format version {members['debian-binary']!r}")
    else:
        rep.ok("debian-binary 2.0")

    # dpkg accepts control.tar.gz / .xz / .lzma / .bz2 / uncompressed; Theos emits
    # data.tar.lzma, so match the prefix instead of hard-coding a suffix.
    def member_for(prefix):
        for name in members:
            if name.startswith(prefix):
                return name
        return None

    control_member = member_for("control.tar")
    data_member = member_for("data.tar")
    if not control_member:
        rep.fail("missing control.tar* member")
    if not data_member:
        rep.fail("missing data.tar* member")
    if rep.failures:
        return 1
    print(f"  control archive: {control_member}")
    print(f"  data archive:    {data_member}")

    # ---- control archive
    print("\n[control]")
    with load_tar(members[control_member]) as ctl:
        raw_names = ctl.getnames()
        names = [strip_dot(n) for n in raw_names]
        by_base = {os.path.basename(strip_dot(r)): r for r in raw_names}
        control_txt = None
        if "control" in by_base:
            control_txt = ctl.extractfile(by_base["control"]).read().decode("utf-8", "replace")
        if control_txt is None:
            rep.fail("control file not found")
            return 1

        fields = {}
        for line in control_txt.splitlines():
            if ":" in line and not line.startswith(" "):
                k, _, v = line.partition(":")
                fields[k.strip()] = v.strip()
        for key in EXPECTED_CONTROL:
            if key in fields:
                rep.ok(f"{key}: {fields[key]}")
            else:
                rep.fail(f"control missing field {key}")

        pkg = fields.get("Package", "")
        ver = fields.get("Version", "")
        arch = fields.get("Architecture", "")
        expected_deb = f"{pkg}_{ver}_{arch}.deb"
        if os.path.basename(deb_path) != expected_deb:
            rep.warn(f"filename mismatch, expected {expected_deb}")
        else:
            rep.ok(f"filename matches {expected_deb}")

        if "rootless" not in (fields.get("Description", "") + control_txt).lower():
            # not an error, just a nudge
            pass

        for script in ("preinst", "postinst", "prerm", "postrm"):
            hit = by_base.get(script)
            if not hit:
                rep.warn(f"no {script} maintainer script")
                continue
            info = ctl.getmember(hit)
            mode = info.mode & 0o777
            if mode & 0o111:
                rep.ok(f"{script} executable (0{mode:o}, {info.size} bytes)")
            else:
                rep.fail(f"{script} not executable (0{mode:o}) - dpkg will ignore it")

    # ---- data archive
    print("\n[data]")
    with load_tar(members[data_member]) as dat:
        entries = [(strip_dot(m.name), m) for m in dat.getmembers()]
        files = [n for n, m in entries if m.isfile()]
        dirs = [n for n, m in entries if m.isdir()]
        print(f"  {len(files)} files, {len(dirs)} directories")

        for n in sorted(files):
            print(f"    {n}")

        def find(pred):
            return [n for n in files if pred(n)]

        # layout sanity: rootless everything lives under var/jb
        outside = [n for n in files if not n.startswith("var/jb/")]
        if outside:
            rep.fail(f"files outside var/jb: {outside[:5]}")
        else:
            rep.ok("all payload under var/jb (rootless layout)")

        # tweak dylib
        dylibs = find(lambda n: n.endswith("OriginLiquid.dylib"))
        if dylibs:
            rep.ok(f"tweak dylib: {dylibs[0]}")
        else:
            rep.fail("OriginLiquid.dylib missing")

        # filter plist for the tweak
        filters = find(lambda n: n.endswith("OriginLiquid.plist") and "MobileSubstrate" in n)
        if filters:
            rep.ok(f"injection filter: {filters[0]}")
        else:
            rep.warn("no MobileSubstrate filter plist found")

        # preference bundle
        bundle = "var/jb/Library/PreferenceBundles/OriginLiquidPrefs.bundle"
        need = ["Info.plist", "OriginLiquidPrefs", "Root.plist"]
        present = {os.path.basename(n): n for n in files if n.startswith(bundle + "/")}
        missing = [x for x in need if x not in present]
        if missing:
            rep.fail(f"preference bundle missing {missing}")
        else:
            rep.ok("preference bundle complete (Info.plist, binary, Root.plist)")

        # companion app
        app_plist = find(lambda n: n.endswith(".app/Info.plist"))
        if app_plist:
            rep.ok(f"companion app: {os.path.dirname(app_plist[0])}")
        else:
            rep.warn("companion app Info.plist not found")

        icons = find(lambda n: "/AppIcon" in n)
        if icons:
            rep.ok(f"{len(icons)} app icon(s)")
        else:
            rep.warn("no AppIcon files - icon will be the generic placeholder")

        # ---- signature check on every Mach-O
        print("\n[signatures]")
        binaries = []
        for name in files:
            if name.endswith(".dylib"):
                binaries.append(name)
                continue
            parts = name.split("/")
            if len(parts) >= 2 and parts[-2].endswith(".app") and parts[-1] == parts[-2][:-4]:
                binaries.append(name)          # Foo.app/Foo
                continue
            if parts[-1] == "OriginLiquidPrefs":
                binaries.append(name)          # preference bundle executable
        if not binaries:
            rep.fail("no Mach-O binaries found")
        for name in binaries:
            blob = dat.extractfile(name).read()
            ok, why = macho_has_code_signature(blob)
            if ok:
                rep.ok(f"{name} ({len(blob):,} B) signed")
            else:
                rep.fail(f"{name} not signed ({why})")

        # ---- Root.plist deep check
        print("\n[root.plist]")
        root_name = f"{bundle}/Root.plist"
        if root_name in files:
            raw = dat.extractfile(root_name).read()
            try:
                pl = plistlib.loads(raw)
                rep.ok(f"parses as plist ({len(raw)} bytes)")
            except Exception as exc:  # noqa: BLE001
                rep.fail(f"unparseable: {exc}")
                pl = None
            if pl is not None:
                # PreferenceLoader bundles use "items"; older plists use
                # "specifiers". PSListController accepts either.
                specifiers = pl.get("items") or pl.get("specifiers") or []
                domains, keys, groups = set(), set(), 0
                for spec in specifiers:
                    t = spec.get("cell") or spec.get("type") or ""
                    if t == "PSGroupSpecifier":
                        groups += 1
                        continue
                    if spec.get("defaults"):
                        domains.add(spec["defaults"])
                    if spec.get("key"):
                        keys.add(spec["key"])
                rep.ok(f"{len(specifiers)} specifiers ({groups} groups, {len(keys)} keys)")
                if domains == {"com.originliquid.tweak"}:
                    rep.ok("all cells write to com.originliquid.tweak")
                else:
                    rep.fail(f"unexpected defaults domains: {sorted(domains)}")
                unknown = keys - KNOWN_KEYS
                if unknown:
                    rep.fail(f"keys not in code: {sorted(unknown)}")
                else:
                    rep.ok("every key exists in OLConfiguration")
                missing_keys = KNOWN_KEYS - keys - {"homeScreen"}
                if missing_keys:
                    rep.warn(f"known keys not exposed: {sorted(missing_keys)}")

    print()
    if rep.failures:
        print(f"RESULT: {rep.failures} failure(s), {rep.warnings} warning(s)")
        return 1
    print(f"RESULT: all checks passed ({rep.warnings} warning(s))")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
