"""Fetch and verify TinyASR from the pinned upstream commit (Tools/tinyasr-tree.json).

Every file is checked against its Git blob hash, so the source in Vendor/ASR and the
downloaded models match the pinned commit exactly. Only the models Habla uses are fetched.

    python3 Tools/fetch.py                         # download missing files, then verify
    python3 Tools/fetch.py --offline-from <path>   # copy missing files from another Habla checkout
"""
import argparse, concurrent.futures, hashlib, json, shutil, subprocess, sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent
parser = argparse.ArgumentParser()
parser.add_argument('--offline-from', type=Path, help='Habla checkout that already has Vendor/ASR/models')
args = parser.parse_args()
tree = json.loads((root / 'Tools/tinyasr-tree.json').read_text())
MODELS = ('en-es-it-pt', 'silero_vad')


def wanted(item):
    path = item['path']
    if item['type'] != 'blob' or path.startswith('web'):
        return False
    return not path.startswith('models') or any(name in path for name in MODELS)


def blob_hash(data):
    return hashlib.sha1(b'blob %d\0' % len(data) + data).hexdigest()


def fetch(item):
    path = item['path']
    target = root / 'Vendor/ASR' / path
    target.parent.mkdir(parents=True, exist_ok=True)
    if not target.exists():
        if args.offline_from:
            source = args.offline_from / 'Vendor/ASR' / path
            if not source.exists():
                raise SystemExit(f'Нет файла {path} в {args.offline_from}')
            shutil.copyfile(source, target)
        else:
            url = f"https://raw.githubusercontent.com/dkaraush/tinyasr/{tree['sha']}/{path}"
            partial = target.with_name(target.name + '.partial')
            subprocess.run(['curl', '-fsSL', '--retry', '5', '--retry-delay', '3', '--retry-all-errors', url, '-o', str(partial)], check=True)
            partial.replace(target)
    if blob_hash(target.read_bytes()) != item['sha']:
        raise SystemExit(f'Хеш не совпал: Vendor/ASR/{path}. Удали файл и повтори загрузку.')
    return path


with concurrent.futures.ThreadPoolExecutor(6) as pool:
    done = list(pool.map(fetch, [item for item in tree['tree'] if wanted(item)]))
print(f"PASS TinyASR {tree['sha'][:12]} · {len(done)} files verified", flush=True)
sys.exit(0)
