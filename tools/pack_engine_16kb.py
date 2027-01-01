"""Copies Godot's Android template with the arm64 libraries inside its two engine packages replaced.

usage: pack_engine_16kb.py <official android_source.zip> <folder with release/ and debug/ libraries> <output zip>
"""

import io
import sys
import zipfile
from pathlib import Path

source, built, output = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])


def swap(aar: bytes, libs: Path) -> bytes:
    wanted = {f"jni/arm64-v8a/{so.name}": so.read_bytes() for so in libs.glob("*.so")}
    out = io.BytesIO()
    with zipfile.ZipFile(io.BytesIO(aar)) as old, zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as new:
        missing = set(wanted) - set(old.namelist())
        assert len(wanted) == 2 and not missing, f"unexpected libraries in {libs}: {sorted(wanted)}"
        for item in old.infolist():
            new.writestr(item, wanted.get(item.filename, old.read(item)), zipfile.ZIP_DEFLATED)
    return out.getvalue()


with zipfile.ZipFile(source) as old, zipfile.ZipFile(output, "w") as new:
    swapped = 0
    for item in old.infolist():
        data = old.read(item)
        for kind in ("release", "debug"):
            if item.filename == f"libs/{kind}/godot-lib.template_{kind}.aar":
                data = swap(data, built / kind / "arm64-v8a")
                swapped += 1
        new.writestr(item, data)
    assert swapped == 2, "the template did not hold both engine packages"
print(f"Wrote {output}")
