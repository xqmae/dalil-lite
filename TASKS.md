# TASKS.md — Dalil Lite Execution Checklist & Acceptance Criteria

Sequential execution checklist (`T-01`–`T-17`) and acceptance checks (`AC-01`–`AC-15`) for offline-only v1. Each task points to [SPEC.md](SPEC.md) and [ARCHITECTURE.md](ARCHITECTURE.md) instead of duplicating them; Human Gate verdicts are recorded as ADRs in [docs/adr/](docs/adr/).

---

## 1. Sequential Execution Checklist (`T-01` to `T-17`)

### Phase 1: Platform Baseline & Technical Validation Gates

- [ ] **T-01** `[Platform & Baseline]` Configure Windows & Android identity, manifests (`allowBackup="false"`, `dataExtractionRules`, `supportsRtl="true"`, no `INTERNET`), add `pdfrx: ^3.2.0` + `pdfrxFlutterInitialize()`, split CI tests (`ubuntu-latest` fakes vs `windows-latest` native FFI), and add a temporary PDF-open smoke screen in `app/lib/main.dart` ([ARCHITECTURE.md §2 & §7](ARCHITECTURE.md)).  
  *Done when:* Opening a sample PDF displays page count on Windows and Android; CI passes on both runners.
- [ ] **T-02** `[Fixtures & Fonts]` Commit static `Noto Sans Arabic` Regular & Bold TTFs (`app/assets/fonts/`); add `app/tool/fixtures/generate_fixtures.py` and commit synthetic fixtures + expected-text `.txt` files + `app/test/fixtures/README.md` ([ARCHITECTURE.md §7](ARCHITECTURE.md)).  
  *Done when:* Fonts, generator, all fixture categories, expected texts, and README are committed; CI never runs the generator.
- [ ] **T-03** `[Accessibility]` **[HUMAN GATE 1 — Windows NVDA & Android TalkBack]** Evolve the `main.dart` harness to validate keyboard + NVDA reading of `Text`, `SelectableText`, `TextField`, autofocused `AlertDialog`, single-announcement live regions, and dialog focus restoration (plus Android TalkBack sanity check); decide if minimal Windows paragraph TTS fallback is needed.  
  *Done when:* Written verdict (widget choice, live-region pattern, TTS decision) is committed as an ADR in `docs/adr/`.
- [ ] **T-04** `[Text Extraction]` **[HUMAN GATE 2 — Arabic Extraction & Geometry]** Evaluate `pdfrx` structured text on synthetic and real-world Arabic *tashkil* and English PDFs; measure logical word order, diacritic fidelity, and vertical line gaps.  
  *Done when:* Extraction matches expected-text fixtures; normalization and line-gap threshold are committed as an ADR in `docs/adr/`.

### Phase 2: Deep Core Modules (`DocumentText`, `DocumentLibrary`, `DocumentSession`)

- [ ] **T-05** `[text/]` Implement pure-Dart `DocumentText` (paragraph/column splitting, English de-hyphenation, per-paragraph BiDi direction, Arabic-normalized search, *tashkil*-aware UTF-16 highlight span mapping) tuned from Gate 2 ([ARCHITECTURE.md §5](ARCHITECTURE.md)).  
  *Done when:* Unit tests pass for Arabic (*tashkil*), English hyphenation, mixed RTL/LTR, neutral paragraphs, 2-column jumps, whitespace-only pages, and Arabic search normalization.
- [ ] **T-06** `[session/]` Implement internal `PdfBackend` (`pdfrx` adapter with one-shot `passwordProvider`, `pageCount < 1` rejection, structured/plain text, clean `close()` + in-memory test fake) with tagged native FFI tests on `windows-latest` ([ARCHITECTURE.md §4](ARCHITECTURE.md)).  
  *Done when:* Every fixture test (Arabic, encrypted, corrupt, page 250 of 300-page PDF) passes on `windows-latest` with zero handle leaks.
