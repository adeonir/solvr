# ADR-004: Use Swift for the application

- Status: accepted
- Created: 2026-10-30
- Updated: 2026-12-01

## Context

Solvr is a text calculator for the Mac that runs on macOS 26 or later (NFR-3).

## Decision

We will write the application in Swift.

## Consequences

- The application and its tests use the Swift toolchain and the Foundation framework.
- Libraries and frameworks for the application are chosen from the Swift ecosystem.
- The application runs only on Apple platforms.

## References

- [docs/product/PRD.md](../product/PRD.md), NFR-3
- [Intent 001: Calculate everyday expressions correctly](https://linear.app/adeonir-labs/document/intent-001-calculate-everyday-expressions-correctly-8ab18a72d392)

## Sources

- None
