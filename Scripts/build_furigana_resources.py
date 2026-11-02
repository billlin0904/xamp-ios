#!/usr/bin/env python3
"""Compile pinned IPADIC sources to a bundle-local, UTF-8, arm64-independent dictionary."""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess

root = Path(__file__).resolve().parents[1]
vendor = root / "Vendor/XampCore/thirdparty"
source = vendor / "mecab-ipadic"
output = root / "XampIOS/Resources/MeCab"
build = root / "build/MeCabHost"
env = dict(os.environ, DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer")
inputs = sorted(p for p in source.iterdir() if p.suffix in (".csv", ".def") or p.name == "dicrc")
digest = hashlib.sha256()
for path in inputs:
    digest.update(path.name.encode()); digest.update(path.read_bytes())
stamp = digest.hexdigest()
names = ("char.bin", "matrix.bin", "sys.dic", "unk.dic", "dicrc", "mecabrc")
manifest = output / "SOURCE.json"
if manifest.exists():
    info = json.loads(manifest.read_text())
    if info.get("input_sha256") == stamp and all((output / name).is_file() and hashlib.sha256((output / name).read_bytes()).hexdigest() == info["files"].get(name) for name in names):
        print("Verified bundled UTF-8 MeCab dictionary"); raise SystemExit(0)
def run(args):
    subprocess.run([str(x) for x in args], cwd=root, env=env, check=True)
run(["cmake", "-S", vendor / "mecab", "-B", build, "-G", "Ninja", "-DCMAKE_BUILD_TYPE=Release"])
run(["cmake", "--build", build, "--target", "xamp-mecab-dict-index", "-j", "8"])
output.mkdir(parents=True, exist_ok=True)
run([build / "xamp-mecab-dict-index", "-d", source, "-o", output, "-f", "EUC-JP", "-t", "UTF-8"])
shutil.copy2(source / "dicrc", output / "dicrc")
(output / "mecabrc").write_text("# XAMP explicitly supplies its bundle-local dictionary directory.\n")
for name, path in [("MeCab-BSD", vendor / "mecab/BSD"), ("IPADIC-COPYING", source / "COPYING")]:
    shutil.copy2(path, output / name)
info = {"input_sha256": stamp, "dictionary": "IPADIC 2.7.0-20070801", "charset": "UTF-8",
        "revision": json.loads((source / "SOURCE.json").read_text())["revision"],
        "files": {name: hashlib.sha256((output / name).read_bytes()).hexdigest() for name in names}}
manifest.write_text(json.dumps(info, indent=2) + "\n")
print("Compiled bundled UTF-8 MeCab dictionary")
