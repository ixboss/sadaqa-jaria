#!/usr/bin/env bash
# Reproducible macOS build script for SadaqaCoreFFI.xcframework
# Builds crates/core for iOS device (arm64) + universal iOS Simulator (arm64 + x86_64),
# runs pinned uniffi-bindgen (=0.33.0), packages SadaqaCoreFFI.xcframework via xcodebuild,
# embeds PrivacyInfo.xcprivacy into every slice, and copies sadaqa_core.swift into iOS V2.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

PRIVACY_MANIFEST="$ROOT_DIR/apps/ios-native/Support/PrivacyInfo.xcprivacy"
BINDINGS_DIR="$ROOT_DIR/crates/core/bindings/swift"
HEADERS_DIR="$ROOT_DIR/crates/core/bindings/headers"
IOS_GENERATED_DIR="$ROOT_DIR/apps/ios-native/Core/V2/Generated"
SIM_UNIVERSAL_DIR="$ROOT_DIR/target/ios-sim-universal"
SIM_UNIVERSAL_LIB="$SIM_UNIVERSAL_DIR/libsadaqa_core.a"
OUT_XCFRAMEWORK="$ROOT_DIR/apps/ios-native/Frameworks/SadaqaCoreFFI.xcframework"

IOS_DEVICE_TARGET="aarch64-apple-ios"
IOS_SIM_ARM64_TARGET="aarch64-apple-ios-sim"
IOS_SIM_X64_TARGET="x86_64-apple-ios"

die() {
  echo "ERROR: $*" >&2
  exit 1
}

command -v cargo >/dev/null 2>&1 || die "cargo not found in PATH"
command -v rustup >/dev/null 2>&1 || die "rustup not found in PATH"
command -v lipo >/dev/null 2>&1 || die "lipo not found (macOS Xcode Command Line Tools required)"
command -v xcodebuild >/dev/null 2>&1 || die "xcodebuild not found (macOS + Xcode required)"
[[ -f "$PRIVACY_MANIFEST" ]] || die "missing privacy manifest: $PRIVACY_MANIFEST"

INSTALLED_TARGETS="$(rustup target list --installed)"
for tgt in "$IOS_DEVICE_TARGET" "$IOS_SIM_ARM64_TARGET" "$IOS_SIM_X64_TARGET"; do
  if ! grep -qx "$tgt" <<< "$INSTALLED_TARGETS"; then
    die "missing rustup target '$tgt' — install with: rustup target add $IOS_DEVICE_TARGET $IOS_SIM_ARM64_TARGET $IOS_SIM_X64_TARGET"
  fi
done

echo "==> Building sadaqa-core (release) for $IOS_DEVICE_TARGET, $IOS_SIM_ARM64_TARGET, and $IOS_SIM_X64_TARGET"
cargo build --release -p sadaqa-core --target "$IOS_DEVICE_TARGET"
cargo build --release -p sadaqa-core --target "$IOS_SIM_ARM64_TARGET"
cargo build --release -p sadaqa-core --target "$IOS_SIM_X64_TARGET"

DEVICE_LIB="$ROOT_DIR/target/$IOS_DEVICE_TARGET/release/libsadaqa_core.a"
SIM_ARM64_LIB="$ROOT_DIR/target/$IOS_SIM_ARM64_TARGET/release/libsadaqa_core.a"
SIM_X64_LIB="$ROOT_DIR/target/$IOS_SIM_X64_TARGET/release/libsadaqa_core.a"
[[ -f "$DEVICE_LIB" ]] || die "expected staticlib missing: $DEVICE_LIB"
[[ -f "$SIM_ARM64_LIB" ]] || die "expected staticlib missing: $SIM_ARM64_LIB"
[[ -f "$SIM_X64_LIB" ]] || die "expected staticlib missing: $SIM_X64_LIB"

echo "==> Combining simulator staticlibs (arm64 + x86_64) via lipo"
mkdir -p "$SIM_UNIVERSAL_DIR"
rm -f "$SIM_UNIVERSAL_LIB"
lipo -create "$SIM_ARM64_LIB" "$SIM_X64_LIB" -output "$SIM_UNIVERSAL_LIB"
[[ -f "$SIM_UNIVERSAL_LIB" ]] || die "expected universal simulator staticlib missing: $SIM_UNIVERSAL_LIB"

echo "==> Generating Swift bindings via pinned in-repo uniffi-bindgen (=0.33.0)"
rm -rf "$BINDINGS_DIR" "$HEADERS_DIR"
mkdir -p "$BINDINGS_DIR" "$HEADERS_DIR"

cargo run --release -p sadaqa-core --bin uniffi-bindgen -- generate \
  --library "$DEVICE_LIB" \
  --language swift \
  --out-dir "$BINDINGS_DIR"

[[ -f "$BINDINGS_DIR/sadaqa_core.swift" ]] || die "expected Swift bindings missing: $BINDINGS_DIR/sadaqa_core.swift"
cp "$BINDINGS_DIR/sadaqa_coreFFI.h" "$HEADERS_DIR/"
cp "$BINDINGS_DIR/sadaqa_coreFFI.modulemap" "$HEADERS_DIR/module.modulemap"

echo "==> Copying sadaqa_core.swift to $IOS_GENERATED_DIR"
mkdir -p "$IOS_GENERATED_DIR"
cp "$BINDINGS_DIR/sadaqa_core.swift" "$IOS_GENERATED_DIR/sadaqa_core.swift"

echo "==> Packaging universal $OUT_XCFRAMEWORK"
mkdir -p "$(dirname "$OUT_XCFRAMEWORK")"
rm -rf "$OUT_XCFRAMEWORK"

xcodebuild -create-xcframework \
  -library "$DEVICE_LIB" -headers "$HEADERS_DIR" \
  -library "$SIM_UNIVERSAL_LIB" -headers "$HEADERS_DIR" \
  -output "$OUT_XCFRAMEWORK"

echo "==> Embedding PrivacyInfo.xcprivacy into XCFramework slices"
SLICE_COUNT=0
for slice_dir in "$OUT_XCFRAMEWORK"/ios-*; do
  if [[ -d "$slice_dir" ]]; then
    cp "$PRIVACY_MANIFEST" "$slice_dir/PrivacyInfo.xcprivacy"
    SLICE_COUNT=$((SLICE_COUNT + 1))
  fi
done
[[ "$SLICE_COUNT" -ge 2 ]] || die "expected at least 2 XCFramework slices, found $SLICE_COUNT"

echo "==> Done:"
echo "    Universal sim  : $SIM_UNIVERSAL_LIB"
echo "    Swift bindings : $IOS_GENERATED_DIR/sadaqa_core.swift"
echo "    XCFramework    : $OUT_XCFRAMEWORK ($SLICE_COUNT slices)"
echo "    Next step      : node scripts/enable-ios-rust-link.mjs && (cd apps/ios-native && xcodegen generate)"