- [ ] **T-07** `[library/ & session/]` Implement `DocumentLibrary` (5-table SQLite WAL incl. `app_settings`, atomic import/self-heal, startup temp cleanup, keystore passwords, close-before-delete session registry) and `DocumentSession` (`persistent` vs `ephemeral` `PersistenceMode`, reading position debounce/flush, bookmarks, whole-document search) ([ARCHITECTURE.md §3–§4](ARCHITECTURE.md)).  
  *Done when:* Interface tests pass across import, self-heal, corrupt/`>200 MB` cleanup, `persistent` vs `ephemeral` encrypted sessions (including `"Forget saved password"`), bookmarks, resume flush, search, and cascade delete on both fake and Windows FFI adapters.

### Phase 3: Accessible Reader UI (EN/AR), Resume, Bookmarks & Search

- [ ] **T-08** `[ui/]` Implement EN/AR ARB localization, 4 accessible themes, independent Reader/chrome scaling, `Navigator` routing (replacing the `T-01`/`T-03` harness), 3-step Welcome wizard, Settings screen, and Library screen ([SPEC.md §2 & §6](SPEC.md), [ARCHITECTURE.md §2](ARCHITECTURE.md)).  
  *Done when:* Onboarding, EN/AR mirroring, themes, scaling, single/batch import, library filter, rename, and cascading delete pass widget tests and announce cleanly with NVDA & TalkBack.
- [ ] **T-09** `[ui/]` Build Reader screen (top-bar-only controls, lazy paragraph list with Gate 1 widget + per-paragraph `Directionality`, bound focus shift, go-to-page, `"Copy page text"`, live Settings return, missing-document dialog, encrypted-document password & `"Forget saved password"` flow, optional Gate 1 Windows TTS) ([SPEC.md §3–§4 & §6](SPEC.md)).  
  *Done when:* Navigation, bound focus, RTL/LTR isolation, `persistent`/`ephemeral` flows, and all Reader controls pass widget tests and announce cleanly on Windows and Android.
- [ ] **T-10** `[ui/]` Wire accessible Bookmarks UI, **Find on current page** (inline *tashkil*-aware highlights + `"Match X of Y"`), and uncapped lazy **Search whole document** (skipped-scanned-page count + jump-to-paragraph) ([SPEC.md §4](SPEC.md)).  
  *Done when:* Quick exit resumes on the exact page on both platforms; bookmarks work in both persistence modes; in-page and whole-document search match vocalized/kashida Arabic & English and jump accurately.
- [ ] **T-11** `[Build/CI]` Upload runnable Windows release and debug/unsigned Android APK artifacts from `.github/workflows/ci.yml`.  
  *Done when:* CI builds and uploads both artifacts on push/PR to `main`.
- [ ] **T-12** `[Milestone M1]` **[HUMAN GATE]** Run `AC-01`–`AC-12` and `AC-15` (M1 scope) on Windows and Android CI builds; resolve blocking defects.  
  *Done when:* Every M1 acceptance check passes on both platforms.

### Phase 4: Offline PaddleOCR (Milestone M2)

- [ ] **T-13** `[session/ & text/]` **[HUMAN GATE 3 — Offline OCR]** Add capped `renderPageBitmap` to `PdfBackend`; implement internal `OcrBackend` (`flutter_onnxruntime` + `image`, mobile `det`/`rec_ar`/`rec_en`, no `cls.onnx`, `DocumentText` BiDi visual-to-logical reorder + RTL row sort) and verify Windows & Android (`arm64-v8a` required; `armeabi-v7a` best-effort) CI builds bundle models ([ARCHITECTURE.md §6](ARCHITECTURE.md)).  
  *Done when:* Scanned Arabic, English, and mixed fixtures extract in logical order on both targets without UI freeze or leaks; model tier, threshold, ABI notes, and verdict are committed as an ADR in `docs/adr/`.
- [ ] **T-14** `[session/ & ui/]` Wire page-by-page OCR into `DocumentSession` and Reader UI (cooperative cancellation, `PersistenceMode`-gated `ocr_pages` caching, `"Run OCR"`, opt-in `"Auto-OCR empty pages"` with non-looping `ocrFailed` cache, `"Re-run OCR"` preserving prior good text on failure, `"Revert to PDF text"`, and whole-document search over cached OCR) ([SPEC.md §5](SPEC.md), [ARCHITECTURE.md §6](ARCHITECTURE.md)).  
  *Done when:* Scanned and garbled pages populate and cache OCR; blank scans cache `ocrFailed` without looping; deleting a `LibraryDocument` cascades `ocr_pages`.
