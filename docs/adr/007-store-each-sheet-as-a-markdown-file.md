# ADR-007: Store each sheet as a Markdown file

- Status: proposed
- Created: 2026-10-30
- Updated: 2026-12-31

## Context

Solvr saves each sheet locally after each change, and a sheet can be edited without an internet connection. A sheet is text in a format close to Markdown, with a title, a creation time, and a last-edit time. Two later features read sheets in other ways: iCloud sync of sheets, and export and import of sheets as text. Solvr runs on macOS 26 or later. Folders group sheets, and a folder has a name and a creation time and exists with no sheets in it.

## Decision

We will store each sheet as one Markdown file in the Application Support folder of Solvr. The frontmatter of the file holds the title, the creation time, the last-edit time, and, for a sheet in a folder, the folder ID. A sheet in the `Recently Deleted` folder also holds the deletion time in a `deleted` field, as [ADR-011](011-move-deleted-sheets-to-a-recently-deleted-folder.md) records; the field is absent from an active sheet. A sheet that belongs to no folder has no folder field. The file name is the UUID of the sheet.

We will store each folder as one JSON file in a `Folders` folder next to the `Sheets` folder. The file holds the name and the creation time of the folder, and the file name is the UUID of the folder.

## Alternatives Considered

- **SwiftData:** It keeps sheet text inside a managed database, so a sheet is not a file and exchanging sheets as text needs a separate export step.
- **SQLite:** It has the same property as SwiftData and adds code for the schema and the access to it.
- **One file with all folders:** One damaged file loses every folder.

## Consequences

- A sheet is readable and editable outside Solvr, and each sheet is one unit for sync and for export.
- Renaming a sheet changes the frontmatter only. The file name stays the same.
- The sheet list reads the frontmatter of every file. A file with no valid frontmatter does not appear in the list.
- Search over sheet text reads the files, because there is no query engine.
- Each save replaces the whole file.
- A folder file that cannot be read is skipped, reported, and left unchanged, and the other folders still appear.

## References

- [docs/product/PRD.md](../product/PRD.md), FR-8, FR-15, FR-16, FR-26
- [Intent 002: Keep and reuse saved sheets](https://linear.app/adeonir-labs/document/intent-002-keep-and-reuse-saved-sheets-cd646abfdd70)
- [Intent 014: Keep sheets and folders synced](https://linear.app/adeonir-labs/document/intent-014-keep-sheets-and-folders-synced-b9eddae62cbd)
- [Intent 015: Export and import sheets as text](https://linear.app/adeonir-labs/document/intent-015-export-and-import-sheets-as-text-f53cd1ac8fb9)

## Sources

- None
