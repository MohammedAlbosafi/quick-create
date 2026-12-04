#!/bin/zsh
# Runs the automated test suite (Swift Testing).
source "$(dirname "$0")/common.sh"
mirror_sources
cd "$SRC_MIRROR"
swift test --scratch-path "$SCRATCH" "${TEST_FLAGS[@]}" "$@"
