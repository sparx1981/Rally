"""Fails unless every 64-bit library in an .apk or .aab is lined up for 16 KB memory pages.

usage: check_16kb.py <app file>
"""

import struct
import sys
import zipfile

bad, checked = [], 0
with zipfile.ZipFile(sys.argv[1]) as app:
    for name in app.namelist():
        if not name.endswith(".so") or ("/arm64-v8a/" not in name and "/x86_64/" not in name):
            continue
        data = app.read(name)
        offset, size, count = struct.unpack_from("<Q", data, 32)[0], *struct.unpack_from("<HH", data, 54)
        for i in range(count):
            header = offset + i * size
            if struct.unpack_from("<I", data, header)[0] == 1 and struct.unpack_from("<Q", data, header + 48)[0] < 16384:
                bad.append(name)
                break
        checked += 1
if bad or not checked:
    print("NOT ready for 16 KB pages:", ", ".join(bad) or "no 64-bit libraries found")
    sys.exit(1)
print(f"16 KB ready: {checked} libraries checked")
