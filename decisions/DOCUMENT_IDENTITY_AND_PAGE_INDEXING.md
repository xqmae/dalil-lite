# Decision — Document Identity and Page Indexing

**Owner / risk owner:** Member C · **Date:** 2026-12-01 · **Status:** Proposed, pending B and D comments

## Context
Every other feature (library, reading position, later highlights) needs a stable way to say "this document" and "this page". Two choices are needed: how a document is identified, and how pages are numbered.

## Options for identity
1. **File path.** Simple, but changes when a file is moved or renamed, and two copies of one file look different.
2. **Random ID made at import (UUID).** Stable once made, but importing the same file twice creates two documents.
3. **Content hash (SHA-256 of the file's bytes).** Same bytes always give the same ID, whatever the name or folder. Duplicates are detected for free.

## Evidence
- Option 1 fails on rename and move, and on duplicate copies.
- Option 2 cannot detect duplicates without extra work.
- Option 3 is proven to fix both. **Not yet measured:** hashing time for a 300+ page file on the slowest team machine (W1, 4 GB RAM). C5 will measure it against the corpus.

## Decision
- **Identity:** content hash, SHA-256, read from the file in chunks so large files never load fully into memory. Imported files are copied into app storage first.
- **Page indexing:** 0-based inside the code, 1-based on screen. Convert only at the screen boundary.

## Limitations
- Two different files never share an ID in practice, but changing even one byte of a PDF changes its ID. A re-saved or edited PDF is treated as a new document.
- Hashing a very large file takes time. If C5 measures this as too slow, import should show progress.

## Risk
Owner: C. Early signal: hashing a 300+ page file takes more than a few seconds on W1. Response: show an import progress state, or hash in the background.
