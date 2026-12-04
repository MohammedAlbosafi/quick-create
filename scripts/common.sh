#!/bin/zsh
# Shared settings for the build scripts.
#
# The project lives in ~/Desktop, which iCloud "Desktop & Documents" syncs. iCloud
# updates file metadata when files are read, which makes SwiftPM abort with
# "input file ... was modified during the build". So we mirror the sources to a
# non-synced work directory and build there. The project folder stays the source of truth.
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
WORK_DIR="${QC_WORK_DIR:-$HOME/Library/Developer/QuickCreate}"
SRC_MIRROR="$WORK_DIR/src"
SCRATCH="$WORK_DIR/build"
APP_NAME="Quick Create"
BUNDLE_ID="local.quickcreate.QuickCreate"
SIGN_IDENTITY_NAME="Quick Create Local Signing"

# Command Line Tools ship Swift Testing outside the default search paths.
CLT_DEV="/Library/Developer/CommandLineTools/Library/Developer"
TEST_FLAGS=()
if [[ -d "$CLT_DEV/Frameworks/Testing.framework" ]] && ! xcode-select -p | grep -q Xcode.app; then
  TEST_FLAGS=(-Xswiftc -F"$CLT_DEV/Frameworks" -Xlinker -F"$CLT_DEV/Frameworks"
              -Xlinker -rpath -Xlinker "$CLT_DEV/Frameworks" -Xlinker -rpath -Xlinker "$CLT_DEV/usr/lib")
fi

mirror_sources() {
  mkdir -p "$SRC_MIRROR"
  rsync -a --delete --exclude '.build' --exclude 'build' --exclude '.git' --exclude '.DS_Store' \
    "$PROJECT_DIR/Package.swift" "$PROJECT_DIR/Sources" "$PROJECT_DIR/Tests" "$PROJECT_DIR/Resources" "$SRC_MIRROR/"
}
