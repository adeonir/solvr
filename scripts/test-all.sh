#!/bin/zsh

# Builds once and runs the full test suite using the same machine split as CI.
# Usage: scripts/test-all.sh

set -euo pipefail

cd "${0:A:h}/.."

scripts/require-no-solvr.sh

xcodegen generate
xcodebuild -project Solvr.xcodeproj -scheme Solvr -destination 'platform=macOS' build-for-testing CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGN_STYLE=Automatic

for machine in 1 2 3 4; do
    selection=(${(f)"$(.github/scripts/split-tests.py "$machine" 4)"})
    xcodebuild -project Solvr.xcodeproj -scheme Solvr -destination 'platform=macOS' test-without-building "${selection[@]}" CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGN_STYLE=Automatic
done
