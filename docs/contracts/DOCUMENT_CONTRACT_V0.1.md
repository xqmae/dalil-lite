# Document Contract v0.1

**Owner:** Member C (Reading / TTS)
**Status:** Draft
**Consumers who sign off:** Member B (import, rendering), Member D (backend)

## Purpose
Describes one imported PDF as the rest of the app sees it.

## Fields

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `id` | string | yes | SHA-256 hash of the file's bytes, as 64 lowercase hex characters. The same bytes always give the same `id`, even if the file is renamed or moved. |
| `title` | string | yes | Display name. Defaults to the file name without its extension. The user may edit it. |
| `fileName` | string | yes | File name at import. Informational only; never used as identity. |
| `pageCount` | integer | yes | Number of pages, at least 1. |
| `storagePath` | string | yes | Path inside the app's own storage folder where the imported copy lives. |
| `sizeBytes` | integer | yes | File size in bytes. |
| `importedAt` | string | yes | Import time, ISO 8601 in UTC. |

## Example
```json
{
  "id": "3a7bd3e2360a3d29eea436fcfb7e44c735d117c42d1c1835420b6b9942dd4f1b",
  "title": "Annual Report 2025",
  "fileName": "annual-report-2025.pdf",
  "pageCount": 312,
  "storagePath": "documents/3a7bd3e2360a3d29eea436fcfb7e44c735d117c42d1c1835420b6b9942dd4f1b.pdf",
  "sizeBytes": 18234567,
  "importedAt": "2026-12-01T09:30:00Z"
}
```
(The `id` above is an example value only.)

## Rules
1. `id` comes from the file's **content**, never from its path or name.
2. Importing the same bytes twice returns the existing Document instead of creating a second one.
3. Import copies the file into app storage first; `storagePath` points at that copy.
4. Pages are numbered `1..pageCount` for people and `0..pageCount-1` inside the code. See `READING_POSITION_CONTRACT_V0.1.md`.

## Questions for reviewers
- **B:** Can you supply `pageCount` at import time? What should happen for password-protected or corrupt files: no Document at all, or a Document with an error state?
- **D:** Does the backend ever need `id`? Phase 1 forbids sending real document content to any provider.
