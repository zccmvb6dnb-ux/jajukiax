#!/bin/bash
# Builds "RTR Monitor.app" (universal: Apple Silicon + Intel). Runs on macOS (GitHub Actions runner).
set -euo pipefail
cd "$(dirname "$0")"

APP="RTR Monitor.app"
BIN="RTRMonitor"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
SDK="$(xcrun --show-sdk-path --sdk macosx)"

rm -rf build && mkdir -p build
swiftc --version

compile() {
  local arch="$1"
  if ! swiftc -O -swift-version 5 -parse-as-library \
      -target "${arch}-apple-macos13.0" -sdk "$SDK" \
      Sources/*.swift -o "build/${BIN}-${arch}" > "build/log-${arch}.txt" 2>&1; then
    cat "build/log-${arch}.txt"
    grep -E "error:" "build/log-${arch}.txt" | head -20 | while IFS= read -r line; do echo "::error::${line}"; done
    exit 1
  fi
  cat "build/log-${arch}.txt"
}

compile arm64
compile x86_64
lipo -create "build/${BIN}-arm64" "build/${BIN}-x86_64" -output "build/${BIN}"

# App icon
ICONSET="build/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s icon-1024.png --out "$ICONSET/icon_${s}x${s}.png" > /dev/null
  d=$((s * 2))
  sips -z $d $d icon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" > /dev/null
done
iconutil -c icns "$ICONSET" -o build/AppIcon.icns

# Bundle
CONTENTS="build/${APP}/Contents"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
cp "build/${BIN}" "$CONTENTS/MacOS/${BIN}"
cp Info.plist "$CONTENTS/Info.plist"
cp build/AppIcon.icns "$CONTENTS/Resources/AppIcon.icns"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" "$CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${BUILD_NUMBER}" "$CONTENTS/Info.plist"

# Ad-hoc signature (no Apple Developer account)
codesign --force --deep --sign - "build/${APP}"
codesign --verify --verbose "build/${APP}"

(cd build && ditto -c -k --sequesterRsrc --keepParent "${APP}" RTR-Monitor.zip)
ls -la build/RTR-Monitor.zip
