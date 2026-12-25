#!/bin/bash
# Builds, ad hoc signs and zips the test app. Runs on macOS.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release --arch arm64
app="build/Translator Test.app"
rm -rf build
mkdir -p "$app/Contents/MacOS"
cp "$(swift build -c release --arch arm64 --show-bin-path)/TranslatorTest" "$app/Contents/MacOS/"
cp Info.plist "$app/Contents/"
codesign --force --sign - "$app"
codesign --verify --strict --verbose=2 "$app"
ditto -c -k --keepParent "$app" "build/Translator-Test.zip"
