#!/bin/bash
# Packages the Phonon runtime dylibs built by scripts/build_native.sh as a
# dynamic PhononCore.framework per platform, in one XCFramework each for iOS
# and macOS:
#
#   ios/phonon_flutter/Frameworks/PhononCore.xcframework     device arm64,
#                                                            simulator arm64 + x86_64
#   macos/phonon_flutter/Frameworks/PhononCore.xcframework   arm64 + x86_64
#
# Swift Package Manager and CocoaPods both link and embed it. A dynamic
# framework keeps its exported ptts_* symbols through the App Store archive's
# symbol stripping, so the Dart side finds them with DynamicLibrary.process().
# A static archive linked into the app executable would lose them.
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

# macOS: a versioned framework.
fw="$WORK/macos/PhononCore.framework"
mkdir -p "$fw/Versions/A/Resources" "$fw/Versions/A/Headers" "$fw/Versions/A/Modules"
lipo -create \
  "$T/aarch64-apple-darwin/release/libptts_ffi.dylib" \
  "$T/x86_64-apple-darwin/release/libptts_ffi.dylib" \
  -output "$fw/Versions/A/PhononCore"
install_name_tool -id @rpath/PhononCore.framework/Versions/A/PhononCore "$fw/Versions/A/PhononCore"
strip -x "$fw/Versions/A/PhononCore"
cp third_party/xn-ptts/ptts.h "$fw/Versions/A/Headers/"
printf 'framework module PhononCore {\n  header "ptts.h"\n  export *\n}\n' > "$fw/Versions/A/Modules/module.modulemap"
plist "$fw/Versions/A/Resources/Info.plist" LSMinimumSystemVersion 15.0 MacOSX
ln -s A "$fw/Versions/Current"
for f in PhononCore Headers Modules Resources; do ln -s "Versions/Current/$f" "$fw/$f"; done

rm -rf ios/phonon_flutter/Frameworks/PhononCore.xcframework macos/phonon_flutter/Frameworks/PhononCore.xcframework
mkdir -p ios/phonon_flutter/Frameworks macos/phonon_flutter/Frameworks
xcodebuild -create-xcframework \
  -framework "$WORK/ios-device/PhononCore.framework" \
  -framework "$WORK/ios-simulator/PhononCore.framework" \
  -output ios/phonon_flutter/Frameworks/PhononCore.xcframework
xcodebuild -create-xcframework \
  -framework "$WORK/macos/PhononCore.framework" \
  -output macos/phonon_flutter/Frameworks/PhononCore.xcframework
