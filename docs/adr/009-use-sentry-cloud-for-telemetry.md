# ADR-009: Use Sentry Cloud for telemetry

- Status: proposed
- Created: 2026-12-29
- Updated: 2026-12-29

## Context

Solvr’s maintainer needs to diagnose crashes and service failures and see which features people use. Cached data can hide a failed lookup from the person using the app. The maintainer needs to see these failures without running a separate service for each kind of report.

## Decision

We will use Sentry Cloud for crashes and operational errors and Sentry Logs for ordered usage events.

## Alternatives Considered

- **TelemetryDeck for usage and Sentry for failures:** The maintainer would have to manage two integrations and consult separate services to investigate a change in usage.
- **Grafana Cloud with a custom crash integration:** Solvr would need a separate way to group crashes and inspect their stack frames.

## Consequences

- The maintainer can investigate failures and feature use in one project.
- Switching providers requires replacing the Sentry integration and adapting queries that depend on its event format.

## References

- [docs/product/PRD.md](../product/PRD.md)
- [docs/adr/010-sanitize-telemetry-before-transmission.md](010-sanitize-telemetry-before-transmission.md)
- https://linear.app/adeonir-labs/issue/ADK-493/report-solvr-failures-and-usage-without-personal-data
- https://docs.sentry.io/product/logs/

## Sources

- None
