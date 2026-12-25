#!/bin/bash
# Builds the Apple silicon app, ad hoc signs it and zips it. Runs on macOS.
# Also leaves a copy in build/host that the build machine itself can start.
set -euo pipefail
cd "$(dirname "$0")"
rm -rf build

make_app() { # architecture, app path
  swift build -c release --arch "$1" --product Translator
  mkdir -p "$2/Contents/MacOS"
  cp "$(swift build -c release --arch "$1" --show-bin-path)/Translator" "$2/Contents/MacOS/"
  cp Info.plist "$2/Contents/"
  cp -R Resources "$2/Contents/Resources"
  codesign --force --sign - "$2"
  codesign --verify --strict --verbose=2 "$2"
  lipo -archs "$2/Contents/MacOS/Translator"
}

app="build/Translator.app"
make_app arm64 "$app"
ditto -c -k --keepParent "$app" "build/Translator.zip"
make_app "$(uname -m)" "build/host/Translator.app"
