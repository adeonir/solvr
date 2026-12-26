# AGENTS.md

Facts about the `UITests` target that the app and the other test targets do not share.

## A run owns the machine

- XCUITest drives the logged-in desktop session: it activates the app under test, moves the pointer and types. There is no headless mode, a locked or sleeping screen fails the run, and whoever is at the Mac loses the screen, keyboard and mouse for its duration.
- Only one run can own the machine. Two runs at once, from another agent or another checkout, take the front away from each other and fail every assertion that needs an app frontmost.
- LaunchServices routes `open` and the reopen AppleEvent by bundle identifier, so any running Solvr captures them, including one left by an earlier run from `.build/DerivedData`. Quit every instance before a run.

## Runs stay cheap

- Build once with `xcodebuild -project Solvr.xcodeproj -scheme Solvr -destination 'platform=macOS' build-for-testing`, then run with `test-without-building` and `-only-testing:`, so a run does not rebuild:

  ```bash
  xcodebuild -project Solvr.xcodeproj -scheme Solvr -destination 'platform=macOS' test-without-building -only-testing:UITests/<Class>/<testMethod>
  ```

- Run only the tests the change reaches, once per version of the test code. A failure is read from the result bundle, not provoked again.
- The full run belongs to CI and to the branch that integrates the work, not to each change along the way.

## Reading a result

- `scripts/test-results.sh <bundle.xcresult>` prints the counts and the failing cases with their messages, and exits nonzero when a test failed. The bundle path is in the last lines of the `xcodebuild` output, or under `~/Library/Developer/Xcode/DerivedData/Solvr-<hash>/Logs/Test/`.

## What a UI test checks

A UI test checks only these behaviors:

- user input: a click, a drag, keyboard focus, a menu that opens and runs its command
- macOS integration: the global hotkey, the Dock, the menu bar icon, a window that opens, closes, minimizes or comes to the front
- layout: the position and size of what is drawn

Rules, order, stored data, state after a relaunch, and the text a view shows are checked in `CoreTests` or `AppTests`. A UI test reads a text or a value only to confirm that the input or the macOS event took effect, and it does not repeat a check that `AppTests` or `CoreTests` cover.

## Initial state

- Each suite prepares the initial state its tests need in one place, `prepareInitialState`, which `setUp` runs before it launches the app. A test performs only the steps it checks.
- A sheet or a folder of the initial state is a file in the data folder, and a preference is a launch argument set with `setPreference`. The argument hides what the app stores under the same key, so a test that relaunches the app cannot use it for a value the app changes.
- State that only the interface can create, such as a closed window, an open menu, or a name being typed, is prepared in `prepareInterface`, which `setUp` runs after the launch.
- A test that needs a different initial state goes in a suite of its own.
- A wait checks its condition with `waitUntil`, every 0.1 seconds. `XCTNSPredicateExpectation` checks once a second, which makes a suite with many waits take almost twice as long.

## Isolation

- Each test launches the app with `SOLVR_DATA_FOLDER` set to a temporary folder and `-ApplePersistenceIgnoreState YES`; `App/LaunchData.swift` turns that folder into the data folder and the defaults suite. Never point a run at the user's own sheets or preferences.
