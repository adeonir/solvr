#!/bin/zsh

# Captures one window of the Debug build, which runs with temporary data, and leaves any other Solvr alone.
# Usage: scripts/capture-window.sh <Main|General|Appearance|Updates> <file.png> [launch argument]...

set -euo pipefail

if (( $# < 2 )) || [[ ! $1 =~ '^(Main|General|Appearance|Updates)$' ]]; then
    print -u2 "usage: ${0:t} <Main|General|Appearance|Updates> <file.png> [launch argument]..."
    exit 2
fi

window=$1
output=${2:A}
shift 2
cd "${0:A:h}/.."

fail() {
    print -u2 "error: $1"
    exit 1
}

products=$(xcodebuild -project Solvr.xcodeproj -scheme Solvr -destination 'platform=macOS' -showBuildSettings 2>/dev/null |
    sed -n 's/^ *BUILT_PRODUCTS_DIR = //p' | head -1)
binary=$products/Solvr.app/Contents/MacOS/Solvr
[[ -x $binary ]] || fail "no Debug build at $products; build the Solvr scheme first"

data=$(mktemp -d -t solvr-capture)
domain=dev.adeonir.labs.Solvr.${data:t}
pid=
cleanup() {
    if [[ -n $pid ]]; then
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
    fi
    defaults delete "$domain" >/dev/null 2>&1 || true
    rm -f "$HOME/Library/Preferences/$domain.plist"
    rm -rf "$data"
}
trap cleanup EXIT

SOLVR_DATA_FOLDER=$data "$binary" -ApplePersistenceIgnoreState YES "$@" >/dev/null 2>&1 &
pid=$!

window_id() {
    osascript -l JavaScript - "$pid" "$1" <<'JS'
ObjC.import("CoreGraphics")
function run([pid, title]) {
    const windows = ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo($.kCGWindowListOptionOnScreenOnly, 0)))
    const match = windows.find(w => w.kCGWindowOwnerPID === Number(pid) && w.kCGWindowLayer === 0 && w.kCGWindowName === title)
    return match ? String(match.kCGWindowNumber) : ""
}
JS
}

wait_for_window() {
    id=
    for _ in {1..50}; do
        id=$(window_id "$1")
        [[ -n $id ]] && return
        sleep 0.2
    done
    fail "the window $1 did not appear; the terminal needs the Screen Recording and Accessibility permissions"
}

in_solvr() {
    osascript -e "tell application \"System Events\" to tell (first process whose unix id is $pid)
        $1
    end tell" >/dev/null
}

wait_for_window Solvr
if [[ $window != Main ]]; then
    in_solvr 'set frontmost to true
        click menu item "Settings…" of menu 1 of menu bar item 2 of menu bar 1'
    wait_for_window General
    if [[ $window != General ]]; then
        in_solvr "click button \"$window\" of toolbar 1 of window \"General\""
        wait_for_window "$window"
    fi
    # The window changes its height for 0.2 seconds after the tab changes.
    sleep 0.6
fi

screencapture -x -o -l "$id" "$output"
print "$output"
