#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

CONFIG_NAME="Local"
OUT_DIR=""
SKIP_TESTS=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --config)
      CONFIG_NAME="$2"
      shift 2
      ;;
    --out)
      OUT_DIR="$2"
      shift 2
      ;;
    --skip-tests)
      SKIP_TESTS=1
      shift
      ;;
    -h|--help)
      cat <<'USAGE'
Usage: Scripts/release.sh [--config Local|DeveloperID] [--out <dir>] [--skip-tests]

Builds a Release arm64 macintize.app, verifies its code signature and version,
packages .dmg (using diskutil image create) and .zip archives, writes
SHA256SUMS.txt, and prints Homebrew cask metadata.
USAGE
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

XCCONFIG="Config/${CONFIG_NAME}.xcconfig"
if [[ ! -f "$XCCONFIG" ]]; then
  echo "Missing xcconfig: $XCCONFIG" >&2
  exit 2
fi

VERSION="$(sed -nE 's/.*public static let version = "([^"]+)".*/\1/p' Sources/MacintizeCore/Utilities/MacintizeConstants.swift | head -n 1)"
if [[ -z "$VERSION" ]]; then
  echo "Failed to read version from MacintizeConstants.swift" >&2
  exit 1
fi

if [[ -z "$OUT_DIR" ]]; then
  OUT_DIR="$ROOT_DIR/build/release-v${VERSION}"
fi

DERIVED_DATA="$(mktemp -d "${TMPDIR:-/tmp}/macintize-dd.XXXXXX")"
STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/macintize-dmg.XXXXXX")"
trap 'rm -rf "$DERIVED_DATA" "$STAGE_DIR"' EXIT

echo "==> Packaging macintize v${VERSION} (${CONFIG_NAME})"

if [[ "$SKIP_TESTS" -eq 0 ]]; then
  echo "==> Running swift test"
  swift test
fi

echo "==> Building Release macintize.app"
xcodebuild \
  -project macintize.xcodeproj \
  -scheme macintize \
  -configuration Release \
  -xcconfig "$XCCONFIG" \
  -derivedDataPath "$DERIVED_DATA" \
  build

APP_PATH="${DERIVED_DATA}/Build/Products/Release/macintize.app"
if [[ ! -d "$APP_PATH" ]]; then
  echo "Built app not found at $APP_PATH" >&2
  exit 1
fi

PLIST_VERSION="$(defaults read "$APP_PATH/Contents/Info.plist" CFBundleShortVersionString)"
BASE_VERSION="${VERSION%%-*}"
if [[ "$PLIST_VERSION" != "$VERSION" && "$PLIST_VERSION" != "$BASE_VERSION" ]]; then
  echo "Version mismatch: Info.plist=${PLIST_VERSION}, MacintizeConstants=${VERSION}" >&2
  exit 1
fi

echo "==> Verifying strict code signature"
codesign --verify --deep --strict "$APP_PATH"

mkdir -p "$OUT_DIR"
rm -f "$OUT_DIR/macintize-${VERSION}-arm64.dmg" \
      "$OUT_DIR/macintize-${VERSION}-arm64.zip" \
      "$OUT_DIR/SHA256SUMS.txt"

ZIP_PATH="${OUT_DIR}/macintize-${VERSION}-arm64.zip"
DMG_PATH="${OUT_DIR}/macintize-${VERSION}-arm64.dmg"

echo "==> Creating ZIP archive"
ditto -c -k --sequesterRsrc --keepParent "$APP_PATH" "$ZIP_PATH"

echo "==> Creating DMG image with diskutil image create"
ditto "$APP_PATH" "$STAGE_DIR/macintize.app"
ln -s /Applications "$STAGE_DIR/Applications"
diskutil image create from \
  --format UDZO \
  --volumeName "macintize ${VERSION}" \
  "$STAGE_DIR" \
  "$DMG_PATH"

echo "==> Generating SHA256SUMS.txt"
(cd "$OUT_DIR" && shasum -a 256 "macintize-${VERSION}-arm64.dmg" "macintize-${VERSION}-arm64.zip" > SHA256SUMS.txt)

DMG_SHA256="$(awk '{print $1}' "$OUT_DIR/SHA256SUMS.txt" | head -n 1)"

echo ""
echo "==> Done! Artifacts written to: $OUT_DIR"
ls -lh "$OUT_DIR"
echo ""
cat "$OUT_DIR/SHA256SUMS.txt"
echo ""
echo "==> Homebrew Cask update (marinegundoctor/homebrew-tap -> Casks/macintize.rb):"
echo "  version \"${VERSION}\""
echo "  sha256 \"${DMG_SHA256}\""
