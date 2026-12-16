#!/usr/bin/env bash
set -euo pipefail

APP_NAME="Fetch TV Windows"
EXEC_NAME="FetchTVWindows"
VERSION="${1:-1.0.1}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="${SCRIPT_DIR}/build"
APP_BUNDLE="${SCRIPT_DIR}/${APP_NAME}.app"
ZIP_NAME="Fetch-TV-Windows-v${VERSION}-macOS.zip"

rm -rf "${BUILD_DIR}" "${APP_BUNDLE}" "${SCRIPT_DIR}/${ZIP_NAME}"
mkdir -p "${BUILD_DIR}"

echo "Compiling arm64 binary..."
swiftc -O -target arm64-apple-macos13.0 \
  -framework AppKit \
  -framework ApplicationServices \
  -framework CoreGraphics \
  -framework Foundation \
  "${SCRIPT_DIR}/main.swift" \
  -o "${BUILD_DIR}/${EXEC_NAME}-arm64"

echo "Compiling x86_64 binary..."
swiftc -O -target x86_64-apple-macos13.0 \
  -framework AppKit \
  -framework ApplicationServices \
  -framework CoreGraphics \
  -framework Foundation \
  "${SCRIPT_DIR}/main.swift" \
  -o "${BUILD_DIR}/${EXEC_NAME}-x86_64"

echo "Creating Universal Binary..."
lipo -create \
  "${BUILD_DIR}/${EXEC_NAME}-arm64" \
  "${BUILD_DIR}/${EXEC_NAME}-x86_64" \
  -output "${BUILD_DIR}/${EXEC_NAME}"

echo "Assembling ${APP_NAME}.app..."
mkdir -p "${APP_BUNDLE}/Contents/MacOS" "${APP_BUNDLE}/Contents/Resources"
cp "${BUILD_DIR}/${EXEC_NAME}" "${APP_BUNDLE}/Contents/MacOS/${EXEC_NAME}"
chmod +x "${APP_BUNDLE}/Contents/MacOS/${EXEC_NAME}"
cp "${SCRIPT_DIR}/Info.plist" "${APP_BUNDLE}/Contents/Info.plist"
cp "${SCRIPT_DIR}/AppIcon.icns" "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"

SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development:[^"]*\)".*/\1/p' | head -n 1 || true)"
if [[ -n "${SIGN_IDENTITY}" ]]; then
  echo "Signing ${APP_NAME}.app with ${SIGN_IDENTITY}..."
  codesign --force --deep --sign "${SIGN_IDENTITY}" "${APP_BUNDLE}"
else
  echo "Ad-hoc signing ${APP_NAME}.app..."
  codesign --force --deep --sign - "${APP_BUNDLE}"
fi

echo "Packaging ${ZIP_NAME}..."
ditto -c -k --sequesterRsrc --keepParent "${APP_BUNDLE}" "${SCRIPT_DIR}/${ZIP_NAME}"

rm -rf "${BUILD_DIR}"
echo "Done: ${APP_BUNDLE} and ${SCRIPT_DIR}/${ZIP_NAME}"
