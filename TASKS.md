# TASKS.md — Dalil Lite Execution Checklist & Acceptance Criteria

Sequential execution checklist (`T-01`–`T-17`, with `T-07` split into `T-07a`/`T-07b`) and acceptance checks (`AC-01`–`AC-20`) for offline-only v1. Each task points to [SPEC.md](SPEC.md) and [ARCHITECTURE.md](ARCHITECTURE.md) instead of duplicating them; Human Gate verdicts are recorded as ADRs in [docs/adr/](docs/adr/).

**Done-when convention:** *Automated* criteria (unit/widget tests, CI) must pass before a coding agent flips a task's checkbox. *Manual* criteria (NVDA, TalkBack, physical devices) are checked by a human and roll up into the named Human Gate; an agent never marks them verified.

---

## 1. Sequential Execution Checklist (`T-01` to `T-17`)

### Phase 1: Platform Baseline & Technical Validation Gates

- [x] **T-01** `[Platform & Baseline]` Configure Windows & Android identity, manifests (`allowBackup="false"`, `dataExtractionRules`, `supportsRtl="true"`, `INTERNET` `tools:node="remove"` in main manifest), add `pdfrx: ^3.2.0` + `pdfrxFlutterInitialize()`, add `app/dart_test.yaml` (`native` tag) and split CI tests (`ubuntu-latest` `--exclude-tags native` vs `windows-latest` `--tags native`), and add a temporary PDF-open smoke screen in `app/lib/main.dart` ([ARCHITECTURE.md §2 & §7](ARCHITECTURE.md)).  
  *Done when (Automated):* CI passes on both runners, including one `native`-tagged `pdfrx` page-count test. *(Manual → T-03):* Opening a sample PDF displays page count on Windows and Android.
- [ ] **T-02** `[Fixtures & Fonts]` Commit static `Noto Sans Arabic` Regular & Bold TTFs (`app/assets/fonts/`); add `app/tool/fixtures/generate_fixtures.py` and commit synthetic fixtures + expected-text `.txt` files + `app/test/fixtures/README.md` ([ARCHITECTURE.md §7](ARCHITECTURE.md)). Oversized-file tests use the injectable `maxImportBytes` cap instead of a committed 200 MB fixture.  
  *Done when (Automated):* Fonts, generator, all fixture categories, expected texts, and README are committed; CI never runs the generator.
- [ ] **T-03** `[Accessibility]` **[HUMAN GATE 1 — Windows NVDA & Android TalkBack]** Evolve the `main.dart` harness to validate keyboard + NVDA reading of `Text`, `SelectableText`, `TextField`, autofocused `AlertDialog`, single-announcement live regions, and dialog focus restoration (plus Android TalkBack sanity check); decide if minimal Windows paragraph TTS fallback is needed (any TTS package requires user approval per [AGENTS.md §4](AGENTS.md)).  
  *Done when:* Written verdict (widget choice, live-region pattern, TTS decision) is committed as an ADR in `docs/adr/`.
- [ ] **T-04** `[Text Extraction]` **[HUMAN GATE 2 — Arabic Extraction & Geometry]** Evaluate `pdfrx` structured text on synthetic and real-world Arabic *tashkil* and English PDFs; measure logical word order, diacritic fidelity, Arabic Presentation Form output, and vertical line gaps.  
  *Done when:* Extraction matches expected-text fixtures; normalization and line-gap threshold are committed as an ADR in `docs/adr/`.

### Phase 2: Deep Core Modules (`DocumentText`, `DocumentLibrary`, `DocumentSession`)

- [ ] **T-05** `[text/]` Implement pure-Dart `DocumentText` (`PageText.status` enum, paragraph/column splitting, English de-hyphenation, per-paragraph BiDi direction, Arabic-normalized search with `unorm_dart` NFKC, *tashkil*-aware UTF-16 highlight span mapping) tuned from Gate 2 ([ARCHITECTURE.md §5](ARCHITECTURE.md)).  
  *Done when (Automated):* Unit tests pass for Arabic (*tashkil*), Arabic Presentation Forms, English hyphenation, mixed RTL/LTR, neutral paragraphs, 2-column jumps, whitespace-only pages, and Arabic search normalization.
- [ ] **T-06** `[session/]` Implement internal `PdfBackend` (`pdfrx` adapter with one-shot `passwordProvider`, `pageCount < 1` rejection, structured/plain text, clean `close()` + in-memory test fake) with `native`-tagged tests on `windows-latest` ([ARCHITECTURE.md §4](ARCHITECTURE.md)).  
  *Done when (Automated):* Every fixture test (Arabic, encrypted, corrupt, page 250 of 300-page PDF) passes on `windows-latest`, and every opened document is closed (open/close counts balance in the adapter).
