# ADR-010: Sanitize telemetry before transmission

- Status: proposed
- Created: 2026-12-29
- Updated: 2026-12-29

## Context

Crash diagnostics can contain file paths, runtime values and sheet text. Solvr can use the original diagnostics on the Mac to recover a crash report after a restart. The maintainer needs only a subset of those fields to diagnose the failure.

## Decision

We will send only the fields approved for each report type and apply that rule before every transmission, including retries. We will allow original diagnostics to remain on the user’s Mac.

## Alternatives Considered

- **Sanitize before local storage:** This would restrict what the crash recorder can save for recovery even when the original report stays on the Mac.
- **Filter at the provider:** Personal data could leave the Mac before the provider removes it.

## Consequences

- Solvr excludes unknown fields by default. New fields require explicit approval before transmission.
- Crash reports contain only the Solvr and macOS versions, the failure type and available Solvr stack frames identified by module and offset. Raw crash dumps and sheet content, even anonymized, never leave the Mac through telemetry.
- Usage reports preserve action order within a telemetry session without linking separate sessions. The same restrictions apply if the provider changes.
- Local diagnostics can still contain sensitive data. Filtering outgoing reports does not remove that data from local storage.

## References

- [docs/product/PRD.md](../product/PRD.md)
- [docs/adr/009-use-sentry-cloud-for-telemetry.md](009-use-sentry-cloud-for-telemetry.md)
- https://linear.app/adeonir-labs/issue/ADK-493/report-solvr-failures-and-usage-without-personal-data
- [GLOSSARY.md](../../GLOSSARY.md)

## Sources

- None
