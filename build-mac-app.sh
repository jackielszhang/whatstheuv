#!/usr/bin/env bash
#
# Build whatstheuv as a standalone macOS .app (no Xcode needed to run it).
# Requires Xcode or Xcode Command Line Tools to be installed for the build.
#
# Usage:
#   ./build-mac-app.sh           # build and show where the .app is
#   ./build-mac-app.sh --open    # build and open the app
#   ./build-mac-app.sh --copy    # build and copy to ~/Applications (or /Applications)

set -e
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR" && pwd)"
BUILD_DIR="$PROJECT_DIR/build"
DERIVED_DATA="$BUILD_DIR/DerivedData"
APP_PATH=""

# Default scheme/target name (matches your .xcodeproj target)
SCHEME="whatstheuv"

while [[ $# -gt 0 ]]; do
  case $1 in
    --open)
      OPEN_AFTER_BUILD=1
      shift
      ;;
    --copy)
      COPY_TO_APPS=1
      shift
      ;;
    *)
      shift
      ;;
  esac
done

echo "Building $SCHEME for macOS (Release)..."

xcodebuild \
  -project "$PROJECT_DIR/whatstheuv.xcodeproj" \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination 'platform=macOS' \
  -derivedDataPath "$DERIVED_DATA" \
  build

# Location of the built .app (Xcode puts it in DerivedData/.../Build/Products/Release/)
APP_PATH=$(find "$DERIVED_DATA" -name "whatstheuv.app" -type d 2>/dev/null | head -1)

if [[ -z "$APP_PATH" || ! -d "$APP_PATH" ]]; then
  echo "Error: could not find whatstheuv.app after build."
  exit 1
fi

echo ""
echo "Built successfully: $APP_PATH"

if [[ -n "$COPY_TO_APPS" ]]; then
  # Prefer ~/Applications so no sudo needed
  if [[ -d "$HOME/Applications" ]]; then
    APPS_DIR="$HOME/Applications"
  else
    APPS_DIR="/Applications"
  fi
  echo "Copying to $APPS_DIR ..."
  rm -rf "$APPS_DIR/whatstheuv.app"
  cp -R "$APP_PATH" "$APPS_DIR/whatstheuv.app"
  echo "Installed to $APPS_DIR/whatstheuv.app"
  APP_PATH="$APPS_DIR/whatstheuv.app"
fi

if [[ -n "$OPEN_AFTER_BUILD" ]]; then
  open "$APP_PATH"
fi

if [[ -z "$OPEN_AFTER_BUILD" && -z "$COPY_TO_APPS" ]]; then
  echo ""
  echo "To run: open \"$APP_PATH\""
  echo "To install: cp -R \"$APP_PATH\" /Applications/"
fi
