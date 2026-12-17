#!/bin/bash
# Builds unsigned Moalliq IPAs (iPhone + Apple TV) on macOS.
# Invoke via: bash scripts/build_ipa.sh
set -euo pipefail

cd "$(dirname "$0")/.."

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "error: xcodegen is not installed (brew install xcodegen)" >&2
  exit 1
fi

# Icons are stored as base64 text in the repo; decode before generating.
if [ -f Assets/icon-1024.b64 ]; then
  openssl base64 -d -in Assets/icon-1024.b64 \
    -out Assets.xcassets/AppIcon.appiconset/icon-1024.png
fi

# أيقونة Apple TV الطبقية وTop Shelf: طبقات PNG محفوظة b64 نصياً
# لأن دفع الموصل نصي فقط، وتُفك هنا إلى مواضعها في كتالوج الأصول.
TV_BRAND="TVAssets.xcassets/App Icon & Top Shelf Image.brandassets"
decode_tv_icon() {
  # $1 = ملف b64 في Assets/tv، $2 = وجهة PNG داخل الكتالوج
  if [ -f "Assets/tv/$1" ]; then
    mkdir -p "$(dirname "$2")"
    openssl base64 -d -in "Assets/tv/$1" -out "$2"
  fi
}
decode_tv_icon "icon-back.png.b64" \
  "$TV_BRAND/App Icon.imagestack/Back.imagestacklayer/Content.imageset/back.png"
decode_tv_icon "icon-back@2x.png.b64" \
  "$TV_BRAND/App Icon.imagestack/Back.imagestacklayer/Content.imageset/back@2x.png"
decode_tv_icon "icon-front.png.b64" \
  "$TV_BRAND/App Icon.imagestack/Front.imagestacklayer/Content.imageset/front.png"
decode_tv_icon "icon-front@2x.png.b64" \
  "$TV_BRAND/App Icon.imagestack/Front.imagestacklayer/Content.imageset/front@2x.png"
decode_tv_icon "icon-store-back.png.b64" \
  "$TV_BRAND/App Icon - App Store.imagestack/Back.imagestacklayer/Content.imageset/back.png"
decode_tv_icon "icon-store-front.png.b64" \
  "$TV_BRAND/App Icon - App Store.imagestack/Front.imagestacklayer/Content.imageset/front.png"
decode_tv_icon "top-shelf.png.b64" \
  "$TV_BRAND/Top Shelf Image.imageset/top-shelf.png"
decode_tv_icon "top-shelf-wide.png.b64" \
  "$TV_BRAND/Top Shelf Image Wide.imageset/top-shelf-wide.png"

# لا تدع actool يكتشف طبقة فارغة متأخراً: كل PNG مذكور في
# Contents.json يجب أن يوجد بعد فك b64 وأن يكون غير فارغ.
for tv_png in \
  "$TV_BRAND/App Icon.imagestack/Back.imagestacklayer/Content.imageset/back.png" \
  "$TV_BRAND/App Icon.imagestack/Back.imagestacklayer/Content.imageset/back@2x.png" \
  "$TV_BRAND/App Icon.imagestack/Front.imagestacklayer/Content.imageset/front.png" \
  "$TV_BRAND/App Icon.imagestack/Front.imagestacklayer/Content.imageset/front@2x.png" \
  "$TV_BRAND/App Icon - App Store.imagestack/Back.imagestacklayer/Content.imageset/back.png" \
  "$TV_BRAND/App Icon - App Store.imagestack/Front.imagestacklayer/Content.imageset/front.png" \
  "$TV_BRAND/Top Shelf Image.imageset/top-shelf.png" \
  "$TV_BRAND/Top Shelf Image Wide.imageset/top-shelf-wide.png"; do
  if [ ! -s "$tv_png" ]; then
    echo "error: ملف أيقونة Apple TV مفقود أو فارغ: $tv_png" >&2
    exit 1
  fi
done

xcodegen generate

if ! command -v pod >/dev/null 2>&1; then
  echo "CocoaPods غير موجود، جارٍ التثبيت عبر Homebrew..."
  brew install cocoapods
fi
echo "==> تثبيت MobileVLCKit وTVVLCKit عبر CocoaPods"
pod install

rm -rf build
mkdir -p build

build_target() {
  # $1 = scheme، $2 = destination، $3 = سجل البناء
  if ! xcodebuild \
    -workspace Moalliq.xcworkspace \
    -scheme "$1" \
    -configuration Release \
    -destination "$2" \
    -derivedDataPath build/DerivedData \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY="" \
    build > "$3" 2>&1; then
    echo "xcodebuild failed for $1. Errors:" >&2
    grep -E "error:" "$3" >&2 || tail -n 100 "$3" >&2
    exit 1
  fi
}

# تحقق حاسم قبل التغليف كما في Klash المجرب: إطار VLC مضمّن في
# الحزمة ومربوط مباشرة بثنائي التطبيق، فتوقّعه أداة توقيع
# المستخدم مع بقية الأطر المرتبطة بدل تخطيه.
verify_vlc() {
  # $1 = مسار .app، $2 = اسم الثنائي، $3 = اسم إطار VLC
  if [ ! -f "$1/Frameworks/$3.framework/$3" ]; then
    echo "error: $3.framework غير مضمّن في $1" >&2
    exit 1
  fi
  if ! otool -L "$1/$2" | grep -q "@rpath/$3.framework/$3"; then
    echo "error: ثنائي $2 لا يربط $3 مباشرة كما في Klash" >&2
    otool -L "$1/$2" >&2
    exit 1
  fi
  echo "==> تحقق: $3 مضمّن ومربوط مباشرة في $2"
}

package_ipa() {
  # $1 = مسار .app، $2 = اسم ملف IPA الناتج في build/
  rm -rf build/Payload "build/$2"
  mkdir -p build/Payload
  cp -R "$1" build/Payload/
  (cd build && zip -qry "$2" Payload)
  echo "Built build/$2"
  ls -lh "build/$2"
}

# آيفون
build_target Moalliq "generic/platform=iOS" build/xcodebuild.log
APP_PATH="build/DerivedData/Build/Products/Release-iphoneos/Moalliq.app"
if [ ! -d "$APP_PATH" ]; then
  echo "error: built app not found at $APP_PATH" >&2
  find build/DerivedData -name "*.app" -maxdepth 6 >&2 || true
  exit 1
fi
verify_vlc "$APP_PATH" Moalliq MobileVLCKit
package_ipa "$APP_PATH" Moalliq.ipa

# Apple TV
build_target MoalliqTV "generic/platform=tvOS" build/xcodebuild-tv.log
TV_APP_PATH="build/DerivedData/Build/Products/Release-appletvos/MoalliqTV.app"
if [ ! -d "$TV_APP_PATH" ]; then
  echo "error: built tvOS app not found at $TV_APP_PATH" >&2
  find build/DerivedData -name "*.app" -maxdepth 6 >&2 || true
  exit 1
fi
verify_vlc "$TV_APP_PATH" MoalliqTV TVVLCKit
package_ipa "$TV_APP_PATH" MoalliqTV.ipa
