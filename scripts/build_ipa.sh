#!/bin/bash
# Builds an unsigned Moalliq IPA on macOS.
# Invoke via: bash scripts/build_ipa.sh
set -euo pipefail

cd "$(dirname "$0")/.."

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "error: xcodegen is not installed (brew install xcodegen)" >&2
  exit 1
fi

# Icon is stored as base64 text in the repo; decode it before generating.
if [ -f Assets/icon-1024.b64 ]; then
  openssl base64 -d -in Assets/icon-1024.b64 \
    -out Assets.xcassets/AppIcon.appiconset/icon-1024.png
fi

xcodegen generate

if ! command -v pod >/dev/null 2>&1; then
  echo "CocoaPods غير موجود، جارٍ التثبيت عبر Homebrew..."
  brew install cocoapods
fi
echo "==> تثبيت MobileVLCKit عبر CocoaPods"
pod install

rm -rf build
mkdir -p build

if ! xcodebuild \
  -workspace Moalliq.xcworkspace \
  -scheme Moalliq \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build > build/xcodebuild.log 2>&1; then
  echo "xcodebuild failed. Errors:" >&2
  grep -E "error:" build/xcodebuild.log >&2 || tail -n 100 build/xcodebuild.log >&2
  exit 1
fi

APP_PATH="build/DerivedData/Build/Products/Release-iphoneos/Moalliq.app"
if [ ! -d "$APP_PATH" ]; then
  echo "error: built app not found at $APP_PATH" >&2
  find build/DerivedData -name "*.app" -maxdepth 6 >&2 || true
  exit 1
fi

# تحقق حاسم قبل التغليف كما في Klash المجرب: الإطار مضمّن في
# الحزمة ومربوط مباشرة بثنائي التطبيق، فتوقّعه أداة توقيع
# المستخدم مع بقية الأطر المرتبطة بدل تخطيه.
if [ ! -f "$APP_PATH/Frameworks/MobileVLCKit.framework/MobileVLCKit" ]; then
  echo "error: MobileVLCKit.framework غير مضمّن في التطبيق" >&2
  exit 1
fi
if ! otool -L "$APP_PATH/Moalliq" | grep -q "@rpath/MobileVLCKit.framework/MobileVLCKit"; then
  echo "error: ثنائي التطبيق لا يربط MobileVLCKit مباشرة كما في Klash" >&2
  otool -L "$APP_PATH/Moalliq" >&2
  exit 1
fi
echo "==> تحقق: MobileVLCKit مضمّن ومربوط مباشرة كما في Klash"

rm -rf build/Payload build/Moalliq.ipa
mkdir -p build/Payload
cp -R "$APP_PATH" build/Payload/
(cd build && zip -qry Moalliq.ipa Payload)

echo "Built build/Moalliq.ipa"
ls -lh build/Moalliq.ipa
