#!/bin/bash
# Build the TinyASR static libraries in Lib/ and unpack the bundled models into Data/.
#
# Rust toolchain, in order of preference:
#   1. RUSTUP_HOME / CARGO_HOME already set by the caller;
#   2. a project-local toolchain in .build/rustup and .build/cargo, if present;
#   3. the system rustup / cargo found in PATH.
# Without any of them the script stops with installation instructions.
set -eu
cd "$(dirname "$0")/.."

if [ -z "${RUSTUP_HOME:-}" ] && [ -x .build/cargo/bin/cargo ] && [ -d .build/rustup ]; then
    export RUSTUP_HOME="$PWD/.build/rustup" CARGO_HOME="$PWD/.build/cargo"
fi
if [ -n "${CARGO_HOME:-}" ] && [ -d "$CARGO_HOME/bin" ]; then
    export PATH="$CARGO_HOME/bin:$PATH"
fi
if ! command -v cargo >/dev/null 2>&1; then
    cat >&2 <<'EOF'
Rust не найден (нужны cargo и rustc).
Установи Rust с https://rustup.rs, затем добавь цели:
    rustup target add aarch64-apple-darwin wasm32-unknown-unknown
и по желанию для проекта iOS:
    rustup target add aarch64-apple-ios aarch64-apple-ios-sim
После этого повтори: bash Tools/bootstrap.sh
EOF
    exit 1
fi

mkdir -p Data Lib
for f in Vendor/ASR/models/*.gz; do
    [ -e "$f" ] || continue
    target="Data/$(basename "$f" .gz)"
    [ -e "$target" ] || gzip -dc "$f" > "$target"
done

sysroot="$(rustc --print sysroot)"
for platform in aarch64-apple-darwin aarch64-apple-ios aarch64-apple-ios-sim; do
    if [ ! -d "$sysroot/lib/rustlib/$platform" ]; then
        if [ "$platform" = aarch64-apple-darwin ]; then
            echo "Нет цели Rust $platform: rustup target add $platform" >&2
            exit 1
        fi
        echo "Пропуск $platform: цель Rust не установлена (нужна только для проекта iOS)" >&2
        continue
    fi
    cargo build --offline --manifest-path Vendor/ASR/Cargo.toml --release --features c-api --target "$platform"
    cp "Vendor/ASR/target/$platform/release/libtinyasr.a" "Lib/$platform.a"
done