- [ ] **T-15** `[Milestone M2]` **[HUMAN GATE]** Run `AC-13`, `AC-14`, `AC-11` (`ocr_pages` cascade clause), `"Revert to PDF text"`, and whole-document search over cached OCR on Windows and Android CI builds.  
  *Done when:* Every M2 check passes on both platforms.

### Phase 5: Local Release Packaging & Final Acceptance

- [ ] **T-16** `[Build]` Add high-contrast app icons, Android ProGuard ONNX keep rule, Android release keystore via CI secrets, portable Windows `.zip` (with verified MSVC DLLs & SmartScreen release note), and signed split Android APKs (`arm64-v8a` required; `armeabi-v7a` best-effort); verify Android manifest contains no `INTERNET` permission ([ARCHITECTURE.md §7](ARCHITECTURE.md)).  
  *Done when:* Windows `.zip` and signed split `.apk`s install and run cleanly on target devices with zero network permissions.
- [ ] **T-17** `[Release]` **[HUMAN GATE]** Execute `AC-01`–`AC-15` on final release artifacts and commit release notes & known limitations.  
  *Done when:* Project Complete — `AC-01`–`AC-15` pass on Windows and Android.

---

## 2. Acceptance Checks (`AC-01` to `AC-15`)

- [ ] **AC-01** *(Windows, M1/Release)* Extract Windows build, launch, and import a PDF. The **LibraryDocument** appears in the **DocumentLibrary**.
- [ ] **AC-02** *(Windows, M1/Release)* Open a **DocumentSession**. NVDA reads page 1 text (or fallback TTS if Gate 1 triggered).
- [ ] **AC-03** *(Windows, M1/Release)* Use Next, Previous, and Go to page. NVDA announces page numbers, bounds, and validation errors.
- [ ] **AC-04** *(Android, M1/Release)* Install Android APK, import and open a **LibraryDocument**. TalkBack reads page 1 text.
- [ ] **AC-05** *(Android, M1/Release)* Use Next, Previous, and Go to page. TalkBack announces page numbers and bounds.
- [ ] **AC-06** *(Both, M1/Release)* Restart app. The **DocumentLibrary** still lists the imported **LibraryDocument**.
- [ ] **AC-07** *(Both, M1/Release)* Import corrupt or oversized (`> 200 MB`) file. App announces error; zero stray files remain on disk.
- [ ] **AC-08** *(Both, M1/Release)* Open Arabic test PDF (with *tashkil*). Extracted text renders cleanly in logical order matching expected text.
- [ ] **AC-09** *(Both, M1/Release)* Open encrypted test PDF. Wrong password announces error; right password opens; `"Remember password"` OFF keeps page count, reading position, bookmarks, and OCR strictly in memory (`ephemeral`); ON persists securely and `"Forget saved password"` wipes all persisted artifacts.
- [ ] **AC-10** *(Both, M1/Release)* Close app immediately after navigating to page 5 (including Windows window close). Reopen resumes on page 5.
- [ ] **AC-11** *(Both, M1/Release)* Delete a **LibraryDocument** after confirmation. PDF copy, saved password, reading position, bookmarks, OCR cache (M2), and database row are all removed.
- [ ] **AC-12** *(Both, M1/Release)* Open 300-page PDF, jump to page 250, add/rename/jump/delete bookmarks, and run in-page + whole-document search (including Arabic *tashkil*/Tatweel/Alef/NFKC matching). Search jumps accurately to matching paragraphs.
- [ ] **AC-13** *(Both, M2/Release)* Open scanned Arabic & English PDFs offline; verify manual `"Run OCR"`, `"Auto-OCR empty pages"`, `"Re-run OCR"` on a garbled page, `"Revert to PDF text"`, and whole-document search over cached OCR without UI freeze.
- [ ] **AC-14** *(Both, M2/Release)* Run OCR on an unreadable/blank scan. App announces failure without fabricating text and caches `ocrFailed` so Auto-OCR does not loop on revisit.
- [ ] **AC-15** *(Both, M1/Release)* Switch UI between English and Arabic (RTL), toggle all 4 themes and Reader font size (`18pt–32pt` with clamped chrome scaling). UI mirrors cleanly while document paragraphs retain their own RTL/LTR direction.
