#!/bin/zsh

# Builds once and runs the named UI tests, then prints the counts and the failing cases.
# Usage: scripts/test-ui.sh <Suite>[/<testMethod>]...

set -euo pipefail

cd "${0:A:h}/.."

if (( $# == 0 )); then
    print -u2 "usage: ${0:t} <Suite>[/<testMethod>]..."
    exit 2
fi

scripts/require-no-solvr.sh

results=$(mktemp -d)
log=$results/xcodebuild.log
project=(-project Solvr.xcodeproj -scheme Solvr -destination 'platform=macOS')
signing=(CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGN_STYLE=Automatic)

xcodegen generate --quiet
if ! xcodebuild "${project[@]}" build-for-testing "${signing[@]}" >"$log" 2>&1; then
    grep -E 'error:' "$log" >&2 || tail -20 "$log" >&2
    exit 1
fi

# The build takes long enough for someone to open Solvr.
scripts/require-no-solvr.sh

run_status=0
xcodebuild "${project[@]}" test-without-building "${@/#/-only-testing:UITests/}" \
    -resultBundlePath "$results/ui.xcresult" "${signing[@]}" >"$log" 2>&1 || run_status=$?
print "result bundle: $results/ui.xcresult"
scripts/test-results.sh "$results/ui.xcresult" || run_status=1
exit $run_status
