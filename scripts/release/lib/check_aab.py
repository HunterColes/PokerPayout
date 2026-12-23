#!/usr/bin/env python3
"""Checks a Google Play bundle (.aab) before it goes anywhere: the standard library only.

    check_aab.py <bundle.aab> --id ID --version NAME --code N --target SDK

Reads the bundle's own manifest (AAPT2's protobuf XML) for the application ID, the version, the target
SDK, the permissions and the debuggable flag, and looks inside for the licences, donation links (Google
Play takes none) and native code that isn't aligned for 16 KB pages. Prints one line per check; exits 1
if any fails.
"""

import argparse
import re
import struct
import sys
import zipfile

ANDROID = "http://schemas.android.com/apk/res/android"
LICENCES = ("MIT-PokerPayout.txt", "Apache-2.0.txt", "OFL-BarlowCondensed.txt")
DONATIONS = re.compile(rb"liberapay|buymeacoffee|ko-fi\.com|patreon|paypal\.|github\.com/sponsors|bitcoin:", re.I)
PERMISSIONS = {
    "android.permission.POST_NOTIFICATIONS",
    "android.permission.FOREGROUND_SERVICE",
    "android.permission.FOREGROUND_SERVICE_SPECIAL_USE",
    "android.permission.WAKE_LOCK",
    "android.permission.VIBRATE",
}
PAGE_16K = 16384


def varint(data, at):
    value = shift = 0
    while True:
        byte = data[at]
        at += 1
        value |= (byte & 0x7F) << shift
        if not byte & 0x80:
            return value, at
        shift += 7


def fields(data):
    """Every (field number, value) of one protobuf message; a nested message is its bytes."""
    at = 0
    while at < len(data):
        key, at = varint(data, at)
        number, wire = key >> 3, key & 7
        if wire == 0:
            value, at = varint(data, at)
        elif wire == 2:
            size, at = varint(data, at)
            value, at = data[at:at + size], at + size
        elif wire in (1, 5):
            size = 8 if wire == 1 else 4
            value, at = data[at:at + size], at + size
        else:
            raise ValueError("unexpected protobuf wire type %d" % wire)
        yield number, value


def elements(node, found):
    """Every element under an XmlNode (aapt2's Resources.proto) as (tag, {attribute: value})."""
    for number, element in fields(node):
        if number != 1:  # XmlNode.element
            continue
        tag, attributes, children = "", {}, []
        for field, value in fields(element):
            if field == 3:  # name
                tag = value.decode()
            elif field == 4:  # attribute: namespace_uri 1, name 2, value 3
                parts = {n: v for n, v in fields(value) if n in (1, 2, 3)}
                prefix = "android:" if parts.get(1, b"").decode() == ANDROID else ""
                attributes[prefix + parts.get(2, b"").decode()] = parts.get(3, b"").decode()
            elif field == 5:  # child
                children.append(value)
        found.append((tag, attributes))
        for child in children:
            elements(child, found)
    return found


def load_alignment(library):
    """The smallest alignment of a 64-bit ELF library's LOAD segments, or None if it isn't one."""
    if library[:5] != b"\x7fELF\x02":
        return None
    offset, = struct.unpack_from("<Q", library, 32)
    size, count = struct.unpack_from("<HH", library, 54)
    headers = [struct.unpack_from("<IIQQQQQQ", library, offset + i * size) for i in range(count)]
    return min(header[7] for header in headers if header[0] == 1)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("bundle")
    for name in ("--id", "--version", "--code", "--target"):
        parser.add_argument(name, required=True)
    args = parser.parse_args()
    failed = []

    def check(name, good, detail):
        print("  %s %-15s %s" % ("✔" if good else "✘", name, detail))
        if not good:
            failed.append(name)

    with zipfile.ZipFile(args.bundle) as bundle:
        names = bundle.namelist()
        manifest = elements(bundle.read("base/manifest/AndroidManifest.xml"), [])
        root = next(a for tag, a in manifest if tag == "manifest")
        app = next(a for tag, a in manifest if tag == "application")
        sdk = next(a for tag, a in manifest if tag == "uses-sdk")
        asked = {a.get("android:name") for tag, a in manifest if tag.startswith("uses-permission")}
        own = {p for p in asked if p.startswith(args.id + ".")}  # androidx's private receiver permission

        check("id", root.get("package") == args.id, root.get("package"))
        version = "%s (%s)" % (root.get("android:versionName"), root.get("android:versionCode"))
        check("version", version == "%s (%s)" % (args.version, args.code), version)
        check("target", sdk.get("android:targetSdkVersion") == args.target, "SDK %s" % sdk.get("android:targetSdkVersion"))
        check("debuggable", app.get("android:debuggable", "false") != "true", app.get("android:debuggable", "no"))
        extra = sorted(asked - own - PERMISSIONS)
        check("permissions", not extra, "only the expected %d" % len(PERMISSIONS) if not extra else "unexpected: " + ", ".join(extra))

        missing = [n for n in LICENCES if "base/assets/licenses/" + n not in names]
        check("licences", not missing, ", ".join(missing) + " missing" if missing else "all %d texts" % len(LICENCES))
        code = [n for n in names if n.endswith((".dex", ".pb")) or n.startswith(("base/res/", "base/assets/"))]
        links = [n for n in code if DONATIONS.search(bundle.read(n))]
        check("donations", not links, "a donation link in " + ", ".join(links) if links else "no links")
        small = [n for n in names if n.endswith(".so") and (load_alignment(bundle.read(n)) or PAGE_16K) < PAGE_16K]
        check("16 KB pages", not small, "not aligned: " + ", ".join(small) if small else "native code aligned")
        check("mapping", any(n.endswith("proguard.map") for n in names), "R8's mapping is in the bundle")
        signatures = [n for n in names if re.match(r"META-INF/.*\.(RSA|EC|DSA)$", n)]
        check("signature", not signatures, "signed: " + ", ".join(signatures) if signatures else "unsigned, as built")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
