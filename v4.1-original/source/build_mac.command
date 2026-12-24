#!/bin/sh
set -e
cd "$(dirname "$0")"

LD=/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/ld
CLANG=/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang
SDK=/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk

mkdir -p build/stubs

echo "[1/3] compile armv7..."
clang -c -isysroot "$SDK" -target armv7-apple-ios8.4.0 -fobjc-arc -x objective-c++ -std=gnu++11 \
  -Wno-deprecated-declarations -Wno-macro-redefined -Iinclude FocusRemote.mm -o build/FocusRemote.o
clang -c -isysroot "$SDK" -target armv7-apple-ios8.4.0 -fobjc-arc -x objective-c++ -std=gnu++11 \
  -Wno-deprecated-declarations -Wno-macro-redefined -Iinclude FocusTouch.mm -o build/FocusTouch.o

echo "[2/3] link dylibs..."
python3 - <<'PY'
import struct
from pathlib import Path
p = b"/usr/lib/libSystem.B.dylib\x00"
padded = p + b"\0" * (-len(p) % 4)
cmd_size = 24 + len(padded)
id_dylib = struct.pack("<IIIIII", 0xd, cmd_size, 24, 2, 0x10000, 0x10000) + padded
symtab = struct.pack("<IIIIII", 0x2, 24, 0, 0, 0, 0)
dysym = struct.pack("<II", 0xb, 80) + b"\0" * 72
header = struct.pack("<IiiIIII", 0xfeedface, 12, 9, 6, 3, len(id_dylib) + len(symtab) + len(dysym), 0)
data = header + id_dylib + symtab + dysym
data += b"\0" * (4096 - (len(data) % 4096) if len(data) % 4096 else 0)
Path("build/stubs/libSystem.dylib").write_bytes(data)
PY

"$LD" -dylib -arch armv7 -ios_version_min 8.4 -undefined dynamic_lookup \
  -syslibroot "$SDK" \
  -o build/FocusRemote.dylib build/FocusRemote.o -Lbuild/stubs -lSystem
install_name_tool -id /Library/MobileSubstrate/DynamicLibraries/FocusRemote.dylib build/FocusRemote.dylib
"$LD" -dylib -arch armv7 -ios_version_min 8.4 -undefined dynamic_lookup \
  -syslibroot "$SDK" \
  -o build/FocusTouch.dylib build/FocusTouch.o -Lbuild/stubs -lSystem
install_name_tool -id /Library/MobileSubstrate/DynamicLibraries/FocusTouch.dylib build/FocusTouch.dylib

echo "[2.5/3] ad-hoc codesign..."
python3 adhoc_sign.py build/FocusRemote.dylib
python3 adhoc_sign.py build/FocusTouch.dylib

echo "[3/3] package deb..."
cp build/FocusRemote.dylib build/FocusTouch.dylib deb/Library/MobileSubstrate/DynamicLibraries/
python3 package.py

echo "DONE"
ls -la packages/*.deb
