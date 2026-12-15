# SPEC.md — Dalil Lite Product Specification

Single source of truth for **what** Dalil Lite does for its users and **why**. Technical architecture lives in [ARCHITECTURE.md](ARCHITECTURE.md); domain terms live in [GLOSSARY.md](GLOSSARY.md); execution tasks live in [TASKS.md](TASKS.md); lasting architectural decisions live in [docs/adr/](docs/adr/).

---

## 1. Product Vision & Scope

Blind and low-vision readers working with Arabic (including *tashkil* / diacritics), English, and mixed RTL/LTR PDF textbooks, handouts, and scanned notes face broken screen-reader reading order, clipped diacritics, and unreadable scans.

**Dalil Lite** is an **accessible, strictly offline PDF reader** for Windows and Android that:
- Reads digital Arabic (*tashkil*), English, and mixed RTL/LTR documents faithfully with native screen readers (**NVDA** on Windows 10/11 64-bit, **TalkBack** on Android 10+).
- Recovers text from scanned or garbled pages **100% offline** via on-device OCR.
- Makes **zero network requests** and requires no account, cloud setup, or internet permission.

### Non-Goals (v1)
- **No iOS, macOS, Linux, or Web targets** — focus QA on Windows NVDA and Android TalkBack.
- **No Cloud AI, user accounts, backend server, or cross-device sync** — see [ADR 0001](docs/adr/0001-offline-only-v1.md).
- **No custom keyboard shortcuts or custom touch gestures** — rely strictly on standard NVDA and TalkBack navigation.
- **No OS `"Open with / Share"` intent handling or batch whole-document OCR in v1** — keep memory and battery usage safe on modest hardware.

---

## 2. DocumentLibrary & Import

- **Import:** Users import one or multiple PDFs at a time from inside the app. Batch imports finish with a single accessible summary announcement (imported, duplicate, and failed counts).
- **Content-based identity:** Each **LibraryDocument** is identified by its PDF content rather than filename or path. Re-importing an identical document announces `"Already in library: <title>"` without duplicating storage or splitting bookmarks. If the local copy was deleted externally, re-importing the same PDF self-heals the missing copy while preserving existing bookmarks and reading position.
- **Validation:** Corrupt files, 0-page PDFs, and oversized files (`200 MB` default cap) are rejected cleanly with an accessible error and zero leftover files on disk.
- **Management:** The **DocumentLibrary** sorts most recently opened or added first, displays title, page count (or `"page count unknown"` for locked encrypted documents), and added date, and supports title filtering (`"Search library"`, hidden when empty), renaming (rejecting blank names; allowing duplicate titles across distinct documents), and confirmed cascading deletion of all associated data.

---

## 3. DocumentSession, PersistenceMode & Encrypted Documents

- Opening a password-protected **LibraryDocument** prompts for the password (re-prompting on wrong password, allowing Cancel).
- An optional **"Remember password"** checkbox stores the password in the OS credential store and discloses that enabling it switches the **DocumentSession** to `persistent` **PersistenceMode** (allowing local storage of page count, reading position, bookmarks, and cached OCR text).
- When **"Remember password"** is off, the **DocumentSession** runs in `ephemeral` **PersistenceMode**: page count, reading position, bookmarks, and OCR text stay strictly in memory for the active session and are never written to disk.
- **`"Forget saved password"`** (in the Reader menu) deletes the stored password, resets page count to unknown, and immediately deletes persisted reading position, bookmarks, and OCR cache from disk while switching the currently open **DocumentSession** to `ephemeral` mode until closed (the current page, bookmarks, and OCR text remain available in memory for the rest of that visit, then are discarded).
- If the OS credential store fails to read a saved password (for example, after an Android lock-screen reset), the app falls back to prompting for the password instead of crashing.
- If a **LibraryDocument** copy is missing on disk when opened, an accessible dialog offers `"Remove from library"` (cascading delete) or `"Back to library"`.

---

## 4. Reading, BiDi Isolation, Bookmarks & Search

