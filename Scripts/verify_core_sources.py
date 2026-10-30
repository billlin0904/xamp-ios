#!/usr/bin/env python3
"""Verify the checked-in core snapshot independently of build artifacts."""
import hashlib
import json
from pathlib import Path

root = Path(__file__).resolve().parents[1] / "Vendor/XampCore"
manifest = json.loads((root / "SOURCE-MANIFEST.json").read_text())
for name, expected in manifest["files"].items():
    path = root / name
    if not path.is_file() or hashlib.sha256(path.read_bytes()).hexdigest() != expected:
        raise SystemExit(f"Core source differs from its manifest: {name}")
print(f"Verified {len(manifest['files'])} vendored core files")
