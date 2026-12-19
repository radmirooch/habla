"""Fetch and verify the offline phrase translator (Tools/translators.json) into Data/mt.

    python3 Tools/translator.py                         # download missing files, then verify
    python3 Tools/translator.py --offline-from <path>   # copy from another Habla checkout
"""
import argparse, concurrent.futures, hashlib, io, json, shutil, subprocess, sys, tarfile
from pathlib import Path

root = Path(__file__).resolve().parent.parent
parser = argparse.ArgumentParser()
parser.add_argument('--offline-from', type=Path)
args = parser.parse_args()
spec = json.loads((root / 'Tools/translators.json').read_text())


def fetch(item):
    target = root / 'Data' / item['file']
    target.parent.mkdir(parents=True, exist_ok=True)
    if not target.exists():
        if args.offline_from:
            shutil.copyfile(args.offline_from / 'Data' / item['file'], target)
        else:
            data = subprocess.run(['curl', '-fsSL', '--retry', '5', '--retry-delay', '3', '--retry-all-errors', item['url']],
                                  check=True, stdout=subprocess.PIPE).stdout
            if 'member' in item:
                with tarfile.open(fileobj=io.BytesIO(data)) as t:
                    data = t.extractfile(item['member']).read()
            partial = target.with_name(target.name + '.partial')
            partial.write_bytes(data)
            partial.replace(target)
    if hashlib.sha256(target.read_bytes()).hexdigest() != item['sha256']:
        raise SystemExit(f"Хеш не совпал: Data/{item['file']}. Удали файл и повтори загрузку.")


items = [f for part in spec['parts'].values() for f in part]
with concurrent.futures.ThreadPoolExecutor(4) as pool:
    list(pool.map(fetch, items))
print(f'PASS phrase translator · {len(items)} files verified', flush=True)
