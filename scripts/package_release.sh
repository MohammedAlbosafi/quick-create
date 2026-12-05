#!/bin/zsh
# Builds a universal (Apple Silicon + Intel) app and zips it for a GitHub Release.
# Output: dist/Quick-Create-<version>.zip and dist/Quick-Create.zip (upload both to the release)
source "$(dirname "$0")/common.sh"
VERSION="${VERSION:-1.0.0}"
UNIVERSAL=1 VERSION="$VERSION" "$PROJECT_DIR/scripts/build_app.sh"
APP="$WORK_DIR/out/$APP_NAME.app"
lipo -archs "$APP/Contents/MacOS/QuickCreate"
mkdir -p "$WORK_DIR/dist"
ZIP="$WORK_DIR/dist/Quick-Create-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
# Fixed-name copy: the one-command installer downloads releases/latest/download/Quick-Create.zip
cp "$ZIP" "$WORK_DIR/dist/Quick-Create.zip"
shasum -a 256 "$ZIP"
echo "Release archive: $ZIP"
