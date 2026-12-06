#!/usr/bin/env bash
# Reproducible macOS build script for SadaqaCoreFFI.xcframework
# Builds crates/core for iOS device + simulator, runs pinned uniffi-bindgen (=0.33.0),
# packages SadaqaCoreFFI.xcframework via xcodebuild, and embeds PrivacyInfo.xcprivacy.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

PRIVACY_MANIFEST="$ROOT_DIR/apps/ios-native/Support/PrivacyInfo.xcprivacy"
BINDINGS_DIR="$ROOT_DIR/crates/core/bindings/swift"
HEADERS_DIR="$ROOT_DIR/crates/core/bindings/headers"
OUT_XCFRAMEWORK="$ROOT_DIR/apps/ios-native/Frameworks/SadaqaCoreFFI.xcframework"
IOS_DEVICE_TARGET="aarch64-apple-ios"
IOS_SIM_TARGET="aarch64-apple-ios-sim"

die() {
  echo "ERROR: $*" >&2
  exit 1
}

command -v cargo >/dev/null 2>&1 || die "cargo not found in PATH"
command -v rustup >/dev/null 2>&1 || die "rustup not found in PATH"
command -v xcodebuild >/dev/null 2>&1 || die "xcodebuild not found (macOS + Xcode required)"
[[ -f "$PRIVACY_MANIFEST" ]] || die "missing privacy manifest: $PRIVACY_MANIFEST"

INSTALLED_TARGETS="$(rustup target list --installed)"
for tgt in "$IOS_DEVICE_TARGET" "$IOS_SIM_TARGET"; do
  if ! grep -qx "$tgt" <<< "$INSTALLED_TARGETS"; then
    die "missing rustup target '$tgt' — install with: rustup target add $IOS_DEVICE_TARGET $IOS_SIM_TARGET"
  fi
done

echo "==> Building sadaqa-core (release) for $IOS_DEVICE_TARGET and $IOS_SIM_TARGET"
cargo build --release -p sadaqa-core --target "$IOS_DEVICE_TARGET"
cargo build --release -p sadaqa-core --target "$IOS_SIM_TARGET"

DEVICE_LIB="$ROOT_DIR/target/$IOS_DEVICE_TARGET/release/libsadaqa_core.a"
SIM_LIB="$ROOT_DIR/target/$IOS_SIM_TARGET/release/libsadaqa_core.a"
[[ -f "$DEVICE_LIB" ]] || die "expected staticlib missing: $DEVICE_LIB"
[[ -f "$SIM_LIB" ]] || die "expected staticlib missing: $SIM_LIB"

echo "==> Generating Swift bindings via pinned in-repo uniffi-bindgen (=0.33.0)"
rm -rf "$BINDINGS_DIR" "$HEADERS_DIR"
mkdir -p "$BINDINGS_DIR" "$HEADERS_DIR"

cargo run --release -p sadaqa-core --bin uniffi-bindgen -- generate \
  --library "$DEVICE_LIB" \
  --language swift \
  --out-dir "$BINDINGS_DIR"

cp "$BINDINGS_DIR/sadaqa_coreFFI.h" "$HEADERS_DIR/"
cp "$BINDINGS_DIR/sadaqa_coreFFI.modulemap" "$HEADERS_DIR/module.modulemap"

echo "==> Packaging $OUT_XCFRAMEWORK"
mkdir -p "$(dirname "$OUT_XCFRAMEWORK")"
rm -rf "$OUT_XCFRAMEWORK"

xcodebuild -create-xcframework \
  -library "$DEVICE_LIB" -headers "$HEADERS_DIR" \
  -library "$SIM_LIB" -headers "$HEADERS_DIR" \
  -output "$OUT_XCFRAMEWORK"

echo "==> Embedding PrivacyInfo.xcprivacy into XCFramework slices"
for slice_dir in "$OUT_XCFRAMEWORK"/ios-*; do
  if [[ -d "$slice_dir" ]]; then
    cp "$PRIVACY_MANIFEST" "$slice_dir/PrivacyInfo.xcprivacy"
  fi
done

echo "==> Done:"
echo "    Swift bindings : $BINDINGS_DIR/sadaqa_core.swift"
echo "    XCFramework    : $OUT_XCFRAMEWORK"
