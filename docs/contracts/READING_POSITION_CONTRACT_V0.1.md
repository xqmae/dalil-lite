# ReadingPosition Contract v0.1

**Owner:** Member C (Reading / TTS)
**Status:** Draft
**Consumers who sign off:** Member A (reader screens), Member B (page navigation)

## Purpose
Remembers where a reader stopped in a document, so reopening the document returns to that place.

## Fields

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `documentId` | string | yes | The `id` of the Document this position belongs to. |
| `pageIndex` | integer | yes | **0-based** page number, from 0 to `pageCount - 1`. The screen shows `pageIndex + 1`. |
| `textOffset` | integer or null | no | Reserved for Phase 2: character offset inside the page's text, for resuming speech. Always `null` in v0.1. |
| `updatedAt` | string | yes | When the position was saved, ISO 8601 in UTC. |
| `schemaVersion` | integer | yes | Version of this stored shape. `1` for v0.1. |

## Example
```json
{
  "documentId": "3a7bd3e2360a3d29eea436fcfb7e44c735d117c42d1c1835420b6b9942dd4f1b",
  "pageIndex": 11,
  "textOffset": null,
  "updatedAt": "2026-12-01T09:42:10Z",
  "schemaVersion": 1
}
```
This reader is on page **12** of the document (`pageIndex 11` plus 1).

## Rules
1. There is one position per document. A new save replaces the old one.
2. **Pages are 0-based inside the code and 1-based on screen.** Convert only at the screen boundary: the UI displays `pageIndex + 1`, and turns the number a user types back into `pageIndex` by subtracting 1.
3. Saved on every page-change event from the reader (Member B's page navigation).
4. If a saved `pageIndex` is at or beyond the document's `pageCount`, clamp it to the last page.
5. A change to the stored shape needs a new `schemaVersion` and a note at the next integration session.

## Questions for reviewers
- **A:** Does the library screen need "last opened" time? `updatedAt` could serve.
- **B:** Will your page-change event carry the 0-based index? Please confirm the event shape.
