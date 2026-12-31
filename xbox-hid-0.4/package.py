#!/usr/bin/env python3
import hashlib
import io
import os
import shutil
import subprocess
import tarfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
STAGE = ROOT / "build" / "deb"
OUT = ROOT / "GBAXboxHID_0.4-1_iphoneos-arm.deb"
DYLIB = ROOT / "build" / "GBAXboxHID.dylib"

def run(*args):
    subprocess.run(args, check=True)

def main():
    shutil.rmtree(STAGE, ignore_errors=True)
    (STAGE / "DEBIAN").mkdir(parents=True)
    (STAGE / "Library" / "MobileSubstrate" / "DynamicLibraries").mkdir(parents=True)

    shutil.copyfile(ROOT / "DEBIAN" / "control", STAGE / "DEBIAN" / "control")
    shutil.copyfile(ROOT / "GBAXboxHID.plist", STAGE / "Library" / "MobileSubstrate" / "DynamicLibraries" / "GBAXboxHID.plist")
    shutil.copyfile(DYLIB, STAGE / "Library" / "MobileSubstrate" / "DynamicLibraries" / "GBAXboxHID.dylib")
    run("ldid", "-S", str(STAGE / "Library" / "MobileSubstrate" / "DynamicLibraries" / "GBAXboxHID.dylib"))

    def tar_gz(path, base):
        buf = io.BytesIO()
        with tarfile.open(fileobj=buf, mode="w:gz", format=tarfile.GNU_FORMAT) as tf:
            for item in sorted(path.rglob("*")):
                arcname = "./" + item.relative_to(base).as_posix()
                ti = tf.gettarinfo(str(item), arcname=arcname)
                ti.uid = ti.gid = 0
                ti.uname = ti.gname = "root"
                if item.is_dir():
                    ti.mode = 0o755
                    tf.addfile(ti)
                else:
                    ti.mode = 0o755 if os.access(item, os.X_OK) else 0o644
                    with item.open("rb") as f:
                        tf.addfile(ti, f)
        return buf.getvalue()

    def member(name, data):
        header = (name.ljust(16) + "0".ljust(12) + "0".ljust(6) + "0".ljust(6) + "100644".ljust(8) + str(len(data)).ljust(10) + chr(96) + "\n").encode()
        return header + data + (b"\n" if len(data) % 2 else b"")

    control = tar_gz(STAGE / "DEBIAN", STAGE / "DEBIAN")
    data = tar_gz(STAGE / "Library", STAGE)
    deb = b"!<arch>\n" + member("debian-binary", b"2.0\n") + member("control.tar.gz", control) + member("data.tar.gz", data)
    OUT.write_bytes(deb)
    print(OUT)
    print(hashlib.sha256(deb).hexdigest())

if __name__ == "__main__":
    main()
