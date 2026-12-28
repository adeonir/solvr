# ADR-005: Use Swift Testing for application tests

- Status: accepted
- Created: 2026-10-30
- Updated: 2026-12-01

## Context

The evaluator tests take complete sheet inputs and check each expression's result. The acceptance examples of the calculation language are the fixtures, so one test body runs over many pairs of input and expected output. A failing pair needs to be identifiable on its own.

The integration tests check what a direct evaluator call cannot show: the reevaluation triggers, the removal of stale results, and the effect of the Settings. These behaviors depend on the clock and on application events.

## Decision

We will write the application tests with Swift Testing, at the evaluator and at the model layer. UI tests are decided in ADR-008.

## Alternatives Considered

- **XCTest:** It has no built-in parameterized tests, so the examples would run in a loop inside one test.
- **Quick and Nimble:** These are third-party libraries for behavior-style tests. They add a dependency without a need the application tests have.

## Consequences

- Each acceptance example is one argument of a parameterized test, and the test report shows which argument failed.
- Model-layer tests receive the clock and the application events as injected dependencies.
- Tests need a Swift toolchain that includes Swift Testing.

## References

- [docs/adr/004-use-swift-for-the-application.md](004-use-swift-for-the-application.md)
- [Intent 001: Calculate everyday expressions correctly](https://linear.app/adeonir-labs/document/intent-001-calculate-everyday-expressions-correctly-8ab18a72d392)
- https://github.com/swiftlang/swift-testing

## Sources

- None
