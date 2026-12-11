#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
BUILD_DIR="${TMPDIR:-/tmp}/ketik-build"
DEST="${1:-./dist}"
mkdir -p "$BUILD_DIR" "$DEST"
DEST="$(cd "$DEST" && pwd)"
APP="$DEST/Ketik.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
export CLANG_MODULE_CACHE_PATH="$BUILD_DIR/clang-cache"
export SWIFT_MODULECACHE_PATH="$BUILD_DIR/swift-cache"
TEST_TARGET="$(uname -m)-apple-macosx13.0"
xcrun swiftc -swift-version 5 -target "$TEST_TARGET" TypingCore.swift TypingPlan.swift Tests.swift -o "$BUILD_DIR/KetikTests"
"$BUILD_DIR/KetikTests"
xcrun swiftc -swift-version 5 -target "$TEST_TARGET" TypingCore.swift TypingPlan.swift PlanTests.swift -o "$BUILD_DIR/KetikPlanTests"
"$BUILD_DIR/KetikPlanTests"
xcrun swiftc -swift-version 5 -target "$TEST_TARGET" NativeKeyboard.swift KeyboardTests.swift -o "$BUILD_DIR/KetikKeyboardTests"
"$BUILD_DIR/KetikKeyboardTests"
xcrun swiftc -swift-version 5 -target "$TEST_TARGET" TypingCore.swift TypingPlan.swift NativeKeyboard.swift GlobalHotkeys.swift TypingController.swift ControllerTests.swift -o "$BUILD_DIR/KetikControllerTests"
"$BUILD_DIR/KetikControllerTests"
for ARCH in arm64 x86_64; do
    xcrun swiftc -swift-version 5 -O -whole-module-optimization \
        -target "$ARCH-apple-macosx13.0" \
        TypingCore.swift TypingPlan.swift NativeKeyboard.swift GlobalHotkeys.swift TypingController.swift Ketik.swift \
        -o "$BUILD_DIR/Ketik-$ARCH"
done
xcrun lipo -create "$BUILD_DIR/Ketik-arm64" "$BUILD_DIR/Ketik-x86_64" -output "$APP/Contents/MacOS/Ketik"
cp Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
codesign --force --sign - --identifier local.ketik.desktop "$APP"
codesign --verify --strict "$APP"
echo "Built: $APP"
