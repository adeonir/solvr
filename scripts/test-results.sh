#!/bin/zsh

# Prints the counts and the failing cases of an xcresult bundle.
# Usage: scripts/test-results.sh <bundle.xcresult>

set -euo pipefail

if (( $# != 1 )); then
    print -u2 "usage: ${0:t} <bundle.xcresult>"
    exit 2
fi

bundle=$1

if [[ ! -d $bundle ]]; then
    print -u2 "no such result bundle: $bundle"
    exit 2
fi

xcrun xcresulttool get test-results summary --path "$bundle" | python3 -c '
import json, sys

summary = json.load(sys.stdin)
print(
    summary.get("result"),
    "-",
    summary.get("totalTestCount"),
    "tests,",
    summary.get("passedTests"),
    "passed,",
    summary.get("failedTests"),
    "failed,",
    summary.get("skippedTests"),
    "skipped",
)
'

xcrun xcresulttool get test-results tests --path "$bundle" | python3 -c '
import json, sys

def failures(node):
    if node.get("nodeType") == "Test Case":
        if node.get("result") in ("Passed", "Skipped", "Expected Failure"):
            return 0
        print(node.get("name"))
        for child in node.get("children", []):
            if child.get("nodeType") == "Failure Message":
                print("    " + str(child.get("name")))
        return 1
    return sum(failures(child) for child in node.get("children", []))

failed = sum(failures(node) for node in json.load(sys.stdin).get("testNodes", []))
sys.exit(0 if failed == 0 else 1)
'
