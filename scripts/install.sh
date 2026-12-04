#!/bin/zsh
# Installs the built app into ~/Applications and launches it.
# If ~/Applications/Quick Create.app exists but is a different app (other bundle ID) or a
# newer build, it is left untouched and this build goes to "Quick Create (Local).app".
source "$(dirname "$0")/common.sh"
SRC="$WORK_DIR/out/$APP_NAME.app"
[[ -d "$SRC" ]] || { echo "Build first: scripts/build_app.sh"; exit 1; }
DEST_DIR="$HOME/Applications"
mkdir -p "$DEST_DIR"
DEST="$DEST_DIR/$APP_NAME.app"
plist_get() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Contents/Info.plist" 2>/dev/null || true; }

if [[ -d "$DEST" ]]; then
  existing_id="$(plist_get "$DEST" CFBundleIdentifier)"
  existing_build="$(plist_get "$DEST" CFBundleVersion)"
  new_build="$(plist_get "$SRC" CFBundleVersion)"
  if [[ "$existing_id" != "$BUNDLE_ID" ]] || [[ "$existing_build" > "$new_build" ]]; then
    echo "Preserving existing $DEST (id=$existing_id build=$existing_build)."
    DEST="$DEST_DIR/$APP_NAME (Local).app"
  fi
fi

# Quit a running copy so the new build replaces it cleanly.
osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
for _ in {1..20}; do pgrep -f "$APP_NAME.app/Contents/MacOS/QuickCreate" >/dev/null || break; sleep 0.25; done
pkill -f "$APP_NAME.app/Contents/MacOS/QuickCreate" 2>/dev/null || true

rm -rf "$DEST"
ditto "$SRC" "$DEST"
codesign --verify --strict "$DEST"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST" >/dev/null 2>&1 || true
open "$DEST"
echo "Installed and launched: $DEST"
