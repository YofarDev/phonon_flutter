#!/bin/bash
# Packages the Phonon runtime dylibs built by scripts/build_native.sh in one
# XCFramework each for iOS and macOS:
#
#   ios/phonon_flutter/Frameworks/PhononCore.xcframework     PhononCore.framework,
#       device arm64, simulator arm64 + x86_64
#   macos/phonon_flutter/Frameworks/PhononCore.xcframework   libPhononCore.dylib,
#       arm64 + x86_64
#
# Dynamic, so the exported ptts_* symbols survive the App Store archive's
# symbol stripping and the Dart side finds them with DynamicLibrary.process();
# a static archive linked into the app executable would lose them.
#
# macOS gets a plain dylib, not a framework: a macOS framework is a versioned
# bundle made of symlinks, which pub turns into copies when it packs the
# plugin, and codesign then rejects ("bundle format is ambiguous"). iOS
# frameworks are flat, with no symlinks.
#
# Usage: scripts/package_apple.sh [cargo target dir]   (default build/xn-ptts/target)
set -euo pipefail
cd "$(dirname "$0")/.."

T="${1:-build/xn-ptts/target}"
WORK=build/apple-frameworks
VERSION=0.8.4
rm -rf "$WORK"
mkdir -p "$WORK"

plist() { # $1 = output path, $2 = minimum OS key, $3 = version, $4 = platform
  cat > "$1" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>PhononCore</string>
  <key>CFBundleIdentifier</key><string>fr.yofardev.phonon.PhononCore</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>PhononCore</string>
  <key>CFBundlePackageType</key><string>FMWK</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>CFBundleSupportedPlatforms</key><array><string>$4</string></array>
  <key>$2</key><string>$3</string>
</dict>
</plist>
EOF
}

# iOS: a flat framework. $1 = name, $2 = platform, rest = dylibs to merge.
ios_framework() {
  local name="$1" platform="$2"; shift 2
  local fw="$WORK/$name/PhononCore.framework"
  mkdir -p "$fw/Headers" "$fw/Modules"
  lipo -create "$@" -output "$fw/PhononCore"
  install_name_tool -id @rpath/PhononCore.framework/PhononCore "$fw/PhononCore"
  strip -x "$fw/PhononCore"
  cp third_party/xn-ptts/ptts.h "$fw/Headers/"
  printf 'framework module PhononCore {\n  header "ptts.h"\n  export *\n}\n' > "$fw/Modules/module.modulemap"
  plist "$fw/Info.plist" MinimumOSVersion 18.0 "$platform"
}

ios_framework ios-device iPhoneOS "$T/aarch64-apple-ios/release/libptts_ffi.dylib"
ios_framework ios-simulator iPhoneSimulator \
  "$T/aarch64-apple-ios-sim/release/libptts_ffi.dylib" \
  "$T/x86_64-apple-ios/release/libptts_ffi.dylib"

# macOS: a dylib, with the header next to it.
mkdir -p "$WORK/macos/include"
lipo -create \
  "$T/aarch64-apple-darwin/release/libptts_ffi.dylib" \
  "$T/x86_64-apple-darwin/release/libptts_ffi.dylib" \
  -output "$WORK/macos/libPhononCore.dylib"
install_name_tool -id @rpath/libPhononCore.dylib "$WORK/macos/libPhononCore.dylib"
strip -x "$WORK/macos/libPhononCore.dylib"
cp third_party/xn-ptts/ptts.h "$WORK/macos/include/"

rm -rf ios/phonon_flutter/Frameworks/PhononCore.xcframework macos/phonon_flutter/Frameworks/PhononCore.xcframework
mkdir -p ios/phonon_flutter/Frameworks macos/phonon_flutter/Frameworks
xcodebuild -create-xcframework \
  -framework "$WORK/ios-device/PhononCore.framework" \
  -framework "$WORK/ios-simulator/PhononCore.framework" \
  -output ios/phonon_flutter/Frameworks/PhononCore.xcframework
xcodebuild -create-xcframework \
  -library "$WORK/macos/libPhononCore.dylib" -headers "$WORK/macos/include" \
  -output macos/phonon_flutter/Frameworks/PhononCore.xcframework
