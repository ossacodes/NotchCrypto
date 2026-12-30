#!/bin/zsh
# Build NotchCrypto (Release) and copy a ready-to-run app to ./NotchCrypto.app
set -e
cd "$(dirname "$0")"

xcodebuild -project NotchCrypto.xcodeproj -scheme NotchCrypto -configuration Release \
  build CODE_SIGNING_ALLOWED=NO

APP=$(ls -d ~/Library/Developer/Xcode/DerivedData/NotchCrypto-*/Build/Products/Release/NotchCrypto.app)
codesign --force --deep --sign - "$APP"

rm -rf ./NotchCrypto.app
cp -R "$APP" ./NotchCrypto.app
echo ""
echo "✓ Built ./NotchCrypto.app"
echo "  Run it with:  open ./NotchCrypto.app"
echo "  (It lives in the menu bar / notch — hover your MacBook notch to expand.)"
