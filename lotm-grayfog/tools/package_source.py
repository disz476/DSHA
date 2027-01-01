#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""打可直接导入 Godot 4.6 的干净源码压缩包（zip 根级即 project.godot）。"""
import os, sys, zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_OUT = os.path.join(os.path.dirname(ROOT), "LordOfMysteriesRPG_Godot4_Source_v1.2.7.zip")

INCLUDE_DIRS = ["assets", "data", "scripts", "scenes", "tests", "tools", "server_reference"]
INCLUDE_FILES = [
    "project.godot", "export_presets.cfg", "icon.svg", ".gitignore",
    "README.md", "SERVER_INTEGRATION_FOR_AI.md",
    "export/release.keystore",
]
SKIP_PARTS = {"__pycache__", ".git", ".godot"}


def want_file(rel: str) -> bool:
    parts = rel.split(os.sep)
    for p in parts:
        if p in SKIP_PARTS or p == "data" and parts[0] == "server_reference":
            return False
    if rel.endswith((".pyc", ".tmp", ".db", ".db-journal", ".db-wal", ".db-shm", ".log")):
        return False
    return True


def main():
    out_path = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_OUT
    count = 0
    raw_bytes = 0
    with zipfile.ZipFile(out_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        for f in INCLUDE_FILES:
            full = os.path.join(ROOT, f)
            if os.path.exists(full):
                zf.write(full, f)
                count += 1
                raw_bytes += os.path.getsize(full)
        for d in INCLUDE_DIRS:
            base = os.path.join(ROOT, d)
            for dirpath, dirnames, filenames in os.walk(base):
                dirnames[:] = [x for x in dirnames if x not in SKIP_PARTS]
                for fn in filenames:
                    full = os.path.join(dirpath, fn)
                    rel = os.path.relpath(full, ROOT)
                    if want_file(rel):
                        zf.write(full, rel)
                        count += 1
                        raw_bytes += os.path.getsize(full)
        # docs 下的文档（排除几十 MB 的历史截图）
        docs_dir = os.path.join(ROOT, "docs")
        for fn in os.listdir(docs_dir):
            full = os.path.join(docs_dir, fn)
            if os.path.isfile(full) and not fn.lower().endswith((".png", ".jpg", ".jpeg")):
                zf.write(full, os.path.join("docs", fn))
                count += 1
                raw_bytes += os.path.getsize(full)
    sz_mb = os.path.getsize(out_path) / (1024 * 1024)
    print(f"Packaged {count} files -> {out_path} ({sz_mb:.1f} MB zip, raw {raw_bytes/1048576:.1f} MB)")
    # 自检 zip 根级就是 project.godot
    with zipfile.ZipFile(out_path) as zf:
        names = set(zf.namelist())
        assert "project.godot" in names, "project.godot must sit at zip root!"
        assert "scripts/core/server_bridge.gd" in names
        assert "server_reference/server.py" in names
        assert "docs/SERVER_API.md" in names
        assert "export/release.keystore" in names
        assert not any(n.startswith((".godot/", "build/")) or n.endswith(".apk") for n in names)
    print("Source zip integrity checks passed.")


if __name__ == "__main__":
    main()
