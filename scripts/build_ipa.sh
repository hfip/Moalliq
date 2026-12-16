#!/bin/bash
# Builds an unsigned Sawtna IPA on macOS.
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

# Piper Arabic voice model: downloaded at build time and bundled into the
# IPA as a folder reference. It is not stored in the repository.
MODEL_DIR="App/Resources/PiperModel"
MODEL_URL="https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/vits-piper-ar_JO-kareem-low.tar.bz2"
if [ -f "$MODEL_DIR/ar_JO-kareem-low.onnx" ] && [ -f "$MODEL_DIR/tokens.txt" ] && [ -d "$MODEL_DIR/espeak-ng-data" ]; then
  echo "Piper model already present in $MODEL_DIR"
else
  echo "Downloading Piper Arabic voice model..."
  MODEL_TMP="$(mktemp -d)"
  trap 'rm -rf "$MODEL_TMP"' EXIT
  curl -fL --retry 3 --retry-delay 2 -o "$MODEL_TMP/model.tar.bz2" "$MODEL_URL"
  tar xjf "$MODEL_TMP/model.tar.bz2" -C "$MODEL_TMP"
  if [ ! -d "$MODEL_TMP/vits-piper-ar_JO-kareem-low" ]; then
    echo "error: extracted Piper model folder not found" >&2
    find "$MODEL_TMP" -maxdepth 2 >&2 || true
    exit 1
  fi
  mkdir -p "$MODEL_DIR"
  cp -R "$MODEL_TMP/vits-piper-ar_JO-kareem-low/." "$MODEL_DIR/"
fi
for required in "$MODEL_DIR/ar_JO-kareem-low.onnx" "$MODEL_DIR/tokens.txt"; do
  if [ ! -f "$required" ]; then
    echo "error: missing Piper model file $required" >&2
    exit 1
  fi
done
if [ ! -d "$MODEL_DIR/espeak-ng-data" ]; then
  echo "error: missing Piper model directory $MODEL_DIR/espeak-ng-data" >&2
  exit 1
fi
echo "Piper model size:"
du -sh "$MODEL_DIR"

xcodegen generate

rm -rf build
mkdir -p build

if ! xcodebuild \
  -project Sawtna.xcodeproj \
  -scheme Sawtna \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  build > build/xcodebuild.log 2>&1; then
  echo "xcodebuild failed. Errors:" >&2
  grep -E "error:" build/xcodebuild.log >&2 || tail -n 100 build/xcodebuild.log >&2
  exit 1
fi

APP_PATH="build/DerivedData/Build/Products/Release-iphoneos/Sawtna.app"
if [ ! -d "$APP_PATH" ]; then
  echo "error: built app not found at $APP_PATH" >&2
  find build/DerivedData -name "*.app" -maxdepth 6 >&2 || true
  exit 1
fi

rm -rf build/Payload build/Sawtna.ipa
mkdir -p build/Payload
cp -R "$APP_PATH" build/Payload/
(cd build && zip -qry Sawtna.ipa Payload)

echo "Built build/Sawtna.ipa"
ls -lh build/Sawtna.ipa
