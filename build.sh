#!/bin/sh
set -e
cd "$(dirname "$0")"

XCODE_ROOT="/Applications/Xcode.app/Contents/Developer"
if [ ! -d "$XCODE_ROOT" ]; then
  echo "Xcode is required to build this package." >&2
  exit 1
fi

SDK="$XCODE_ROOT/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk"
CLANG="$XCODE_ROOT/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang"
LD="$XCODE_ROOT/Toolchains/XcodeDefault.xctoolchain/usr/bin/ld"
INSTALL_NAME_TOOL="$XCODE_ROOT/Toolchains/XcodeDefault.xctoolchain/usr/bin/install_name_tool"

mkdir -p build/stubs
mkdir -p deb/Library/MobileSubstrate/DynamicLibraries
mkdir -p dist

"$CLANG" -c \
  -isysroot "$SDK" \
  -target armv7-apple-ios8.4.0 \
  -fobjc-arc \
  -x objective-c++ \
  -std=gnu++11 \
  -Wno-deprecated-declarations \
  -Wno-macro-redefined \
  -Iinclude \
  src/FocusRemote.mm \
  -o build/FocusRemote.o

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

"$LD" -dylib \
  -arch armv7 \
  -ios_version_min 8.4 \
  -undefined dynamic_lookup \
  -syslibroot "$SDK" \
  -o build/FocusRemote.dylib \
  build/FocusRemote.o \
  -Lbuild/stubs \
  -lSystem

"$INSTALL_NAME_TOOL" -id \
  /Library/MobileSubstrate/DynamicLibraries/FocusRemote.dylib \
  build/FocusRemote.dylib

python3 adhoc_sign.py build/FocusRemote.dylib

cp build/FocusRemote.dylib \
  deb/Library/MobileSubstrate/DynamicLibraries/FocusRemote.dylib

python3 package.py

echo "Build complete:"
ls -lh dist/*.deb
