#!/bin/bash
set -euo pipefail

ios_dir=$(cd "$(dirname "$0")/.." && pwd)
scratch="$ios_dir/build/chibi"
mkdir -p "$scratch/models"
export CHIBI_MODEL_DIR="$scratch/models"
export CARGO_TARGET_DIR="$scratch/target"
export IPHONEOS_DEPLOYMENT_TARGET=18.0
manifest="$ios_dir/Chibi/Cargo.toml"
ios_targets=(aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios)

download() {
    local url="$1" hash="$2" name="$3"
    local path="$CHIBI_MODEL_DIR/$name"
    if [[ -f "$path" ]] && printf '%s  %s\n' "$hash" "$path" | shasum -a 256 -cs; then
        return
    fi
    local partial
    partial=$(mktemp "$CHIBI_MODEL_DIR/.download.XXXXXX")
    curl --fail --silent --show-error --location --retry 2 --output "$partial" "$url"
    printf '%s  %s\n' "$hash" "$partial" | shasum -a 256 -c
    mv "$partial" "$path"
}

# The URLs and checksums come from js/catalog.mjs at the Cargo.toml chibi-runtime revision.
tts_base=https://huggingface.co/simulacra-inc/chibi-tts/resolve/dbf18c4be44f3f77beb3187d861aacb60336462f
yomi_base=https://huggingface.co/simulacra-inc/chibi-yomi/resolve/d76d99c3c193db5bdd3086cb1723e80fb70749fd
download "$tts_base/chibi-runtime/chibi-tts-int4.gguf" 1679d028b8a70e3fe5838b1b96be94ec3f97dd375dfd7122b038b9cdd1004fe2 chibi-tts-int4.gguf
download "$yomi_base/chibi-runtime/chibi-yomi-int4.gguf" a3257c28c7c8666c9918bcd59e9865098d94382af58bb515198816bade85a873 chibi-yomi-int4.gguf
download "$yomi_base/words.tsv" 81fe65501b38d1428b8b23b721163d4cd80a2add9789f30fa1b66f799c0e5c3e words.tsv

if [[ ${1:-} == --speak ]]; then
    shift
    exec cargo run --locked --release --manifest-path "$manifest" --example speak -- "$@"
fi
if [[ ${1:-} == --test ]]; then
    notices="$ios_dir/Charalarm/Resource/chibi-licenses.txt"
    for target in "${ios_targets[@]}"; do
        cargo tree --locked --manifest-path "$manifest" --target "$target" --edges normal --prefix none --no-dedupe \
            | awk 'NF == 2 && $2 ~ /^v[0-9]/ { print $1 " " substr($2, 2) }' \
            | sort -u \
            | while IFS= read -r crate; do
                if ! grep -Fxq "$crate" "$notices"; then
                    printf 'Missing iOS crate license notice: %s\n' "$crate" >&2
                    exit 1
                fi
            done
    done
    exec cargo test --locked --release --manifest-path "$manifest"
fi

for target in "${ios_targets[@]}"; do
    cargo build --locked --release --manifest-path "$manifest" --target "$target"
done

xcrun lipo -create \
    "$CARGO_TARGET_DIR/aarch64-apple-ios-sim/release/libcharalarm_chibi.a" \
    "$CARGO_TARGET_DIR/x86_64-apple-ios/release/libcharalarm_chibi.a" \
    -output "$scratch/libcharalarm_chibi.a"

framework="$ios_dir/Chibi/CharalarmChibi.xcframework"
staging=$(mktemp -d "$scratch/framework.XXXXXX")
trap 'rm -rf "$staging"' EXIT
xcodebuild -create-xcframework \
    -library "$CARGO_TARGET_DIR/aarch64-apple-ios/release/libcharalarm_chibi.a" -headers "$ios_dir/Chibi/include" \
    -library "$scratch/libcharalarm_chibi.a" -headers "$ios_dir/Chibi/include" \
    -output "$staging/CharalarmChibi.xcframework"
# XcodeGen and Xcode always see the same framework path.
rsync -a --delete "$staging/CharalarmChibi.xcframework/" "$framework/"
