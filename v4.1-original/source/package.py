#!/usr/bin/env python3
import io, tarfile
from pathlib import Path

ROOT = Path(__file__).parent
DEB_ROOT = ROOT / "deb"

def build_tar_gz(entries):
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz", format=tarfile.GNU_FORMAT) as tf:
        for path, arcname in entries:
            ti = tf.gettarinfo(str(path), arcname=arcname)
            ti.uid = ti.gid = 0
            ti.uname = ti.gname = "root"
            if ti.isdir():
                ti.mode = 0o755
                tf.addfile(ti)
            else:
                ti.mode = 0o755 if arcname.endswith(".dylib") else 0o644
                with open(path, "rb") as f:
                    tf.addfile(ti, f)
    return buf.getvalue()

def collect(root: Path, skip_debian: bool):
    out = [(root, ".")]
    import os
    for dirpath, dirnames, filenames in os.walk(root):
        rel_dir = Path(dirpath).relative_to(root)
        if skip_debian and str(rel_dir).startswith("DEBIAN"):
            dirnames[:] = []
            continue
        for d in sorted(dirnames):
            full = Path(dirpath) / d
            rel = (rel_dir / d).as_posix()
            if skip_debian and rel.startswith("DEBIAN"):
                continue
            out.append((full, "./" + rel))
        for f in sorted(filenames):
            full = Path(dirpath) / f
            rel = (rel_dir / f).as_posix()
            if skip_debian and rel.startswith("DEBIAN"):
                continue
            out.append((full, "./" + rel))
    return out

data_gz = build_tar_gz(collect(DEB_ROOT, True))
control_gz = build_tar_gz([(DEB_ROOT / "DEBIAN" / "control", "./control")])

def ar_member(name: str, data: bytes) -> bytes:
    header = (name.ljust(16) + "0".ljust(12) + "0".ljust(6) + "0".ljust(6) + "100644".ljust(8) + str(len(data)).ljust(10) + "`\n").encode()
    return header + data + (b"\n" if len(data) % 2 else b"")

deb = b"!<arch>\n" + ar_member("debian-binary", b"2.0\n") + ar_member("control.tar.gz", control_gz) + ar_member("data.tar.gz", data_gz)
control_text = (DEB_ROOT / "DEBIAN" / "control").read_text()
version = next(line.split(":", 1)[1].strip() for line in control_text.splitlines() if line.startswith("Version:"))
out = ROOT / "packages" / f"com.xboxbridge.focusremote_{version}-1_iphoneos-arm.deb"
out.parent.mkdir(parents=True, exist_ok=True)
out.write_bytes(deb)
print(f"OK {out} ({len(deb)} bytes)")
with tarfile.open(fileobj=io.BytesIO(data_gz)) as t:
    print("data:", t.getnames())
with tarfile.open(fileobj=io.BytesIO(control_gz)) as t:
    print("control:", t.getnames())
