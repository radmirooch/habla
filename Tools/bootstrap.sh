#!/bin/bash
# Prepare a clean checkout of Habla for building the Mac app and the PWA.
#
#   bash Tools/bootstrap.sh                          # download what is missing (network)
#   bash Tools/bootstrap.sh --offline-from <path>    # copy from another Habla checkout, no network
#   bash Tools/bootstrap.sh --no-voice               # skip the optional voice-experiment assets
#   bash Tools/bootstrap.sh --web                    # PWA only: skip the Apple static libraries (works on Linux)
#
# Steps: TinyASR source and models from the pinned commit (verified by Git blob hash),
# Rust static libraries, models in Data/ checked against Data/packs.json,
# voice-experiment assets checked against Tools/voice-assets.json, final summary.
set -eu
cd "$(dirname "$0")/.."

from=""
voice=1
web=0
while [ $# -gt 0 ]; do
    case "$1" in
        --offline-from) [ $# -ge 2 ] || { echo "--offline-from: укажи путь" >&2; exit 2; }
                        from="$(cd "$2" && pwd)"; shift 2 ;;
        --no-voice)     voice=0; shift ;;
        --web)          web=1; shift ;;
        -h|--help)      sed -n 2,11p "$0"; exit 0 ;;
        *)              echo "Неизвестный параметр: $1" >&2; exit 2 ;;
    esac
done

step() { printf '\n== %s\n' "$1"; }
command -v python3 >/dev/null || { echo "Нужен Python 3 (входит в Xcode Command Line Tools)" >&2; exit 1; }

# Match Tools/rust.sh so the preflight and the build see the same compiler.
if [ -z "${RUSTUP_HOME:-}" ] && [ -x .build/cargo/bin/cargo ] && [ -d .build/rustup ]; then
    export RUSTUP_HOME="$PWD/.build/rustup" CARGO_HOME="$PWD/.build/cargo"
fi
if [ -n "${CARGO_HOME:-}" ] && [ -d "$CARGO_HOME/bin" ]; then
    export PATH="$CARGO_HOME/bin:$PATH"
fi
# Without a toolchain here or in PATH, an offline source checkout may lend its project-local one.
if [ -z "${RUSTUP_HOME:-}" ] && [ ! -x .build/cargo/bin/cargo ] && ! command -v cargo >/dev/null 2>&1 \
   && [ -n "$from" ] && [ -x "$from/.build/cargo/bin/cargo" ] && [ -d "$from/.build/rustup" ]; then
    echo "Использую Rust из $from/.build (только чтение)"
    mkdir -p .build/cargo-home
    export RUSTUP_HOME="$from/.build/rustup" CARGO_HOME="$PWD/.build/cargo-home" PATH="$from/.build/cargo/bin:$PATH"
fi
if ! command -v rustc >/dev/null 2>&1 || ! sysroot="$(rustc --print sysroot 2>/dev/null)" ||
   { [ "$web" = 0 ] && ! command -v cargo >/dev/null 2>&1; }; then
    cat >&2 <<'EOF'
Rust не найден или не настроен. Нужен rustc, для Mac также нужен cargo.
Установи Rust через https://rustup.rs или добавь установленный Rust в PATH.
До перехода в офлайн подготовь цели и проверь их наличие:
    rustup target add aarch64-apple-darwin wasm32-unknown-unknown
    rustup target list --installed
Затем повтори запуск Tools/bootstrap.sh с теми же параметрами.
EOF
    exit 1
fi
if [ -n "$from" ] && [ "${RUSTUP_HOME:-}" = "$from/.build/rustup" ]; then
    echo "Для следующей сборки в отдельном процессе также нужен Rust в PATH."
fi

step "1/5 TinyASR: исходники и модели закреплённого коммита"
if [ -n "$from" ]; then python3 Tools/fetch.py --offline-from "$from"; else python3 Tools/fetch.py; fi
if [ -n "$from" ]; then python3 Tools/translator.py --offline-from "$from"; else python3 Tools/translator.py; fi

