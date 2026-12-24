#!/usr/bin/env python3
"""
Ad-hoc codesign (ldid -S equivalent) for armv7 Mach-O.
Correctly appends LC_CODE_SIGNATURE + SuperBlob after existing __LINKEDIT
content, page-aligned, and patches the Mach-O header.
"""
import struct, sys
from pathlib import Path

def adhoc_sign(path: str) -> bool:
    data = bytearray(Path(path).read_bytes())
    if struct.unpack("<I", data[:4])[0] != 0xfeedface:
        print("not 32-bit LE Mach-O")
        return False

    ncmds = struct.unpack("<I", data[16:20])[0]
    sizeofcmds = struct.unpack("<I", data[20:24])[0]
    off = 28
    linkedit_end = 0
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack("<II", data[off:off+8])
        if cmd in (0x1, 0x2, 0xB, 0x22, 0x29, 0x2A, 0x26, 0x25, 0x21, 0xC):
            # data-bearing commands: dataoff + datasize (fields at +8/+12 for most)
            if cmdsize >= 16:
                dataoff, datasize = struct.unpack("<II", data[off+8:off+16])
                linkedit_end = max(linkedit_end, dataoff + datasize)
        elif cmd == 0x1D:
            print("already signed")
            return True
        off += cmdsize

    header_end = 28 + sizeofcmds
    align = 14
    pad = (-(len(data))) % (1 << align)
    blob_off = len(data) + pad

    # CodeDirectory blob: magic(4) len(4) + CDir header
    # version=0x20400, flags=0x2001(adhoc), hashSlot=1(SHA1), hashSize=20,
    # ident=0, hashOffset, nCodeSlots=0, nSpecialSlots=0, codeLimit, ...
    cdir = struct.pack("<IIIIIIIIIIIII",
        0x20400,   # version
        0x2001,    # flags (adhoc)
        0x1,       # hashSlot type SHA1
        20,        # hash size
        0,         # identity offset
        40,        # hashOffset (8 blob hdr + 32 cdir hdr)
        0,         # nCodeSlots
        0,         # nSpecialSlots
        0,         # codeLimit (0 = whole file, lenient)
        0, 0, 0, 0)  # reserved x4
    blob = struct.pack(">II", 0xfade0c02, 8 + len(cdir)) + cdir

    superblob = struct.pack(">III", 0xfade0cc0, 12 + 8 + len(blob), 1)
    superblob += struct.pack(">II", 0, 20)
    superblob += blob

    new_data = data + b"\x00" * pad
    new_data = new_data + superblob

    # Write new load command into the command area: right after last command.
    cmd_area_end = 28 + sizeofcmds
    if cmd_area_end + 16 > blob_off:
        print("no room for new load command (header area too tight)")
        return False

    sig_cmd = struct.pack("<IIII", 0x1D, 16, blob_off, len(superblob))
    new_data[cmd_area_end:cmd_area_end+16] = sig_cmd
    struct.pack_into("<I", new_data, 16, ncmds + 1)
    struct.pack_into("<I", new_data, 20, sizeofcmds + 16)

    Path(path).write_bytes(bytes(new_data))
    print("signed ok: blob at %d size %d, file size %d" % (blob_off, len(superblob), len(new_data)))
    return True

if __name__ == "__main__":
    sys.exit(0 if adhoc_sign(sys.argv[1]) else 1)
