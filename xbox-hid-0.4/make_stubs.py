#!/usr/bin/env python3
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parent / "build" / "stubs"
ROOT.mkdir(parents=True, exist_ok=True)

def stub(path, install_name):
    p = install_name.encode() + b"\0"
    padded = p + b"\0" * (-len(p) % 4)
    cmd_size = 24 + len(padded)
    id_dylib = struct.pack("<IIIIII", 0xD, cmd_size, 24, 2, 0x10000, 0x10000) + padded
    symtab = struct.pack("<IIIIII", 0x2, 24, 0, 0, 0, 0)
    dysym = struct.pack("<II", 0xB, 80) + b"\0" * 72
    header = struct.pack("<IiiIIII", 0xFEEDFACE, 12, 9, 6, 3, len(id_dylib) + len(symtab) + len(dysym), 0)
    data = header + id_dylib + symtab + dysym
    data += b"\0" * (-len(data) % 4096)
    path.write_bytes(data)

stub(ROOT / "UIKit.dylib", "/System/Library/Frameworks/UIKit.framework/UIKit")
stub(ROOT / "Foundation.dylib", "/System/Library/Frameworks/Foundation.framework/Foundation")
stub(ROOT / "CoreFoundation.dylib", "/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
stub(ROOT / "libobjc.dylib", "/usr/lib/libobjc.A.dylib")
stub(ROOT / "libSystem.dylib", "/usr/lib/libSystem.B.dylib")
