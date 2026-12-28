# ADR-002: Match the longest defined variable name

- Status: accepted
- Created: 2026-10-30
- Updated: 2026-10-30

## Context

Variable names can contain spaces. A sheet can define names with a shared prefix, such as `despesa` and `despesa mensal`. The language needs to distinguish a complete variable reference from a shorter name followed by other text.

## Decision

We will recognize the longest complete variable name defined before the reference. When comparing names, any run of spaces, tabs, and non-breaking spaces between words counts as one space.

## Alternatives Considered

- **Require quotes around names containing spaces:** This would add quoting syntax to references that can be resolved from complete names already defined in the sheet.

## Consequences

- When both `despesa` and `despesa mensal` are defined, `despesa mensal * 2` uses `despesa mensal`.
- Names containing spaces can be referenced without quotes.
- With `despesa mensal` defined, `despesa  mensal` written with two spaces or a tab refers to the same variable.
- Parsing a reference depends on the variable names visible at that point in the sheet. Splitting text at spaces alone is insufficient.
- Adding, removing, or renaming a preceding definition can change how subsequent text is recognized.

## References

- [Intent 001: Calculate everyday expressions correctly](https://linear.app/adeonir-labs/document/intent-001-calculate-everyday-expressions-correctly-8ab18a72d392)
- [docs/adr/001-resolve-variables-from-preceding-definitions.md](001-resolve-variables-from-preceding-definitions.md)

## Sources

- None
