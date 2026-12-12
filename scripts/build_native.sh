#!/bin/bash
# Builds the Phonon runtime (gradium-ai/xn-ptts) this plugin ships, # and copies
# it where the platform build files expect it:
#
#   android/src/main/jniLibs/<abi>/libptts_ffi.so   arm64-v8a, x86_64
#   ios/Frameworks/PhononCore.xcframework           static, device + arm64 simulator
#   macos/Libraries/libptts_ffi.dylib               dynamic, arm64 + x86_64
#
# Runs on macOS. Needs Rust (the version pinned below, with cargo-ndk for
# Android), Xcode and an Android NDK. The toolchain is selected with RUSTUP_TOOLCHAIN, so the
# default one is left alone. Every build starts from a clean target directory: mixing
# target directories between toolchains leaves proc-macro artifacts that rustc
# cannot load.
#
# Usage: scripts/build_native.sh [ndk_dir]
set -euo pipefail
cd "$(dirname "$0")/.."

TAG=v0.8.4
TOOLCHAIN=1.100.1
REPO=https://github.com/gradium-ai/xn-ptts.git
NDK="${1:-${ANDROID_NDK_HOME:-}}"
WORK=build/xn-ptts

rustup toolchain install "$TOOLCHAIN" --no-self-update
export PATH="$HOME/.cargo/bin:$PATH" RUSTUP_TOOLCHAIN="$TOOLCHAIN"
cargo install cargo-ndk --locked
rustup target add \
  aarch64-linux-android x86_64-linux-android \
  aarch64-apple-ios aarch64-apple-ios-sim aarch64-apple-darwin \
  aarch64-apple-ios-macabi x86_64-apple-darwin

rm -rf "$WORK" ios/Frameworks/PhononCore.xcframework macos/Libraries/libptts_ffi.dylib
git clone --depth 1 --branch "$TAG" "$REPO" "$WORK"

# ---- Android ----------------------------------------------------------------
[ -n "$NDK" ] || { echo "pass the NDK directory (or set ANDROID_NDK_HOME)" >&2; exit 1; }
(cd "$WORK" && CARGO_TARGET_DIR=target/ndk ANDROID_NDK_HOME="$NDK" ./android/build.sh)
mkdir -p android/src/main/jniLibs/arm64-v8a android/src/main/jniLibs/x86_64
cp "$WORK"/android/jniLibs/arm64-v8a/libptts_ffi.so android/src/main/jniLibs/arm64-v8a/
cp "$WORK"/android/jniLibs/x86_64/libptts_ffi.so android/src/main/jniLibs/x86_64/

# ---- Apple ------------------------------------------------------------------
# xn picks its CPU kernels at compile time, and the repository's .cargo/config
# asks for the build machine's CPU. Per-target flags override that for the
# target only (android/build.sh does the same for Android).
unset RUSTFLAGS CARGO_ENCODED_RUSTFLAGS
export IPHONEOS_DEPLOYMENT_TARGET=18.0 MACOSX_DEPLOYMENT_TARGET=15.0
BASE="-C debuginfo=0"
export CARGO_TARGET_AARCH64_APPLE_IOS_RUSTFLAGS="$BASE"
export CARGO_TARGET_AARCH64_APPLE_IOS_SIM_RUSTFLAGS="$BASE"
export CARGO_TARGET_AARCH64_APPLE_DARWIN_RUSTFLAGS="$BASE"
export CARGO_TARGET_AARCH64_APPLE_IOS_MACABI_RUSTFLAGS="$BASE"
export CARGO_TARGET_X86_64_APPLE_DARWIN_RUSTFLAGS="-C target-feature=-avx,-avx2"

# `kai` adds Arm's KleidiAI kernels for the speech-to-text linears (a no-op on
# chips without them). `accelerate` is left out: it is speech-to-text only, and
# in a static archive it makes every app link Accelerate.
for t in aarch64-apple-ios aarch64-apple-ios-sim aarch64-apple-darwin aarch64-apple-ios-macabi; do
  echo "building $t"
  (cd "$WORK" && cargo build --release -p ptts-ffi --features kai --target "$t")
done
echo "building x86_64-apple-darwin"
(cd "$WORK" && cargo build --release -p ptts-ffi --target x86_64-apple-darwin)

LIB="$WORK/target"
mkdir -p ios/Frameworks macos/Libraries third_party/xn-ptts
rm -rf ios/Frameworks/PhononCore.xcframework macos/Libraries/libptts_ffi.dylib
xcodebuild -create-xcframework \
  -library "$LIB/aarch64-apple-ios/release/libptts_ffi.a" -headers "$WORK/ptts-ffi/include" \
  -library "$LIB/aarch64-apple-ios-sim/release/libptts_ffi.a" -headers "$WORK/ptts-ffi/include" \
  -output ios/Frameworks/PhononCore.xcframework
lipo -create \
  "$LIB/aarch64-apple-darwin/release/libptts_ffi.dylib" \
  "$LIB/x86_64-apple-darwin/release/libptts_ffi.dylib" \
  -output macos/Libraries/libptts_ffi.dylib
install_name_tool -id '@rpath/libptts_ffi.dylib' macos/Libraries/libptts_ffi.dylib
# Local symbols only: the exported ptts_* entry points stay.
strip -x macos/Libraries/libptts_ffi.dylib ios/Frameworks/PhononCore.xcframework/*/libptts_ffi.a
cp "$WORK/LICENSE-MIT" "$WORK/LICENSE-APACHE" "$WORK/ptts-ffi/include/ptts.h" third_party/xn-ptts/

echo "done"
