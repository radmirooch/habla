#!/bin/bash
# Rebuild engine.wasm from Vendor/ASR, then the static site.
set -euo pipefail
cd "$(dirname "$0")/../.."
if [ -z "${RUSTUP_HOME:-}" ] && [ -z "${CARGO_HOME:-}" ] && [ -x .build/cargo/bin/rustc ] && [ -d .build/rustup ]; then
    export RUSTUP_HOME="$PWD/.build/rustup" CARGO_HOME="$PWD/.build/cargo"
fi
if [ -n "${CARGO_HOME:-}" ] && [ -d "$CARGO_HOME/bin" ]; then
    export PATH="$CARGO_HOME/bin:$PATH"
fi
if ! command -v rustc >/dev/null || ! sysroot="$(rustc --print sysroot)"; then
    echo 'Rust не найден. Установи rustc и добавь его в PATH.' >&2
    exit 1
fi
if [ ! -d "$sysroot/lib/rustlib/wasm32-unknown-unknown/lib" ]; then
    echo 'Нет цели Rust wasm32-unknown-unknown: rustup target add wasm32-unknown-unknown' >&2
    exit 1
fi
OUT="${HABLA_ENGINE_OUT:-.build/web-r/engine.wasm}"
mkdir -p .build/asr-web "$(dirname "$OUT")"
cp Vendor/ASR/src/*.rs .build/asr-web/
python3 Tools/web/prepare.py
cat Tools/web/memory.rs >> .build/asr-web/lib.rs
rustc --edition=2024 --crate-name tinyasr --crate-type cdylib --target wasm32-unknown-unknown --cfg 'feature="std"' --cfg 'feature="c-api"' -C target-feature=+simd128 -C opt-level=3 -C panic=abort -C lto=fat -C strip=symbols .build/asr-web/lib.rs -o "$OUT"
python3 Tools/web/site.py --engine "$OUT" "$@"
