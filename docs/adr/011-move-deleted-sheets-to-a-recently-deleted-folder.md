# ADR-011: Move deleted sheets to a Recently Deleted folder

- Status: proposed
- Created: 2026-12-31
- Updated: 2026-12-31

## Context

A deleted sheet stays in Recently Deleted for 30 days and can return to its previous folder, which may itself have been deleted while the sheet was in Recently Deleted. The sheet keeps its original title, creation time, last-edit time, folder ID, and identity, and the active sheet list must not see it. Each sheet is one Markdown file in the `Sheets` folder, and the sheet list reads every file in that folder. Each folder is one JSON file in the `Folders` folder, and the folder list reads every file in that folder. The deletion time is separate from the last-edit time, so recovery can keep the original edit date.

## Decision

We will move a deleted sheet's Markdown file from the `Sheets` folder to a `Recently Deleted` folder and store the deletion time in its frontmatter. The file keeps its name and its existing frontmatter fields. Recovery moves the file back to the `Sheets` folder and removes the deletion time from the frontmatter. Permanent removal deletes the file from the `Recently Deleted` folder.

We will move a deleted folder's JSON file from the `Folders` folder to a hidden `Deleted Folders` folder, which the folder list does not read. Recovery of a sheet whose folder ID has no live folder moves the matching folder file back to `Folders` before returning the sheet. A deleted folder's record is removed once no deleted sheet belongs to it.

## Alternatives Considered

- **Keep the file in `Sheets` with a deletion field:** Every reader of active sheets would filter deleted files, and deleted files would remain in the folder that active sheets, search, and export read.
- **Keep a deleted folder in `Folders` with a deletion field:** Every reader of active folders would filter deleted folders, and deleted folders would remain in the folder list.
- **Copy the folder name and creation time into the deleted sheet:** Folder data would be duplicated across sheets, and sheets deleted at different times could carry different names for the same folder.

## Consequences

- The active sheet list, folder grouping, and search read only the `Sheets` folder, so deleted sheets do not appear in them.
- A recovered sheet keeps its original file, identity, dates, and folder ID. When its folder was deleted, recovery restores the folder from `Deleted Folders`, and the folder appears in the sidebar containing the sheet. The sheet belongs to no folder only when no folder record exists in either `Folders` or `Deleted Folders`.
- A deleted folder does not appear in the sidebar or in Recently Deleted; only deleted sheets are listed in Recently Deleted.
- A deleted folder's record is removed when no deleted sheet belongs to it, including when the folder had no sheets, when its last deleted sheet is permanently removed, or when its last deleted sheet expires.
- Recovery moves the folder file back to `Folders` before the sheet file, and returns the folder file to `Deleted Folders` when the sheet move fails, so no restored folder appears without its sheet.
- A failed move leaves the file in its original folder, so the sheet stays active after a failed deletion and stays deleted after a failed recovery.
- The deletion time stays in the frontmatter until recovery or permanent removal, so automatic removal can find expired sheets.
- iCloud sync and export must read sheets from both the `Sheets` folder and the `Recently Deleted` folder.

## References

- [docs/product/PRD.md](../product/PRD.md), FR-25, FR-27, FR-30, FR-32
- [docs/adr/007-store-each-sheet-as-a-markdown-file.md](007-store-each-sheet-as-a-markdown-file.md)
- [Intent 012: Recover deleted sheets](https://linear.app/adeonir-labs/document/intent-012-recover-deleted-sheets-ca55e3d7b2fe)

## Sources

- None
