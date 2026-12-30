#!/usr/bin/env bash
set -euo pipefail

# Reproducibly compiles dkaraush/tinyasr (C API) into Frameworks/CTinyASR.xcframework.
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
WORK_DIR="$(mktemp -d /tmp/tinyasr-xcf.XXXXXX)"
trap 'rm -rf "$WORK_DIR"' EXIT

echo "1/4 Sparse-cloning dkaraush/tinyasr Rust sources…"
git clone --depth 1 --filter=blob:none --no-checkout https://github.com/dkaraush/tinyasr.git "$WORK_DIR/src"
git -C "$WORK_DIR/src" sparse-checkout set --no-cone Cargo.toml LICENSE README.md /include/ /src/
git -C "$WORK_DIR/src" checkout HEAD

echo "2/4 Building libtinyasr.a (arm64 macOS, pure Mach-O)…"
RUSTFLAGS="-C embed-bitcode=no" cargo build \
  --manifest-path "$WORK_DIR/src/Cargo.toml" \
  --release \
  --features c-api \
  --config 'profile.release.lto=false' \
  --target aarch64-apple-darwin \
  --target-dir "$WORK_DIR/target"

LIB_ARM64="$WORK_DIR/target/aarch64-apple-darwin/release/libtinyasr.a"
strip -S -x "$LIB_ARM64"

# If x86_64-apple-darwin is installed, build a universal binary automatically
FINAL_LIB="$WORK_DIR/libtinyasr.a"
if rustup target list --installed | grep -q "^x86_64-apple-darwin$"; then
  echo "    Also building x86_64-apple-darwin for universal macOS binary…"
  RUSTFLAGS="-C embed-bitcode=no" cargo build \
    --manifest-path "$WORK_DIR/src/Cargo.toml" \
    --release \
    --features c-api \
    --config 'profile.release.lto=false' \
    --target x86_64-apple-darwin \
    --target-dir "$WORK_DIR/target"
  LIB_X64="$WORK_DIR/target/x86_64-apple-darwin/release/libtinyasr.a"
  strip -S -x "$LIB_X64"
  lipo -create "$LIB_ARM64" "$LIB_X64" -output "$FINAL_LIB"
else
  cp "$LIB_ARM64" "$FINAL_LIB"
fi

echo "3/4 Preparing module headers…"
HEADERS_DIR="$WORK_DIR/Headers"
mkdir -p "$HEADERS_DIR"
cp "$WORK_DIR/src/include/tinyasr.h" "$HEADERS_DIR/"
cp "$WORK_DIR/src/include/tinylid.h" "$HEADERS_DIR/"
cat > "$HEADERS_DIR/module.modulemap" <<'EOF'
module CTinyASR {
    header "tinyasr.h"
    header "tinylid.h"
    export *
}
EOF

echo "4/4 Packaging Frameworks/CTinyASR.xcframework…"
OUT_XCF="$ROOT_DIR/Frameworks/CTinyASR.xcframework"
rm -rf "$OUT_XCF"
mkdir -p "$ROOT_DIR/Frameworks"
xcodebuild -create-xcframework \
  -library "$FINAL_LIB" \
  -headers "$HEADERS_DIR" \
  -output "$OUT_XCF"

echo "Done: $OUT_XCF"