- [ ] **T-07a** `[library/]` Implement `DocumentLibrary` (5-table SQLite WAL schema `version: 1` incl. seeded `app_settings`, path-based atomic import/self-heal with injectable `rootDir` and `maxImportBytes`, startup `pdfs/*.tmp` sweep, internal `CredentialStore` seam + throwing fake, close-before-delete session registry) ([ARCHITECTURE.md §3](ARCHITECTURE.md)).  
  *Done when (Automated):* Interface tests on real `sqflite_common_ffi` pass across import, duplicate, self-heal, corrupt/oversized cleanup (zero stray files), rename, filter ordering, keystore read failure → password required, and cascade delete.
- [ ] **T-07b** `[session/]` Implement `DocumentSession` (`persistent` vs `ephemeral` `PersistenceMode`, `"Forget saved password"` mid-session switch, reading position debounce/flush and clamping, bookmarks, whole-document search with skipped-page count) ([ARCHITECTURE.md §4](ARCHITECTURE.md)).  
  *Done when (Automated):* Interface tests pass for `persistent` vs `ephemeral` encrypted sessions (zero derived rows written in `ephemeral`), `"Forget saved password"`, bookmarks, resume flush, and search, using the fake `PdfBackend` on Ubuntu and the `pdfrx` adapter in `native` tests.

### Phase 3: Accessible Reader UI (EN/AR), Resume, Bookmarks & Search

- [ ] **T-08** `[ui/]` Implement EN/AR ARB localization, 4 accessible themes, independent Reader/chrome scaling, `Navigator` routing (replacing the `T-01`/`T-03` harness), 3-step Welcome wizard, Settings screen, and Library screen with `file_picker` import (owning `FilePicker.platform.clearTemporaryFiles()`) ([SPEC.md §2 & §6](SPEC.md), [ARCHITECTURE.md §2](ARCHITECTURE.md)).  
  *Done when (Automated):* Onboarding, EN/AR mirroring, themes, scaling, single/batch import summary, duplicate announcement, library filter, rename, and cascading delete pass widget tests. *(Manual → T-12):* Screens announce cleanly with NVDA & TalkBack.
- [ ] **T-09** `[ui/]` Build Reader screen (top-bar-only controls, lazy paragraph list with Gate 1 widget + per-paragraph `Directionality`, bound focus shift, go-to-page, `"Copy page text"`, live Settings return, missing-document dialog, encrypted-document password & `"Forget saved password"` flow, optional Gate 1 Windows TTS) ([SPEC.md §3–§4 & §6](SPEC.md)).  
  *Done when (Automated):* Navigation, bound focus, RTL/LTR isolation, `persistent`/`ephemeral` flows, and all Reader controls pass widget tests. *(Manual → T-12):* Reader announces cleanly on Windows and Android.
- [ ] **T-10** `[ui/]` Wire accessible Bookmarks UI, **Find on current page** (inline *tashkil*-aware highlights + `"Match X of Y"`), and uncapped lazy **Search whole document** (skipped-scanned-page count + jump-to-paragraph) ([SPEC.md §4](SPEC.md)).  
  *Done when (Automated):* Bookmarks work in both persistence modes; in-page and whole-document search match vocalized/kashida/presentation-form Arabic & English and jump accurately in widget tests. *(Manual → T-12):* Quick exit resumes on the exact page on both platforms.
- [ ] **T-11** `[Build/CI]` Upload runnable Windows release and **release-mode** Android APK (debug-key signed) artifacts from `.github/workflows/ci.yml`, failing the build if `aapt2 dump permissions` lists `android.permission.INTERNET`.  
  *Done when (Automated):* CI builds, permission-checks, and uploads both artifacts on push/PR to `main`.
- [ ] **T-12** `[Milestone M1]` **[HUMAN GATE]** Run the M1 checks (`AC-01`–`AC-12` excluding M2 clauses, `AC-15`–`AC-19`) plus deferred Manual criteria from `T-01`–`T-10` on Windows and Android CI builds; resolve blocking defects.  
  *Done when:* Every M1 acceptance check passes on both platforms.

### Phase 4: Offline PaddleOCR (Milestone M2)

- [ ] **T-13** `[session/ & text/]` **[HUMAN GATE 3 — Offline OCR]** Add capped `renderPageBitmap` to `PdfBackend`; implement internal `OcrBackend` (`flutter_onnxruntime` + `image`, mobile `det`/`rec_ar`/`rec_en`, no `cls.onnx`, `DocumentText` BiDi visual-to-logical reorder + RTL row sort) and verify Windows & Android (`arm64-v8a` required; `armeabi-v7a` best-effort) CI builds bundle models; check native libraries load on a 16 KB page-size Android image (risk `R7`) ([ARCHITECTURE.md §6](ARCHITECTURE.md)).  
  *Done when:* Scanned Arabic, English, and mixed fixtures extract in logical order on both targets without UI freeze or leaks; model tier, threshold, ABI/16 KB notes, and verdict are committed as an ADR in `docs/adr/`.