step "2/5 Rust: статические библиотеки TinyASR"
if [ "$web" = 1 ]; then
    echo "Пропущено (--web): библиотеки для Mac не нужны"
else
    bash Tools/rust.sh
fi

step "3/5 Модели в Data/ по манифесту Data/packs.json"
python3 - <<'EOF'
import gzip, hashlib, json, shutil, sys
from pathlib import Path
manifest = Path('Data/packs.json')
if not manifest.exists():
    sys.exit('Нет Data/packs.json — манифест пакетов обязателен.')
packs = json.loads(manifest.read_text())
def digest(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(1 << 20), b''): h.update(chunk)
    return h.hexdigest()
problems = []
for item in packs.get('models', []) + packs.get('dictionaries', []):
    target = Path('Data') / item['file']
    packed = Path('Vendor/ASR/models') / (Path(item['file']).name + '.gz')
    if (not target.exists() or digest(target) != item['sha256']) and packed.exists():
        with gzip.open(packed) as src, open(target, 'wb') as dst: shutil.copyfileobj(src, dst)
    if not target.exists():
        problems.append(f"нет {target}")
    elif digest(target) != item['sha256'] or ('bytes' in item and target.stat().st_size != item['bytes']):
        problems.append(f"не совпал хеш или размер {target}")
    else:
        print('ok', target, item.get('license', ''))
if problems:
    sys.exit('Ошибка: ' + '; '.join(problems))
EOF

step "4/5 Эксперимент «Определение своего голоса»: ONNX Runtime, sherpa-onnx, WeSpeaker"
if [ "$voice" = 1 ]; then
    if [ -n "$from" ]; then python3 Tools/voice-assets.py --offline-from "$from"; else python3 Tools/voice-assets.py; fi
else
    echo "Пропущено (--no-voice). Сборка Mac с голосом и офлайн-голос в PWA будут недоступны."
fi

step "5/5 Итог"
missing=0
required="Data/packs.json"
[ "$web" = 1 ] || required="Lib/aarch64-apple-darwin.a $required"
for f in $required; do
    if [ -e "$f" ]; then echo "ok $f"; else echo "НЕТ $f"; missing=1; fi
done
if [ "$voice" = 1 ]; then
    for f in .build/voices/import/c-api.h .build/voices/voice.onnx .build/voices/ort-wasm-simd-threaded.wasm; do
        if [ -e "$f" ]; then echo "ok $f"; else echo "НЕТ $f"; missing=1; fi
    done
fi
if [ -d "$sysroot/lib/rustlib/wasm32-unknown-unknown" ]; then
    echo "ok Rust wasm32-unknown-unknown (сборка PWA)"
else
    echo "нет цели wasm32-unknown-unknown — для сборки PWA: rustup target add wasm32-unknown-unknown"
fi
if [ "$web" = 0 ]; then
    sdk="$(xcrun --show-sdk-version 2>/dev/null || true)"
    case "$sdk" in
        2[6-9]*|[3-9][0-9]*) echo "ok macOS SDK $sdk" ;;
        *) echo "macOS SDK ${sdk:-не найден} — для сборки Mac нужен Xcode с SDK macOS 26" ;;
    esac
fi
command -v node >/dev/null 2>&1 && echo "ok Node $(node -v)" || echo "нет Node.js 20+ — нужен для тестов (node Tools/web/model-test.mjs)"
[ "$missing" = 0 ] || { echo "Подготовка не завершена" >&2; exit 1; }
cat <<'EOF'

Готово. Дальше:
  bash Tools/mac.sh dist/Habla.app  # приложение для Mac
  bash Tools/web/build.sh           # engine.wasm, затем Tools/web/site.py → dist/site/
  node Tools/web/model-test.mjs     # быстрые тесты логики
EOF
