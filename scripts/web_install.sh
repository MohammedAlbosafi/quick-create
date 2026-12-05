#!/bin/bash
# One-command installer for Quick Create:
#   curl -fsSL https://raw.githubusercontent.com/MohammedAlbosafi/quick-create/main/scripts/web_install.sh | bash
#
# Downloads the latest release from GitHub, installs "Quick Create.app" into
# /Applications (or ~/Applications if that isn't writable), and opens it.
# Options (environment variables): QC_DEST=<folder> to install elsewhere,
# QC_NO_LAUNCH=1 to skip opening the app.
set -euo pipefail

REPO="MohammedAlbosafi/quick-create"
APP_NAME="Quick Create.app"
BUNDLE_ID="local.quickcreate.QuickCreate"
URL="https://github.com/$REPO/releases/latest/download/Quick-Create.zip"

say() { printf '%s\n' "$*"; }
fail() { printf 'Quick Create install failed: %s\n' "$*" >&2; exit 1; }

[[ "$(uname -s)" == "Darwin" ]] || fail "this app is for macOS."
major="$(sw_vers -productVersion | cut -d. -f1)"
(( major >= 14 )) || fail "macOS 14 (Sonoma) or later is required; this Mac has $(sw_vers -productVersion)."

DEST="${QC_DEST:-/Applications}"
if [[ -z "${QC_DEST:-}" && ! -w "$DEST" ]]; then DEST="$HOME/Applications"; fi
mkdir -p "$DEST"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

say "Downloading Quick Create…"
curl -fL --progress-bar -o "$TMP/QuickCreate.zip" "$URL" || fail "couldn't download $URL"
ditto -x -k "$TMP/QuickCreate.zip" "$TMP/unzipped" || fail "the download is not a valid zip."
[[ -d "$TMP/unzipped/$APP_NAME" ]] || fail "the download doesn't contain $APP_NAME."
codesign --verify --strict "$TMP/unzipped/$APP_NAME" 2>/dev/null || fail "the app's code signature is invalid."

# Quit a running copy so it can be replaced.
osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
sleep 1

rm -rf "$DEST/$APP_NAME"
ditto "$TMP/unzipped/$APP_NAME" "$DEST/$APP_NAME"
xattr -dr com.apple.quarantine "$DEST/$APP_NAME" 2>/dev/null || true

say "Installed: $DEST/$APP_NAME"
if [[ "${QC_NO_LAUNCH:-0}" != "1" ]]; then
  open "$DEST/$APP_NAME"
  say ""
  say "Quick Create is running (look for its icon in the menu bar)."
  say "If macOS asks to let it control Finder, click Allow."
  say "Then, in any Finder folder, press Control + Option + N."
fi
