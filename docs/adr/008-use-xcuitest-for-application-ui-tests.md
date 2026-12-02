# ADR-008: Use XCUITest for application UI tests

- Status: accepted
- Created: 2026-12-01
- Updated: 2026-12-01

## Context

ADR-005 records Swift Testing for application tests at the evaluator and model layers. Intent 008 requires a menu bar icon, a Settings window, a sheet window brought forward by a global hotkey, and window restoration. The model-layer tests run without opening these windows, so they do not reach the menu bar icon, the Settings window, or the sheet window as a user sees them.

## Decision

We will write UI tests of the application with XCUITest, and run them against the built application.

## Alternatives Considered

- **Model-layer tests only:** They are the approach of ADR-005. They are rejected because they do not render the menu bar icon, the Settings window, or the sheet window.
- **Manual checks only:** They are rejected because the CI workflow in `.github/workflows/ci.yml` runs the test targets on each change, and manual checks do not run there.

## Consequences

- The UI tests run in the CI workflow on the `xcode-27` runner, which adds time to each run.
- XCUITest finds views by their accessibility identifiers, so the views under test need identifiers.

## References

- [docs/adr/005-use-swift-testing-for-application-tests.md](005-use-swift-testing-for-application-tests.md)
- [docs/intents/008-access-the-app-during-work.md](../intents/008-access-the-app-during-work.md)

## Sources

- None