- [ ] **T-14** `[session/ & ui/]` Wire page-by-page OCR into `DocumentSession` and Reader UI (cooperative cancellation, `PersistenceMode`-gated `ocr_pages` caching, `"Run OCR"`, opt-in `"Auto-OCR empty pages"` with non-looping `ocrFailed` cache, `"Re-run OCR"` preserving prior good text on failure, `"Revert to PDF text"` deleting the `ocrSuccess` result, and whole-document search over cached OCR) ([SPEC.md §5](SPEC.md), [ARCHITECTURE.md §6](ARCHITECTURE.md)).  
  *Done when (Automated):* Scanned and garbled pages populate and cache OCR; blank scans cache `ocrFailed` without looping; `ephemeral` sessions write zero `ocr_pages` rows; deleting a `LibraryDocument` cascades `ocr_pages` (all with fake `OcrBackend`). *(Manual → T-15):* OCR runs on both devices without UI freeze.
- [ ] **T-15** `[Milestone M2]` **[HUMAN GATE]** Run `AC-13`, `AC-14`, `AC-20`, and the M2 clauses of `AC-09` and `AC-11` on Windows and Android CI builds.  
  *Done when:* Every M2 check passes on both platforms.

### Phase 5: Local Release Packaging & Final Acceptance

- [ ] **T-16** `[Build]` Add high-contrast app icons, Android ProGuard ONNX keep rule, Android release keystore via CI secrets, portable Windows `.zip` (with verified MSVC DLLs & SmartScreen release note), and signed split Android APKs (`arm64-v8a` required; `armeabi-v7a` best-effort); verify Android manifest contains no `INTERNET` permission ([ARCHITECTURE.md §7](ARCHITECTURE.md)).  
  *Done when:* Windows `.zip` and signed split `.apk`s install and run cleanly on target devices with zero network permissions.
- [ ] **T-17** `[Release]` **[HUMAN GATE]** Execute `AC-01`–`AC-20` on final release artifacts and commit release notes & known limitations.  
  *Done when:* Project Complete — `AC-01`–`AC-20` pass on Windows and Android.

---

## 2. Acceptance Checks (`AC-01` to `AC-20`)

**Milestone index:** M1 (`T-12`) = `AC-01`–`AC-12` (excluding clauses tagged *(M2)*) and `AC-15`–`AC-19`. M2 (`T-15`) = `AC-13`, `AC-14`, `AC-20`, and the *(M2)* clauses of `AC-09`/`AC-11`. Release (`T-17`) = all.

