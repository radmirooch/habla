#!/bin/bash
# Rebuild engine.wasm from Vendor/ASR, then the static site.
set -euo pipefail
cd "$(dirname "$0")/../.."
export RUSTUP_HOME="$PWD/.build/rustup" CARGO_HOME="$PWD/.build/cargo" PATH="$PWD/.build/cargo/bin:$PATH"
OUT="${HABLA_ENGINE_OUT:-.build/web-r/engine.wasm}"
mkdir -p .build/asr-web "$(dirname "$OUT")"
cp Vendor/ASR/src/*.rs .build/asr-web/
python3 Tools/web/prepare.py
cat Tools/web/memory.rs >> .build/asr-web/lib.rs
rustc --edition=2024 --crate-name tinyasr --crate-type cdylib --target wasm32-unknown-unknown --cfg 'feature="std"' --cfg 'feature="c-api"' -C target-feature=+simd128 -C opt-level=3 -C panic=abort -C lto=fat -C strip=symbols .build/asr-web/lib.rs -o "$OUT"
python3 Tools/web/site.py --engine "$OUT" "$@"
