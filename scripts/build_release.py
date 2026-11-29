#!/usr/bin/env python3
"""
Builds the ready-to-use `PrismaLux-1.21.11.zip` shaderpack archive at the
repository root so players can drop it straight into `.minecraft/shaderpacks/`.
"""

import os
import zipfile

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_ZIP = os.path.join(REPO_ROOT, "PrismaLux-1.21.11.zip")

INCLUDE_FILES = ["pack.mcmeta", "LICENSE", "README.md"]
INCLUDE_DIRS = ["shaders"]


def main() -> None:
    entries = []
    for fname in INCLUDE_FILES:
        full = os.path.join(REPO_ROOT, fname)
        if os.path.isfile(full):
            entries.append((full, fname))

    for dname in INCLUDE_DIRS:
        root_dir = os.path.join(REPO_ROOT, dname)
        for cur, dirs, files in os.walk(root_dir):
            dirs.sort()
            for fn in sorted(files):
                if fn.startswith(".") or fn.endswith(".pyc"):
                    continue
                full = os.path.join(cur, fn)
                rel = os.path.relpath(full, REPO_ROOT).replace(os.sep, "/")
                entries.append((full, rel))

    with zipfile.ZipFile(OUT_ZIP, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for full, rel in entries:
            zi = zipfile.ZipInfo(rel, date_time=(2026, 1, 1, 0, 0, 0))
            zi.compress_type = zipfile.ZIP_DEFLATED
            zi.external_attr = 0o644 << 16
            with open(full, "rb") as f:
                zf.writestr(zi, f.read())

    size_kb = os.path.getsize(OUT_ZIP) / 1024.0
    print(f"[OK] Built PrismaLux-1.21.11.zip ({len(entries)} files, {size_kb:.1f} KB)")


if __name__ == "__main__":
    main()
