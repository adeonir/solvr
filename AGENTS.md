# AGENTS.md

Guidance for AI agents working in this repository.

## Project

Solvr is a beautiful text calculator for Mac. It combines a calculation language with sheets that stay saved, organized, and synced.

## Structure

- `App/` — the `Solvr` app target: SwiftUI views, AppKit wrappers, and app-owned coordination
- `Core/` — the `Core` framework target: evaluator, sheet model, and app-independent services
- `CoreTests/` — tests for `Core`
- `AppTests/` — app-hosted tests for `Solvr`; `AppTests/CrashHelper/` is a command-line tool that crashes on request for the crash report tests
- `UITests/` — UI tests for `Solvr`, run against the built app with XCUITest
- `PRODUCT.md` — the product register: purpose, users, brand personality, design principles
- `DESIGN.md` — the visual identity: colors, type, shapes, and component looks
- `GLOSSARY.md` — the language of the product; define every new domain term here
- `docs/product/PRD.md` — requirements (FR, NFR), scope, assumptions, risks, open questions
- `docs/adr/` — architecture decision records, one file per decision

## Build

- The app and `Core` target macOS 26.0 or later and build with Xcode 27 or later.
- Generate the Xcode project with `xcodegen generate`, then build with `xcodebuild -project Solvr.xcodeproj -scheme Solvr -destination 'platform=macOS' build`.
- `scripts/test-all.sh` runs the full suite locally, building once and running the four `.github/scripts/split-tests.py` selections in sequence; use it only when the user asks for a local full run.
- Use `CoreTests` for storage and domain rules, `AppTests` for window state, app behavior, and telemetry, and `UITests` for interface interactions, layout, and macOS integration.
- While editing, run only the `CoreTests` and `AppTests` the change reaches. Once they pass and the change touches the interface, run the `UITests` suites for that area. The full suite runs in CI, on the pull request.
- Run only the `AppTests` and `CoreTests` a change reaches with `scripts/test-unit.sh <AppTests|CoreTests>[/<Suite>]...`. It prints the counts and the failing cases, and fails when a selection matches no test.
- A `UITests` run takes over the screen, keyboard and mouse, so scope it with `scripts/test-ui.sh <Suite>` and run one at a time; `UITests/AGENTS.md` holds the cheap path and the constraints.
- Judge a test run by the exit status of `xcodebuild`, with `set -o pipefail` when the output is piped, and by a nonzero count in each Swift Testing line `Test run with <N> tests`. `UITests` reports through the XCTest line `Executed <N> tests`.
- The app lands in Xcode's default DerivedData folder: `~/Library/Developer/Xcode/DerivedData/Solvr-<hash>/Build/Products/Debug/Solvr.app`. Print the exact folder with `xcodebuild -project Solvr.xcodeproj -scheme Solvr -destination 'platform=macOS' -showBuildSettings | grep BUILT_PRODUCTS_DIR`.
- To see a visual change, build the `Solvr` scheme, run `scripts/capture-window.sh <Main|General|Appearance|Updates> <file.png>`, and read the image. It captures only that window of the Debug build, with temporary data, and accepts launch arguments such as `-appearanceMode Dark`. The terminal needs the macOS Screen Recording and Accessibility permissions.

## CI

- `.github/workflows/ci.yml` runs on each push to a pull request, and a new push cancels the run of the previous commit. A pull request that changes only Markdown files, `docs/`, `pages/`, `packaging/`, or `scripts/` starts no run, and neither does a push to `main`.
- The run uses 4 `xcode-27` machines at the same time. Each one installs XcodeGen and swiftformat, checks formatting with `swiftformat App Core CoreTests AppTests UITests --lint`, generates the project, builds, and runs its part of the tests.
- `.github/scripts/split-tests.py` splits the `UITests` suites over the machines by their number of tests and finds a new suite by itself, as long as its class inherits directly from `SolvrUITestCase`. Machine 1 also runs `CoreTests`, `AppTests`, and any suite the script does not find.
- A machine whose tests fail keeps its result bundle for 7 days as the artifact `test-results-<machine>`. Download it with `gh run download <run id>`, unpack it with `ditto -x -k`, and read it with `scripts/test-results.sh`.
- A change to a build or test entry point updates the workflow in the same branch.

## Conventions

- All documents in English.
- Use the terms defined in `GLOSSARY.md` and prefer the defined term over an `_Avoid_` word for the same concept; an `_Avoid_` word stays free for its other meanings. When a concept has no term, add it to the glossary instead of rotating synonyms.
- Requirements stay at requirement level. Implementation choices such as the engine, the sync mechanism, or the tracker service enter the documents only when the work asks for them.
- The mockup sets the visual direction, not exact measures. Where it differs from a macOS pattern, the macOS pattern wins.
- Every criterion in Expected behavior states an observable behavior of the running app; a guarantee about the test suite belongs in Testing decisions.
- Record only what was said. No gap filling with assumptions, and flag each assumption. Documents carry no chat references.
- Assign an ID to every new requirement: the next free number in its list (FR for functional, NFR for non-functional).
- The PRD keeps its numbered structure (1. Problem through 8. References) and the scope groups Must Have, Should Have, Could Have, Won't Have, and Out of Scope.
- An ADR keeps the structure name, Context, Decision, Alternatives Considered, Consequences, References.
- Code comments state only what the code cannot show, such as a platform limitation, an external constraint, or the source of a number. Comments use normative, self-contained, present-tense prose, with no historical narration.
- Specs, tasks, and their verification run only locally with stand-ins and fixtures, and never depend on external services or publish a release.
- Delete migration scaffolding, such as a conditional compilation guard or a compatibility shim, once its condition can no longer be false; do not leave it disabled.
- Commits follow Conventional Commits in English, with `docs:` for document-only changes so far.
- Conventional commit messages carry the Linear issue they implement as the scope, in lowercase, e.g. `feat(adk-233): add the Solvr core package`. A fix made after a task is integrated into its spec branch takes the spec's issue as scope.
- Write a pull request title as `type: description`, without the Linear issue as the scope, e.g. `feat: add the Solvr core package`.
- Pull requests merge into `main` with a merge commit.

## Issue tracker

Tracker: Linear; team Development; project Solvr App.

## Merge method

Pull requests merge with a merge commit, preserving branch commits.
