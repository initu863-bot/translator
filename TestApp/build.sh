#!/bin/bash
# Builds the Apple silicon test app, ad hoc signs it and zips it. Runs on macOS.
# Also leaves a copy in build/host that the build machine itself can start.
set -euo pipefail
cd "$(dirname "$0")"
rm -rf build

make_app() { # architecture, app path
  swift build -c release --arch "$1"
  mkdir -p "$2/Contents/MacOS"
  cp "$(swift build -c release --arch "$1" --show-bin-path)/TranslatorTest" "$2/Contents/MacOS/"
  cp Info.plist "$2/Contents/"
  codesign --force --sign - "$2"
  codesign --verify --strict --verbose=2 "$2"
  lipo -archs "$2/Contents/MacOS/TranslatorTest"
}

app="build/Translator Test.app"
make_app arm64 "$app"
ditto -c -k --keepParent "$app" "build/Translator-Test.zip"
make_app "$(uname -m)" "build/host/Translator Test.app"
