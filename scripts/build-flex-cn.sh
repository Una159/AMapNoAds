#!/bin/bash
set -euo pipefail
revision=c247499017292ceb1026cbd50d1de6d22c783b40
work="$1"
mkdir -p "$work"
archive="$work/libFLEX.a"
if [[ -f "$work/$revision.ready" && -s "$archive" ]] && xcrun lipo "$archive" -verify_arch arm64 arm64e; then
    exit 0
fi
src="$work/source"
if [[ ! -d "$src/.git" ]]; then git init -q "$src"; fi
git -C "$src" fetch --depth=1 https://github.com/Una159/FLEX-CN.git "$revision"
git -C "$src" checkout -q --detach FETCH_HEAD
test "$(git -C "$src" rev-parse HEAD)" = "$revision"
# Build device objects only. Never reuse the simulator slice for arm64e.
unset ARCHS SDKROOT PLATFORM_NAME EFFECTIVE_PLATFORM_NAME
xcodebuild -project "$src/FLEX.xcodeproj" -scheme FLEX -configuration Debug \
    -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath "$work/derived" \
    "CONFIGURATION_BUILD_DIR=$work/product" 'ARCHS=arm64 arm64e' ONLY_ACTIVE_ARCH=NO \
    MACH_O_TYPE=staticlib CODE_SIGNING_ALLOWED=NO IPHONEOS_DEPLOYMENT_TARGET=15.0 build
bin="$work/product/FLEX.framework/FLEX"
xcrun lipo "$bin" -verify_arch arm64 arm64e
for arch in arm64 arm64e; do
    xcrun lipo "$bin" -thin "$arch" -output "$work/$arch.a"
    xcrun ar -t "$work/$arch.a" > /dev/null
    xcrun nm -gU "$work/$arch.a" > "$work/$arch.symbols"
    grep -Fq '_OBJC_CLASS_$_FLEXManager' "$work/$arch.symbols"
done
cp "$bin" "$archive"
touch "$work/$revision.ready"
