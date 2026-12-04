#!/bin/zsh
# Builds "Quick Create.app" (release; arm64, or universal with UNIVERSAL=1) and signs it.
#
# Signing: if the "Quick Create Local Signing" identity exists in the login keychain
# (see scripts/create_signing_identity.sh) it is used, so the app keeps the same code
# identity across rebuilds and macOS keeps its Automation / Files & Folders permissions.
# Otherwise the app is ad-hoc signed (works, but permissions are re-requested after rebuilds).
source "$(dirname "$0")/common.sh"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="$(date +%Y%m%d%H%M)"

mirror_sources
cd "$SRC_MIRROR"
# UNIVERSAL=1 also builds for Intel and merges both into one universal binary.
swift build -c release --triple arm64-apple-macosx14.0 --scratch-path "$SCRATCH"
BIN="$SCRATCH/arm64-apple-macosx/release/QuickCreate"
if [[ "${UNIVERSAL:-0}" == "1" ]]; then
  swift build -c release --triple x86_64-apple-macosx14.0 --scratch-path "$WORK_DIR/build-x86"
  mkdir -p "$WORK_DIR/universal"
  lipo -create -output "$WORK_DIR/universal/QuickCreate" "$BIN" "$WORK_DIR/build-x86/x86_64-apple-macosx/release/QuickCreate"
  BIN="$WORK_DIR/universal/QuickCreate"
fi

# Assembled outside iCloud-synced folders: iCloud adds extended attributes that codesign rejects.
OUT="$WORK_DIR/out"
APP="$OUT/$APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/QuickCreate"
cp "$PROJECT_DIR/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDisplayName</key><string>$APP_NAME</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>QuickCreate</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSSupportsAutomaticTermination</key><false/>
  <key>NSAppleEventsUsageDescription</key>
  <string>Quick Create asks Finder which folder you are viewing so it can create the new item there, and asks Finder to select the item afterwards.</string>
  <key>NSDesktopFolderUsageDescription</key>
  <string>Quick Create creates new files on your Desktop when you invoke it there.</string>
  <key>NSDocumentsFolderUsageDescription</key>
  <string>Quick Create creates new files in your Documents folder when you invoke it there.</string>
  <key>NSDownloadsFolderUsageDescription</key>
  <string>Quick Create creates new files in your Downloads folder when you invoke it there.</string>
  <key>NSHumanReadableCopyright</key><string>Local build</string>
</dict>
</plist>
PLIST
plutil -lint "$APP/Contents/Info.plist" >/dev/null

xattr -cr "$APP"
if security find-certificate -c "$SIGN_IDENTITY_NAME" >/dev/null 2>&1; then
  IDENTITY="$SIGN_IDENTITY_NAME"
else
  IDENTITY="-"
  echo "note: '$SIGN_IDENTITY_NAME' not found; using ad-hoc signing."
fi
codesign --force --sign "$IDENTITY" --identifier "$BUNDLE_ID" --timestamp=none "$APP"
codesign --verify --strict "$APP"
echo "Signed with: $IDENTITY"
codesign -d -r- "$APP" 2>&1 | grep designated || true
echo "Built: $APP"
