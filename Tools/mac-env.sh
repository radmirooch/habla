# Shared settings for the Mac build and test scripts. Source from the project root.
out="${HABLA_OUT:-.build/mac-r}"
cache="${HABLA_CACHE:-$out/cache}"
mkdir -p "$out" "$cache"
# Model, storage and learning code without views.
core=(App/Recognition.swift App/Packs.swift App/MovieAudio.swift App/CaptionLayout.swift App/Learning.swift App/Grammar.swift App/Teacher.swift App/Store.swift)
swift_asr() {
    swiftc -module-cache-path "$cache" -import-objc-header Vendor/ASR/include/tinyasr.h "$@" Lib/aarch64-apple-darwin.a
}
