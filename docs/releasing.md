# Releasing Solvr

This page is for the maintainer. You build the notarized zip and the signed feed, and you publish the release. CI verifies the release before it updates the cask.

## Before the first release

- Install the Developer ID Application certificate in your keychain.
- Store the notarization credentials once with `xcrun notarytool store-credentials <profile-name>`.
- Put both values in `.env.release` at the repository root, which git ignores:

  ```text
  DEVELOPER_ID_IDENTITY=Developer ID Application: Your Name (TEAMID)
  NOTARY_KEYCHAIN_PROFILE=<profile-name>
  ```

  A variable set in your shell wins over the file. Set both variables or neither.
- Keep the Sparkle signing key in the login Keychain under the service `https://sparkle-project.org` and the account `solvr`. The release script signs the update feed with `generate_appcast --account solvr` from Sparkle's developer tools. The public key is `SUPublicEDKey` in `project.yml`. Keep the private key only in the Keychain and out of the repository and GitHub. To create a replacement key, run `generate_keys --account solvr` from Sparkle's developer tools and update `SUPublicEDKey` in `project.yml` with the public key it prints.
- Add the repository secret `HOMEBREW_TAP_TOKEN`, a token with write access to `adeonir/homebrew-tap`.

## Publish a version

1. Set `MARKETING_VERSION` to the new version and `CURRENT_PROJECT_VERSION` to the build number in `project.yml`, set `version` in `pages/index.html`, and commit these changes in one commit. The build number is one above the build number of the app in the last published release. With 0.1.1 published with build 1, the next version has build 2.
2. Create the matching version tag on that commit: `git tag v<version>`.
3. Get the release notes that GitHub generates from the merged pull requests since the last published release, before the build:

   ```sh
   mkdir -p .build
   gh api repos/adeonir/solvr/releases/generate-notes -f tag_name=v<version> -f target_commitish=main -f previous_tag_name=v<last-version> --jq '.body // empty' > .build/release-notes.md
   ```

   This request returns the notes and creates no release. Check that `.build/release-notes.md` is not empty.
4. Run `sh scripts/release.sh --notes-file .build/release-notes.md` on the tagged commit. The script stops if the tree has uncommitted or untracked files. With both signing variables set, it signs with Developer ID, notarizes, staples, and writes `dist/Solvr-<version>.zip` and `dist/appcast.xml`. The feed holds the notes from `.build/release-notes.md` as Markdown and points to the zip at the download address of the release tag. Without the signing variables, it writes the zip and no feed.
5. Push `main` and the tag: `git push --atomic origin main v<version>`.
6. Publish the release with the zip, the signed feed, and the generated notes:

   ```sh
   gh release create v<version> dist/Solvr-<version>.zip dist/appcast.xml --verify-tag --title v<version> --notes-file .build/release-notes.md
   ```

   CI checks that the zip is a notarized build from the expected team and that the feed signature for the zip matches the public key inside the app, then updates the cask in the tap.

If the check fails, the tap stays unchanged. To publish a corrected zip:

1. Return the release to draft: `gh release edit v<version> --draft`.
2. Rebuild the zip and the signed feed with the same notes. Keep `.build/release-notes.md` from the first build, or restore the published notes with `gh release view v<version> --json body --jq .body > .build/release-notes.md`. Run `sh scripts/release.sh --notes-file .build/release-notes.md` on the tagged commit.
3. Replace the assets: `gh release upload v<version> dist/Solvr-<version>.zip dist/appcast.xml --clobber`.
4. Publish the release again: `gh release edit v<version> --draft=false`.

## Publish a version with the script

Commit your changes, then run the script on `main`:

```sh
sh scripts/publish.sh <version>
```

The script reads the build number from the app in the last published release. It sets `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `project.yml`, sets `version` in `pages/index.html`, commits these changes in one commit, and creates the tag `v<version>`. Before the build, it asks GitHub for the release notes generated from the merged pull requests since the last published release and writes them to `.build/release-notes.md`. It then builds the notarized zip and the signed feed, pushes `main` and the tag, and publishes the release with the zip, the feed, and the same notes that the feed holds. The release notes replace the sha256 that the script wrote before.

The script stops before it pushes or publishes anything in these cases:

- The version does not have the form `1.2.3`.
- The current branch is not `main`, the tree has uncommitted or untracked files, or `main` is behind `origin/main`.
- The tag already exists.
- `gh` is not authenticated, or a signing variable is not set.
- The last published release or its build number cannot be read.
- GitHub does not return the release notes.
- The build, the notarization, the zip signing, or the feed signing fails, including when the Sparkle key account `solvr` does not exist.

If the build, notarization, or signing fails, nothing is pushed or published. Delete the local tag with `git tag -d v<version>`, fix the cause, and run the script again.

## Verify a local zip and feed

Run the feed check on a local zip and feed without publishing a release:

```sh
work=$(mktemp -d)
ditto -x -k dist/Solvr-<version>.zip "$work"
swift scripts/verify-feed.swift "$work/Solvr.app" dist/Solvr-<version>.zip dist/appcast.xml
```

## Build a zip without notarizing

`scripts/release.sh --skip-checks` builds an ad-hoc signed zip from any tree, without the clean-tree and tag checks. Unset the two signing variables, or leave `.env.release` empty, to skip signing with Developer ID; the script then writes no feed. With the signing variables and `--notes-file <path>`, it also writes the signed feed.