- **Faithful text extraction:** Preserve document reading order and all Arabic *tashkil* without heuristic header/footer deletion. Split lines into readable paragraphs (avoiding cross-column merges in 2-column layouts) and rejoin English cross-line hyphenation while never de-hyphenating Arabic.
- **Per-paragraph direction isolation:** Every paragraph renders in its own RTL or LTR direction determined by its first strong directional character (neutral-only paragraphs fall back to page majority direction, then active UI language). Switching the app language never flips document paragraph direction.
- **Instant resume & bookmarks:** Page changes (including bookmark jumps) persist reading position in `persistent` sessions, flushing immediately on Android backgrounding or Windows window close so closing within a second never loses the current page. Users can add multiple named bookmarks per page (defaulting blank labels to localized `"Page X"`), jump to, rename (rejecting blank names), and delete them.
- **Copy page text:** A Reader menu action copies the current page's paragraphs separated by blank lines and announces `"Copied to clipboard"`; disabled on empty or unreadable pages.
- **Arabic-normalized search:**
  - **Find on current page:** Next/Previous match, `"Match X of Y"` announcements, and inline match highlighting that keeps trailing *tashkil* attached to its base letter.
  - **Search whole document:** Uncapped, cancellable scan across native text and cached OCR text, announcing only start and final summary (including how many un-OCR'd scanned pages were skipped), with jump-to-paragraph results.
  - **Matching rules (shared with `"Search library"`):** Strip Arabic *tashkil* and Tatweel (`ـ`), normalize Alef variants (`أ/إ/آ/ٱ → ا`), apply Unicode compatibility normalization, keep `ة`/`ه` and `ى`/`ي` distinct, and match English case-insensitively — without altering displayed text.

---

## 5. Offline OCR

- **Page-by-page Arabic and English OCR**, running strictly on-device with zero network traffic.
- **Empty pages:** Strictly whitespace-only pages display `"This page has no text."` and a prominent `"Run OCR on this page"` button.
- **Opt-in Auto-OCR:** When `"Auto-OCR empty pages"` is enabled in Settings, landing briefly on a whitespace-only page runs OCR automatically unless a cached outcome already exists (including cached unreadable/blank outcomes, preventing re-run loops). Auto-OCR never triggers on pages that already have an embedded text layer.
- **Garbled text-layer override:** `"Re-run OCR on this page"` lets users run OCR on any page with broken embedded text. Successful OCR overrides the native text for reading and whole-document search, reversible via `"Revert to PDF text"` (which discards that page's OCR result). If a manual re-run fails on a page that already has valid text or a prior good OCR result, the app announces failure and preserves the existing good text.
- **Honest failure & cancellation:** Blank or unreadable scans announce failure without fabricating text. Users can cancel OCR anytime, and leaving a page cancels in-flight OCR automatically without freezing the UI or screen reader.
- **Logical reading order:** Arabic OCR output is reordered into logical Unicode reading order while preserving embedded LTR digits and Latin tokens.

---

## 6. Accessibility, Localization, Themes & Privacy

- **Bilingual UI:** Full English (LTR) and Arabic (RTL) localization defaulting to the OS language, with an instant persistent in-app toggle.
- **Typography & themes:** Bundled open-source Arabic font with generous line spacing so *tashkil* marks never clip. Independent light/dark mode (`system`, `light`, `dark`) plus a high-contrast toggle producing four themes (Light, Dark, High-Contrast Light, High-Contrast Dark, `>= 7:1` where practical and strictly `>= 4.5:1`).
- **Independent text scaling:** An in-app `18pt–32pt` Reader font-size slider controls document text directly without multiplying by OS scaling, while UI chrome honors OS text scaling clamped safely so controls never clip.
- **Screen-reader ergonomics:**
  - Every control has explicit accessible names and roles (never depending on Windows hints dropped by UIA), async updates use single-announcement live regions, and closing dialogs restores focus cleanly. A minimal Windows paragraph TTS fallback is added only if early NVDA testing proves it necessary.
  - **First-run onboarding:** Focused 3-step wizard (`Language` → `Theme & High-Contrast` → `Reader Font Size`) with live bilingual *tashkil* previews, `Back`/`Next`, and `Skip`.
  - **Reader navigation:** All navigation and tool controls sit in a compact top bar above the paragraph list (zero bottom bar so keyboard/NVDA users never tab past paragraphs to turn pages). Focus stays on `Next`/`Previous` during continuous flips and shifts cleanly to the active sibling (or page indicator on a 1-page document) at page bounds; `Go to page` moves focus to the page header/first paragraph. Returning from Settings resumes the exact same page with updated preferences applied immediately.
- **Local data isolation:** All imported documents, databases, and OCR caches are excluded from OS cloud backups and Android device-to-device data transfers.
