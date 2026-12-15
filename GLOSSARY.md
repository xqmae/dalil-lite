# Dalil Lite

Accessible, offline PDF reader for blind and low-vision readers working with Arabic (including *tashkil*), English, and mixed RTL/LTR documents.

## Language

**DocumentLibrary**:
The device-local collection of imported **LibraryDocument** entries and user preferences.
_Avoid_: catalog, library store, repository

**LibraryDocument**:
A PDF imported into the **DocumentLibrary**, uniquely identified by its content rather than its filename or folder path.
_Avoid_: item, file, PDF

**DocumentSession**:
An unlocked, currently open **LibraryDocument** spanning a single reading visit from open until close.
_Avoid_: open handle, reader state

**PersistenceMode**:
Whether a **DocumentSession** saves derived artifacts (page count, reading position, bookmarks, OCR text) to the device (`persistent`) or keeps them strictly temporary for the active session (`ephemeral`, used for password-protected documents whose password is not remembered).
_Avoid_: cache flag, privacy flag

**DocumentText**:
The pure text-processing rules shared by PDF extraction, Offline OCR, Reader search, and "Search library": paragraph splitting, per-paragraph direction, and Arabic-normalized matching.
_Avoid_: text utils, parser, helpers

**PageText**:
The readable content of one page of a **DocumentSession**: an ordered list of **Paragraph** entries plus a page status (`nativeText`, `noText`, `ocrSuccess`, or `ocrFailed`).
_Avoid_: page content, extracted text

**Paragraph**:
A run of text on a page that is read as one unit and carries its own reading direction (RTL or LTR).
_Avoid_: block, line, chunk

**OCR outcome**:
The cached result of running Offline OCR on one page: `ocrSuccess` (readable text that overrides the embedded text layer) or `ocrFailed` (nothing readable found; no text is fabricated).
_Avoid_: OCR status, scan result

**Human Gate**:
A task that stops implementation until a person verifies behavior on real devices or screen readers and records a written verdict as an ADR.
_Avoid_: checkpoint, review step

**Milestone**:
A Human Gate that runs a defined set of acceptance checks on both platforms: M1 (accessible offline reader) or M2 (Offline OCR).
_Avoid_: release, phase
