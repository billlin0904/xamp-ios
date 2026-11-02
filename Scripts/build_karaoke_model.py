#!/usr/bin/env python3
"""Build XAMP's offline MIT-licensed HTDemucs model with a numeric gate.

Use Python 3.12 and Scripts/KaraokeModel/requirements.txt in a dedicated venv.
No user audio is used or uploaded. Only official pretrained weights are fetched.
"""
from pathlib import Path
import argparse, hashlib, json, os, shutil, subprocess, sys

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument('--convert', action='store_true', help='Convert from official Demucs weights, including numeric verification')
args = parser.parse_args()
package = root / 'Models/Karaoke/htdemucs_core.mlpackage'
manifest = root / 'Models/Karaoke/SOURCE.json'
env = dict(os.environ)
env.setdefault('DEVELOPER_DIR', '/Applications/Xcode.app/Contents/Developer')
env.setdefault('OMP_NUM_THREADS', '4')
env.setdefault('MKL_NUM_THREADS', '4')
if args.convert:
    work = root / 'build/KaraokeConversion'
    work.mkdir(parents=True, exist_ok=True)
    subprocess.run([sys.executable, str(root / 'Scripts/KaraokeModel/convert_core.py')], cwd=work, env=env, check=True)
    import coremltools as ct
    import torch
    source = work / 'htdemucs_core.mlpackage'
    model = ct.models.MLModel(str(source), skip_model_load=True)
    model.author = 'Meta Platforms, Inc.; Core ML conversion adapted from Nikolai Tsyrenov'
    model.license = 'MIT; see Core-Licenses.txt and Scripts/KaraokeModel/LICENSE'
    model.short_description = 'HTDemucs vocal separation core. STFT/iSTFT in Accelerate; 44.1 kHz stereo, 343980-frame chunks.'
    model.user_defined_metadata['sources'] = 'drums,bass,other,vocals'
    model.user_defined_metadata['xamp_model_version'] = 'htdemucs-8bc00d6-fp32-v3'
    # Core ML save must use a different path from its input package.
    model.save(str(package))
    weights = Path(torch.hub.get_dir()) / 'checkpoints/955717e8-8726e21a.th'
    files = {str(p.relative_to(package)): hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(package.rglob('*')) if p.is_file()}
    manifest.write_text(json.dumps({'version': 'htdemucs-8bc00d6-fp32-v3', 'demucs': '4.0.1', 'precision': 'float32',
        'converter_revision': '8bc00d620eada4c75dc668c37704feb675be2f59', 'torch': torch.__version__,
        'coremltools': ct.__version__, 'official_weights_sha256': hashlib.sha256(weights.read_bytes()).hexdigest(),
        'package_sha256': files}, indent=2) + '\n')
if not package.is_dir() or not manifest.is_file():
    raise SystemExit('Model missing. Install Scripts/KaraokeModel/requirements.txt in Python 3.12, then run this script with --convert.')
record = json.loads(manifest.read_text())
for name, digest in record['package_sha256'].items():
    path = package / name
    if not path.is_file() or hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        raise SystemExit('Model differs from source manifest: ' + name)
subprocess.run(['xcrun', 'coremlcompiler', 'compile', str(package), str(package.parent)], env=env, check=True)
print('Verified and compiled', record['version'])
