#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

fail() {
    echo "error: $1" >&2
    exit 1
}

[ $# -eq 1 ] || fail "usage: sh scripts/publish.sh <version>"
version=$1
echo "$version" | grep -Eqx '[0-9]+\.[0-9]+\.[0-9]+' || fail "the version must look like 1.2.3, got $version"
tag="v$version"
zip="dist/Solvr-$version.zip"
feed="dist/appcast.xml"
notes_file=.build/release-notes.md

[ "$(git branch --show-current)" = main ] || fail "the current branch is not main"
[ -z "$(git status --porcelain)" ] || fail "the tree has uncommitted changes"
git fetch -q origin main
git merge-base --is-ancestor origin/main HEAD || fail "main is behind origin/main"
! git rev-parse -q --verify "refs/tags/$tag" >/dev/null || fail "tag $tag already exists locally"
remote_tag=$(git ls-remote --tags origin "refs/tags/$tag")
[ -z "$remote_tag" ] || fail "tag $tag already exists on origin"
gh auth status >/dev/null || fail "gh is not authenticated"

for key in DEVELOPER_ID_IDENTITY NOTARY_KEYCHAIN_PROFILE; do
    eval "value=\${$key:-}"
    [ -n "$value" ] || grep -q "^$key=." .env.release 2>/dev/null || fail "$key is not set in the shell or in .env.release"
done

last_tag=$(gh api repos/adeonir/solvr/releases/latest --jq .tag_name) || fail "could not read the last published release"
[ -n "$last_tag" ] && [ "$last_tag" != null ] || fail "could not read the last published release"
release_dir=$(mktemp -d)
trap 'rm -rf "$release_dir"' EXIT
gh release download "$last_tag" --pattern 'Solvr-*.zip' --dir "$release_dir" ||
    fail "could not download the app from release $last_tag"
last_zip=
for candidate in "$release_dir"/Solvr-*.zip; do
    if [ -f "$candidate" ]; then
        last_zip=$candidate
        break
    fi
done
[ -n "$last_zip" ] || fail "release $last_tag has no Solvr zip"
ditto -x -k "$last_zip" "$release_dir/app" || fail "could not extract $last_zip"
last_build=$(plutil -extract CFBundleVersion raw -o - "$release_dir/app/Solvr.app/Contents/Info.plist" 2>/dev/null) ||
    fail "could not read the build number from release $last_tag"
case "$last_build" in
    '' | *[!0-9]*) fail "the build number in release $last_tag is not an integer: $last_build" ;;
esac
build=$((last_build + 1))

mkdir -p .build
gh api repos/adeonir/solvr/releases/generate-notes \
    -f tag_name="$tag" \
    -f target_commitish=main \
    -f previous_tag_name="$last_tag" \
    --jq '.body // empty' >"$notes_file" || fail "GitHub did not return the release notes"
[ -s "$notes_file" ] || fail "GitHub did not return the release notes"

sed -i '' \
    -e "s/^\( *MARKETING_VERSION: *\)\".*\"/\1\"$version\"/" \
    -e "s/^\( *CURRENT_PROJECT_VERSION: *\)\".*\"/\1\"$build\"/" \
    project.yml
grep -q "^ *MARKETING_VERSION: *\"$version\"" project.yml || fail "MARKETING_VERSION was not updated in project.yml"
grep -q "^ *CURRENT_PROJECT_VERSION: *\"$build\"" project.yml || fail "CURRENT_PROJECT_VERSION was not updated in project.yml"
sed -i '' "s/^const version = '.*';$/const version = '$version';/" pages/index.html
grep -qxF "const version = '$version';" pages/index.html || fail "the version was not updated in pages/index.html"
git diff --quiet || git commit -qm "chore: bump version to $version" project.yml pages/index.html
git tag "$tag"

sh scripts/release.sh --notes-file "$notes_file"
xcrun stapler validate .build/release/Build/Products/Release/Solvr.app
[ -s "$feed" ] || fail "the release feed was not written"

git push --atomic origin main "$tag"
gh release create "$tag" "$zip" "$feed" --verify-tag --title "$tag" --notes-file "$notes_file"
