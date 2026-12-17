#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
export RUSTUP_HOME="$PWD/.build/rustup" CARGO_HOME="$PWD/.build/cargo" PATH="$PWD/.build/cargo/bin:$PATH"
mkdir -p Data Lib
for f in Vendor/ASR/models/*.gz; do gzip -dc "$f" > "Data/$(basename "$f" .gz)"; done
for platform in aarch64-apple-darwin aarch64-apple-ios aarch64-apple-ios-sim; do
    cargo build --offline --manifest-path Vendor/ASR/Cargo.toml --release --features c-api --target "$platform"
    cp "Vendor/ASR/target/$platform/release/libtinyasr.a" "Lib/$platform.a"
done