- [ ] **AC-01** *(Windows, M1/Release)* Extract Windows build, launch, and import a PDF. The **LibraryDocument** appears in the **DocumentLibrary**.
- [ ] **AC-02** *(Windows, M1/Release)* Open a **DocumentSession**. NVDA reads page 1 text (or fallback TTS if Gate 1 triggered).
- [ ] **AC-03** *(Windows, M1/Release)* Use Next, Previous, and Go to page. NVDA announces page numbers, bounds, and validation errors.
- [ ] **AC-04** *(Android, M1/Release)* Install Android APK, import and open a **LibraryDocument**. TalkBack reads page 1 text.
- [ ] **AC-05** *(Android, M1/Release)* Use Next, Previous, and Go to page. TalkBack announces page numbers and bounds.
- [ ] **AC-06** *(Both, M1/Release)* Restart app. The **DocumentLibrary** still lists the imported **LibraryDocument**.
- [ ] **AC-07** *(Both, M1/Release)* Import corrupt or oversized (`> 200 MB`) file. App announces error; zero stray files remain on disk.
- [ ] **AC-08** *(Both, M1/Release)* Open Arabic test PDF (with *tashkil*). Extracted text renders cleanly in logical order matching expected text.
- [ ] **AC-09** *(Both, M1/Release)* Open encrypted test PDF. Wrong password announces error; right password opens; `"Remember password"` OFF keeps page count, reading position, bookmarks, and OCR *(M2)* strictly in memory (`ephemeral`); ON persists securely and `"Forget saved password"` wipes all persisted artifacts (including OCR cache *(M2)*).
- [ ] **AC-10** *(Both, M1/Release)* Close app immediately after navigating to page 5 (including Windows window close). Reopen resumes on page 5.
- [ ] **AC-11** *(Both, M1/Release)* Delete a **LibraryDocument** after confirmation. PDF copy, saved password, reading position, bookmarks, OCR cache *(M2)*, and database row are all removed.
- [ ] **AC-12** *(Both, M1/Release)* Open 300-page PDF, jump to page 250, add/rename/jump/delete bookmarks, and run in-page + whole-document search (including Arabic *tashkil*/Tatweel/Alef/NFKC matching). Search jumps accurately to matching paragraphs.
- [ ] **AC-13** *(Both, M2/Release)* Open scanned Arabic & English PDFs offline; verify manual `"Run OCR"`, `"Auto-OCR empty pages"`, `"Re-run OCR"` on a garbled page, `"Revert to PDF text"`, and whole-document search over cached OCR without UI freeze.
- [ ] **AC-14** *(Both, M2/Release)* Run OCR on an unreadable/blank scan. App announces failure without fabricating text and caches `ocrFailed` so Auto-OCR does not loop on revisit.
- [ ] **AC-15** *(Both, M1/Release)* Switch UI between English and Arabic (RTL), toggle all 4 themes and Reader font size (`18pt–32pt` with clamped chrome scaling). UI mirrors cleanly while document paragraphs retain their own RTL/LTR direction.
- [ ] **AC-16** *(Both, M1/Release)* Fresh install shows the 3-step onboarding (`Language` → `Theme & High-Contrast` → `Reader Font Size`) with working `Back`/`Next`/`Skip`; choices persist across restart and onboarding does not reappear.
- [ ] **AC-17** *(Both, M1/Release)* Batch-import several PDFs including one duplicate and one corrupt file: a single summary announces imported/duplicate/failed counts and the duplicate announces `"Already in library: <title>"`. Delete the local copy externally and re-import: the copy self-heals with bookmarks and position intact. Rename rejects blank names; `"Search library"` filters by title.
- [ ] **AC-18** *(Both, M1/Release)* Opening a **LibraryDocument** whose local copy is missing offers `"Remove from library"` / `"Back to library"`; an unreadable saved password falls back to the password prompt without crashing; `"Copy page text"` copies paragraphs and announces `"Copied to clipboard"`, and is disabled on empty pages.
- [ ] **AC-19** *(Both, M1/Release)* Offline & data isolation: the release APK lists no `android.permission.INTERNET` (`aapt2 dump permissions`); the merged manifest has `allowBackup="false"` and `dataExtractionRules`; Windows data lives under `%APPDATA%\Dalil\Dalil Lite\` and survives replacing the extracted build folder.
- [ ] **AC-20** *(Both, M2/Release)* Run OCR on a scanned page of an encrypted PDF with `"Remember password"` OFF: OCR text is readable and searchable during the session, no `ocr_pages` row is written, and it is gone after reopening.

---

## 3. Risks → Gates

| ID | Risk | Severity | Mitigation / Gate |
| :--- | :--- | :--- | :--- |
| **R1** | Windows NVDA / UIA gaps with Flutter text widgets (`Semantics.hint` dropped, double live-region announcements, dialog focus loss) | High | Human Gate 1 (`T-03`); minimal Windows paragraph TTS fallback only if Gate 1 triggers it. |
| **R2** | `pdfrx` Arabic extraction order, *tashkil* loss, Presentation Form output, or Windows 10 diacritic clipping | High | Human Gate 2 (`T-04`) on `T-02` fixtures; `unorm_dart` NFKC in `T-05`; bundled `Noto Sans Arabic` (`height >= 1.6`) in `T-08`. |
| **R3** | PaddleOCR Arabic visual-order reversal corrupting digits/Latin runs, RTL box order, or peak RAM on 4 GB Windows / older Android | High | `OcrBackend` off the UI thread, BiDi visual-to-logical reorder, `150–200 DPI` / `<= 2048px` cap; Human Gate 3 (`T-13`). |
| **R6** | Android backup/D2D leaking PDFs or SQLite, a plugin merging `INTERNET`, or `ON DELETE CASCADE` silently disabled | High | `allowBackup="false"` + `dataExtractionRules` + `INTERNET tools:node="remove"` (`T-01`), `aapt2` CI check (`T-11`), `PRAGMA foreign_keys = ON` in `onConfigure` (`T-07a`); `AC-19`. |
| **R7** | PDFium / ONNX Runtime `.so` files not 16 KB page-aligned, failing to load on Android 15+ 16 KB devices | Medium | Verify on a 16 KB emulator image in `T-13` and `T-16`; record in the Gate 3 ADR. |
| **R8** | A Windows TTS fallback (if Gate 1 requires it) needs a package outside the allowlist | Low | Ask the user at Gate 1 and record the package choice in the Gate 1 ADR before `T-09`. |
