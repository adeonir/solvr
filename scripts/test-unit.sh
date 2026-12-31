#!/bin/zsh

# Builds and runs the named AppTests and CoreTests, then prints the counts and the failing cases.
# Usage: scripts/test-unit.sh <AppTests|CoreTests>[/<Suite>[/<testMethod>()]]...

set -euo pipefail

cd "${0:A:h}/.."

if (( $# == 0 )); then
    print -u2 "usage: ${0:t} <AppTests|CoreTests>[/<Suite>[/<testMethod>()]]..."
    exit 2
fi
for selection in "$@"; do
    if [[ ! $selection =~ '^(AppTests|CoreTests)(/.+)?$' ]]; then
        print -u2 "error: $selection is not in AppTests or CoreTests"
        exit 2
    fi
done

results=$(mktemp -d)
log=$results/xcodebuild.log
bundle=$results/unit.xcresult

xcodegen generate --quiet
run_status=0
xcodebuild -project Solvr.xcodeproj -scheme Solvr -destination 'platform=macOS' test "${@/#/-only-testing:}" \
    -resultBundlePath "$bundle" CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGN_STYLE=Automatic >"$log" 2>&1 || run_status=$?
if (( run_status != 0 )) && grep -E '(^|[^A-Za-z])error: ' "$log" | grep -E '\.(swift|c|m|h|yml):[0-9]+|xcodebuild: error' >&2; then
    exit $run_status
fi
print "result bundle: $bundle"
scripts/test-results.sh "$bundle" || run_status=1

# xcodebuild succeeds when a selection matches no test.
for selection in "$@"; do
    if ! xcrun xcresulttool get test-results tests --path "$bundle" | python3 -c '
import json, sys

wanted = sys.argv[1].split("/")

def has_test(node, path):
    kind = node.get("nodeType")
    if kind in ("Unit test bundle", "Test Suite", "Test Case"):
        path = path + [node.get("name")]
    if kind == "Test Case":
        return path[:len(wanted)] == wanted
    return any(has_test(child, path) for child in node.get("children", []))

sys.exit(0 if any(has_test(node, []) for node in json.load(sys.stdin).get("testNodes", [])) else 1)
' "$selection"; then
        print -u2 "error: no test ran for $selection"
        run_status=1
    fi
done
exit $run_status
