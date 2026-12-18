"""Fetch and verify the optional voice-experiment assets into .build/voices. No data is uploaded.

Files and SHA-256 hashes are pinned in Tools/voice-assets.json.

    python3 Tools/voice-assets.py                         # download missing files, then verify
    python3 Tools/voice-assets.py --offline               # verify files already in .build/voices
    python3 Tools/voice-assets.py --offline-from <path>   # copy missing files from <path>/.build/voices
"""
import argparse, hashlib, json, os, shutil, subprocess, tarfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument('--offline', action='store_true', help='do not download, only verify')
parser.add_argument('--offline-from', type=Path, help='Habla checkout that already has .build/voices')
args = parser.parse_args()
os.chdir(Path(__file__).resolve().parent.parent)
root = Path('.build/voices')
root.mkdir(exist_ok=True, parents=True)
for name, meta in json.loads(Path('Tools/voice-assets.json').read_text()).items():
    file = root / name
    if not file.exists():
        if args.offline_from:
            source = args.offline_from / '.build/voices' / name
            if not source.exists():
                raise SystemExit(f'Нет файла {name} в {source.parent}')
            shutil.copyfile(source, file)
        elif args.offline:
            raise SystemExit(f'Нет файла {file}. Запусти без --offline, чтобы загрузить.')
        else:
            partial = file.with_name(name + '.partial')
            subprocess.run(['curl', '-fsSL', '--retry', '5', '--retry-delay', '3', '--retry-all-errors', meta['url'], '-o', partial], check=True)
            partial.replace(file)
    if hashlib.sha256(file.read_bytes()).hexdigest() != meta['sha256']:
        raise SystemExit(f'Хеш не совпал: {file}. Удали файл и повтори загрузку.')
for name in ['web.tgz', 'runtime.tar.bz2']:
    with tarfile.open(root / name) as t:
        for entry in t:
            if not entry.isfile(): continue
            path = Path(entry.name)
            if name == 'web.tgz':
                if path.name not in ['ort.wasm.min.js', 'ort-wasm-simd-threaded.mjs', 'ort-wasm-simd-threaded.wasm']: continue
                path = Path(path.name)
            elif path.suffix != '.a': continue
            if path.is_absolute() or '..' in path.parts: raise ValueError(path)
            f = root / path
            f.parent.mkdir(exist_ok=True, parents=True)
            data = t.extractfile(entry).read()
            if not f.exists() or f.read_bytes() != data: f.write_bytes(data)
folder = root / 'import'
folder.mkdir(exist_ok=True)
(folder / 'module.modulemap').write_text('module Voices { header "c-api.h" export * }\n')
(folder / 'c-api.h').write_bytes((root / 'c-api.h').read_bytes())
print('PASS · checked static libraries, runtime, model, headers and licenses')
