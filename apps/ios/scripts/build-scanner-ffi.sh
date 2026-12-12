#!/usr/bin/env bash
# Builds the scanner bridge (crates/scanner-ffi) for the iOS app, on a Mac:
#   ScannerBridge/ScannerFFI.xcframework           static library, device + Apple-silicon simulator
#   ScannerBridge/Generated/scanner_ffi.swift      UniFFI Swift bindings (the ScannerBridge framework's source)
#   ScannerBridge/Generated/include/               the C header and module map they import (scanner_ffiFFI)
# Nothing it writes is committed. Run it before `xcodegen generate`.
set -euo pipefail

ios_folder="$(cd "$(dirname "$0")/.." && pwd)"
repository="$(cd "$ios_folder/../.." && pwd)"
bridge="$ios_folder/ScannerBridge"
generated="$bridge/Generated"
targets=(aarch64-apple-ios aarch64-apple-ios-sim)

export IPHONEOS_DEPLOYMENT_TARGET=17.0
cd "$repository"

if command -v rustup >/dev/null; then
  rustup target add "${targets[@]}"
fi

for target in "${targets[@]}"; do
  cargo build --locked --release -p scanner-ffi --lib --target "$target"
done

# Library mode reads the interface from a host build of the same crate.
cargo build --locked --release -p scanner-ffi --lib
host_library="target/release/libscanner_ffi.dylib"
[ -f "$host_library" ] || host_library="target/release/libscanner_ffi.so"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cargo run --locked --release -p scanner-ffi --features bindgen --bin uniffi-bindgen -- \
  generate "$host_library" --language swift --out-dir "$work" --no-format

rm -rf "$generated" "$bridge/ScannerFFI.xcframework"
mkdir -p "$generated/include"
cp "$work/scanner_ffi.swift" "$generated/scanner_ffi.swift"
cp "$work/scanner_ffiFFI.h" "$generated/include/scanner_ffiFFI.h"
cp "$work/scanner_ffiFFI.modulemap" "$generated/include/module.modulemap"

xcodebuild -create-xcframework \
  -library "target/aarch64-apple-ios/release/libscanner_ffi.a" \
  -library "target/aarch64-apple-ios-sim/release/libscanner_ffi.a" \
  -output "$bridge/ScannerFFI.xcframework"

echo "Scanner bridge built:"
find "$bridge" -maxdepth 3 -not -path '*/Headers*' | sort
