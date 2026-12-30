#!/usr/bin/env python3
"""Verify the historical release. Never overwrite or repack it."""
import hashlib
import io
import subprocess
import tarfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PACKAGE = ROOT / "v4.1-original" / "com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb"
LIB = "Library/MobileSubstrate/DynamicLibraries"
SHA256 = "626b1d5f06b7574f0fe71ae21959c63b1d1cde893f265b7e79ec768562caf616"


def verify_member(name, files):
    data = subprocess.check_output(["ar", "p", str(PACKAGE), name])
    with tarfile.open(fileobj=io.BytesIO(data), mode="r:gz") as archive:
        entries = [e for e in archive if not e.isdir()]
        if sorted(e.name for e in entries) != sorted(files):
            raise SystemExit(f"Unexpected files in {name}")
        for entry in entries:
            if not entry.isfile() or archive.extractfile(entry).read() != files[entry.name].read_bytes():
                raise SystemExit(f"Mismatch: {entry.name}. Do not install local builds.")
            print(f"Byte match: {entry.name}")


if __name__ == "__main__":
    if hashlib.sha256(PACKAGE.read_bytes()).hexdigest() != SHA256:
        raise SystemExit("Original package checksum mismatch")
    verify_member("control.tar.gz", {"./control": ROOT / "deb/DEBIAN/control"})
    verify_member("data.tar.gz", {
        f"./{LIB}/FocusRemote.dylib": ROOT / "build/FocusRemote.dylib",
        f"./{LIB}/FocusRemote.plist": ROOT / "deb" / LIB / "FocusRemote.plist",
    })
    print(f"Verified original archive: {SHA256}")
