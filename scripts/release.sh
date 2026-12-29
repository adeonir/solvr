#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

fail() {
    echo "error: $1" >&2
    exit 1
}

skip_checks=false
for arg in "$@"; do
    case "$arg" in
        --skip-checks) skip_checks=true ;;
        *) fail "unknown argument: $arg" ;;
    esac
done

if [ -f .env.release ]; then
    while IFS='=' read -r key value; do
        case "$key" in
            DEVELOPER_ID_IDENTITY | NOTARY_KEYCHAIN_PROFILE)
                eval "current=\${$key:-}"
                [ -n "$current" ] || export "$key=$value"
                ;;
        esac
    done <.env.release
fi

if [ -n "${DEVELOPER_ID_IDENTITY:-}" ] && [ -z "${NOTARY_KEYCHAIN_PROFILE:-}" ]; then
    fail "DEVELOPER_ID_IDENTITY is set but NOTARY_KEYCHAIN_PROFILE is not; set both or neither"
fi
if [ -z "${DEVELOPER_ID_IDENTITY:-}" ] && [ -n "${NOTARY_KEYCHAIN_PROFILE:-}" ]; then
    fail "NOTARY_KEYCHAIN_PROFILE is set but DEVELOPER_ID_IDENTITY is not; set both or neither"
fi

version=$(sed -n 's/^ *MARKETING_VERSION: *"\(.*\)"/\1/p' project.yml)
[ -n "$version" ] || fail "MARKETING_VERSION not found in project.yml"

if [ "$skip_checks" = false ]; then
    [ -z "$(git status --porcelain)" ] || fail "the tree has uncommitted changes; commit them or pass --skip-checks"
    git tag --points-at HEAD | grep -qx "v$version" || fail "HEAD has no tag v$version; tag it or pass --skip-checks"
fi

xcodegen generate
xcodebuild -project Solvr.xcodeproj -scheme Solvr -configuration Release -destination 'generic/platform=macOS' \
    -derivedDataPath .build/release ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO build

app=.build/release/Build/Products/Release/Solvr.app

sign_code() {
    identity=$1
    path=$2
    if [ "$identity" = "-" ]; then
        codesign --force --sign - --timestamp=none "$path"
    else
        codesign --force --options runtime --timestamp --sign "$identity" "$path"
    fi
}

sign_embedded_code() {
    identity=$1
    # Nested code first, then each framework and the app; --deep is deprecated for signing.
    for framework in "$app"/Contents/Frameworks/*.framework; do
        if [ -d "$framework/Versions/B/XPCServices" ]; then
            for nested in \
                "$framework/Versions/B/XPCServices/Downloader.xpc" \
                "$framework/Versions/B/XPCServices/Installer.xpc" \
                "$framework/Versions/B/Updater.app" \
                "$framework/Versions/B/Autoupdate"; do
                sign_code "$identity" "$nested"
            done
        fi
        sign_code "$identity" "$framework"
    done
    sign_code "$identity" "$app"
}

if [ -n "${DEVELOPER_ID_IDENTITY:-}" ]; then
    sign_embedded_code "$DEVELOPER_ID_IDENTITY"
else
    # Library validation needs a Team ID, which an ad-hoc signature lacks, so an ad-hoc app with the hardened runtime cannot load the embedded Core framework.
    sign_embedded_code -
fi
codesign --verify --strict --verbose=2 "$app"

if [ -n "${DEVELOPER_ID_IDENTITY:-}" ]; then
    submission_zip=".build/release/Solvr-notarize.zip"
    rm -f "$submission_zip"
    ditto -c -k --keepParent "$app" "$submission_zip"
    result=$(xcrun notarytool submit "$submission_zip" --keychain-profile "$NOTARY_KEYCHAIN_PROFILE" --wait --output-format json) ||
        fail "notarization submission failed"
    submission_id=$(echo "$result" | plutil -extract id raw -o - - 2>/dev/null || echo unknown)
    status=$(echo "$result" | plutil -extract status raw -o - - 2>/dev/null || echo unknown)
    [ "$status" = "Accepted" ] || fail "notarization was not accepted (status: $status, submission id: $submission_id)"
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    spctl --assess --type execute --verbose=2 "$app"
fi

mkdir -p dist
zip="dist/Solvr-$version.zip"
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"
echo "built $zip"
