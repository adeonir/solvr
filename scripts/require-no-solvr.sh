#!/bin/zsh

# Fails when a Solvr is running, because a UI test run closes it or loses its events to it.
# Usage: scripts/require-no-solvr.sh

set -euo pipefail

if running=$(pgrep -fl '/Solvr\.app/Contents/MacOS/Solvr'); then
    print -u2 "error: Solvr is running; its owner must quit it before a UI test run:"
    print -u2 -- "$running"
    exit 1
fi
