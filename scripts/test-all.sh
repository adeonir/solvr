#!/bin/zsh

# Builds once and runs the full test suite using the same machine split as CI.
# Usage: scripts/test-all.sh

set -euo pipefail

cd "${0:A:h}/.."
source scripts/xcodebuild-options.sh

scripts/require-no-solvr.sh

xcodegen generate
xcodebuild "${project[@]}" build-for-testing "${signing[@]}"

for machine in 1 2 3 4; do
    selection=(${(f)"$(.github/scripts/split-tests.py "$machine" 4)"})
    xcodebuild "${project[@]}" test-without-building "${selection[@]}" "${signing[@]}"
done
