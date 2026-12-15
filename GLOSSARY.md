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
