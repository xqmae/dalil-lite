# ARCHITECTURE.md — Dalil Lite Technical Architecture

Technical design implementing [SPEC.md](SPEC.md) using the domain vocabulary in [GLOSSARY.md](GLOSSARY.md). Milestones M1 (Phases 1–3) are specified in full; Milestone M2 (Phase 4, Offline OCR) stays an outline until empirical Gate 3 results land in [docs/adr/](docs/adr/).

---

## 1. Deep Module Structure

```mermaid
flowchart TB
  UI["ui/\nWelcome, Library, Reader,\nSearch, Bookmarks, Settings,\nThemes & EN/AR l10n"]
  LIB["library/ — DocumentLibrary\nSQLite WAL (5 tables incl. app_settings),\natomic PDF copy, keystore, session registry"]
  SES["session/ — DocumentSession\nPersistenceMode, page loading, OCR merge,\nwhole-document search, position flush"]
  TXT["text/ — DocumentText\nPure Dart: paragraph/column split, BiDi,\nOCR reorder, Arabic search & tashkil spans"]
  PDF["PdfBackend (internal seam)\npdfrx adapter | test fake"]
  OCR["OcrBackend (internal seam)\nPaddleOCR ONNX adapter | test fake"]
  CRED["CredentialStore (internal seam)\nflutter_secure_storage adapter | test fake"]

  UI --> LIB
  UI --> SES
  UI --> TXT
  LIB -. opens & tracks .-> SES
  LIB -. internal seam .-> CRED
  SES --> TXT
  SES -. internal seam .-> PDF
  SES -. internal seam .-> OCR

  style LIB fill:#0f172a,color:#f8fafc,stroke:#0f172a
  style SES fill:#0f172a,color:#f8fafc,stroke:#0f172a
  style TXT fill:#0f172a,color:#f8fafc,stroke:#0f172a
  style PDF fill:#f5f5f4,stroke:#64748b,stroke-dasharray: 5 5
  style OCR fill:#f5f5f4,stroke:#64748b,stroke-dasharray: 5 5
  style CRED fill:#f5f5f4,stroke:#64748b,stroke-dasharray: 5 5
```

- **SDK & UI:** Flutter `3.50.0` (stable) / Dart `^3.14.0` (`.fvmrc`), decoupled Material (`package:material_ui/material_ui.dart`), built-in `ChangeNotifier`/`ValueNotifier`, `Navigator` 1.0, constructor injection.
- **Directory layout (`app/lib/`):**
  - `library/` — `DocumentLibrary` (owns SQLite WAL, `app_settings`, atomic path-based PDF import/delete, the internal `CredentialStore` seam, and active session registry).
  - `session/` — `DocumentSession` plus internal `PdfBackend` and `OcrBackend` seams and their production/test adapters.
  - `text/` — `DocumentText` (pure Dart, zero I/O, zero adapters; sole package dependency `unorm_dart` for NFKC).
  - `ui/` — Screens, EN/AR ARB localization, 4 accessible themes, and accessibility helpers.
- **Seam discipline:** `PdfBackend` and `OcrBackend` are **internal seams** of `session/`, and `CredentialStore` is an internal seam of `library/`; each has two real adapters (native plugin/FFI on Windows/Android + in-memory fake for `flutter test`; the `CredentialStore` fake can be told to throw on read). SQLite has **no** fake — it runs on real `sqflite_common_ffi` on every runner. `DocumentLibrary` receives `rootDir` (production: `path_provider.getApplicationSupportDirectory()`) and `maxImportBytes` (default `200 MB`) via constructor injection so tests use temp directories and tiny caps. `ui/` never touches raw PDFium handles, SQLite tables, or `PersistenceMode` conditionals.

---

## 2. Platform Configuration & UI Accessibility

- **Windows (`app/windows/`):**
  - `windows/runner/main.cpp`: window title `L"Dalil Lite"`.
  - `windows/runner/Runner.rc`: lock `CompanyName = "Dalil"`, `ProductName = "Dalil Lite"`, `FileDescription = "Dalil Lite"` so `path_provider.getApplicationSupportDirectory()` resolves stably to `%APPDATA%\Dalil\Dalil Lite\` across portable `.zip` upgrades.
  - `windows/CMakeLists.txt`: keep `BINARY_NAME = "dalil_lite"`.
- **Android (`app/android/`):**
  - `app/build.gradle.kts`: `minSdk = 29`, `applicationId = "com.dalil.dalil_lite"`.
  - `src/main/AndroidManifest.xml`: `android:label="Dalil Lite"`, `android:supportsRtl="true"`, `android:allowBackup="false"`, `android:dataExtractionRules` blocking Android 12+ cloud & D2D extraction, and **no `android.permission.INTERNET`** (OS-enforced offline v1). Declare `<uses-permission android:name="android.permission.INTERNET" tools:node="remove"/>` so no plugin manifest can merge it back in.
  - `src/debug/` and `src/profile/` manifests keep the template `INTERNET` permission for Flutter tooling only (build-type manifests outrank `tools:node="remove"` in main); every APK used for acceptance testing is built in **release** mode.
  - `app/proguard-rules.pro` (Phase 4): `-keep class ai.onnxruntime.** { *; }`.
- **Fonts, localization & scaling (`app/lib/ui/`):**
  - `flutter_localizations` + `intl` ARB files (`app_en.arb`, `app_ar.arb`).
  - Static `Noto Sans Arabic` Regular and Bold TTFs in `app/assets/fonts/` with line height `>= 1.6`.
  - Independent `themeMode` (`system | light | dark`) + `highContrast` (`bool`) producing 4 themes (`>= 7:1` where practical, strictly `>= 4.5:1`).
  - Reader text renders directly at `fontSizePt` (`18.0..32.0`, unmultiplied by OS `textScaler`); UI chrome clamps `MediaQuery.textScaler` to `<= 1.75x`.
- **Accessibility rules:**
  - Put essential Windows accessible text in `Semantics` labels/roles (Windows UIA drops `Semantics.hint`).
  - Use a single-announcement live-region pattern for async status changes and restore focus cleanly on dialog close (validated in Gate 1).
  - Reader uses a compact top bar above a lazy `ListView.builder` (zero bottom bar); wrap every paragraph in explicit `Directionality(textDirection: paragraph.direction)`.
  - Page-bound focus stays on `Next`/`Previous` during continuous flips and shifts explicitly to the active sibling (or page indicator on a 1-page document) at page 1 or last page.

---

## 3. `DocumentLibrary` (`app/lib/library/`)

Owns all persistent local state behind one deep module; tested through its interface against temp directories and in-memory/temp SQLite FFI.

### Storage Layout & SQLite v1 Schema (`dalil_lite.db`)
`<app_private_dir>` is the injected `rootDir` (production: `path_provider.getApplicationSupportDirectory()`):
```text
<app_private_dir>/
├── dalil_lite.db        # SQLite WAL via sqflite_common_ffi (bundled sqlite3 3.x)
└── pdfs/<sha256>.pdf    # Copied via *.tmp -> flush -> atomic rename
```

Use `sqflite_common_ffi` `^2.4.0` (SQLite bundled through `sqlite3` 3.x build hooks; never add the end-of-life `sqlite3_flutter_libs`). Initialize `sqfliteFfiInit()` and `databaseFactory = databaseFactoryFfi` on both Windows and Android. Open with `version: 1`; `onCreate` runs the schema below and seeds the single `app_settings` row (`INSERT INTO app_settings (id) VALUES (1)`); future schema changes go through `onUpgrade` only. In `onConfigure` execute `PRAGMA foreign_keys = ON`, `PRAGMA busy_timeout = 5000`, and `PRAGMA journal_mode = WAL` (via `rawQuery`, since it returns a row). Generate `bookmarks.id` as RFC 4122 UUIDv4 via `Random.secure()`.

```sql
CREATE TABLE app_settings (
  id                       INTEGER PRIMARY KEY CHECK (id = 1),
  locale_code              TEXT CHECK (locale_code IN ('en', 'ar')), -- NULL = follow OS
  theme_mode               TEXT NOT NULL DEFAULT 'system' CHECK (theme_mode IN ('system', 'light', 'dark')),
  high_contrast            INTEGER NOT NULL DEFAULT 0,
  font_size_pt             REAL NOT NULL DEFAULT 18.0,
  auto_ocr_empty_pages     INTEGER NOT NULL DEFAULT 0,
  has_completed_onboarding INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE library_documents (
  id             TEXT PRIMARY KEY,          -- 64-char lowercase SHA-256 of PDF bytes
  display_name   TEXT NOT NULL,             -- Editable title (default: filename without .pdf)
  page_count     INTEGER,                   -- NULL for encrypted docs unless persistent
  added_at       TEXT NOT NULL,             -- ISO-8601 UTC
  last_opened_at TEXT,                      -- ISO-8601 UTC (order: COALESCE(last_opened_at, added_at) DESC)
  file_name      TEXT NOT NULL              -- Original imported filename
);

CREATE TABLE reading_positions (
  document_id    TEXT PRIMARY KEY REFERENCES library_documents(id) ON DELETE CASCADE,
  page_index     INTEGER NOT NULL,          -- 0-based internally; UI shows page_index + 1
  updated_at     TEXT NOT NULL
);

CREATE TABLE bookmarks (
  id             TEXT PRIMARY KEY,
  document_id    TEXT NOT NULL REFERENCES library_documents(id) ON DELETE CASCADE,
  page_index     INTEGER NOT NULL,
  label          TEXT NOT NULL,
  created_at     TEXT NOT NULL
);

CREATE TABLE ocr_pages (
  document_id     TEXT NOT NULL REFERENCES library_documents(id) ON DELETE CASCADE,
  page_index      INTEGER NOT NULL,
  status          TEXT NOT NULL CHECK (status IN ('ocrSuccess', 'ocrFailed')),
  paragraphs_json TEXT NOT NULL,            -- JSON array of { text, direction }
  updated_at      TEXT NOT NULL,
  PRIMARY KEY (document_id, page_index)
);

CREATE INDEX idx_bookmarks_document ON bookmarks(document_id, page_index);
```

### Invariants Owned by `DocumentLibrary`
- **Preferences:** Single-row `app_settings` (clamping `font_size_pt` to `18.0..32.0`); no separate `settings.json` file or cross-store recovery coupling.
- **Atomic import & self-heal:** `import(List<String> paths)` is path-based (no picker dependency). Reject files `> maxImportBytes` pre-copy → streamed SHA-256 → if `id` exists, self-heal missing `pdfs/<id>.pdf` atomically and return duplicate status → copy via `pdfs/<id>.pdf.tmp` → flush → rename → validate via `PdfBackend` (`pageCount >= 1`, `null` on `passwordRequired`) → close handle → insert row. Delete temp/partial files on failure; sweep stray `pdfs/*.tmp` on startup. (`ui/` owns `file_picker` and calls `FilePicker.platform.clearTemporaryFiles()` in `finally` on Android and on startup.)
- **Close-before-delete lock guarantee:** `DocumentLibrary` tracks active `DocumentSession` instances. Deleting a `LibraryDocument` closes any open session first (preventing Windows file-lock failures), deletes the `library_documents` row (cascading child tables), deletes `pdfs/<id>.pdf`, and deletes any saved password in `flutter_secure_storage`.
- **Keystore resilience:** Remembered passwords live behind the internal `CredentialStore` seam (`flutter_secure_storage` adapter) keyed by `document_id`. Keystore read failures are caught and treated as "password required" instead of crashing (tested via the throwing fake).

---

## 4. `DocumentSession` (`app/lib/session/`)

Returned by `DocumentLibrary` when opening an unlocked `LibraryDocument`. Owns every per-session invariant behind one interface:

- **`PersistenceMode` encapsulation:**
  - `persistent` (unencrypted documents, or encrypted documents with `"Remember password"` on): reads/writes page count, reading position, bookmarks, and OCR cache through SQLite.
  - `ephemeral` (encrypted documents with `"Remember password"` off): swaps to in-memory session storage for page count, reading position, bookmarks, and OCR cache — zero derived bytes touch disk.
  - `"Forget saved password"` deletes the keystore entry, resets `page_count = NULL`, deletes persisted `reading_positions`, `bookmarks`, and `ocr_pages` rows, and switches the active session to `ephemeral` until closed. The session's current page count, position, bookmarks, and OCR results are kept as in-memory copies for the rest of the visit and discarded on close.
- **Reading position flush:** `1s` debounce on page navigation (including bookmark jumps) plus immediate unthrottled flush on Android pause/background and Windows `WidgetsBindingObserver.didRequestAppExit()`; clamps saved `pageIndex` to `0..pageCount - 1` on reopen.
- **Whole-document search:** Async page-by-page scan over native text (`page.loadText()`) and cached OCR pages (yielding between pages without passing native handles across Dart isolates), delegating matching to `DocumentText` and tracking skipped un-OCR'd scanned pages.
- **Internal `PdfBackend` seam (`pdfrx: ^3.2.0`):**
  - Initialize via `pdfrxFlutterInitialize()` in `main()`.
  - `open(path, {password})` supplies `password` **at most once** to `pdfrx`'s retrying `passwordProvider` (then `null`), cleanly separating `passwordRequired`, `wrongPassword`, `invalidFile` (`pageCount < 1`), and `unknown`.
  - Exposes `pageCount`, structured visual lines (built from `page.loadText()` `PdfPageRawText` + `charRects` per [ADR 0003](docs/adr/0003-gate2-arabic-extraction.md) so Arabic *tashkil* is never shattered by `loadStructuredText()`'s angle splitter → `List<TextLine>` with top-down `Rect` bounds), lightweight plain text (`page.loadText()` for search), capped bitmap rendering (`150–200 DPI` / `<= 2048px` with explicit native disposal, Phase 4), and `close()`.

---

## 5. `DocumentText` (`app/lib/text/`)

Pure-Dart, zero-I/O module shared by PDF extraction, Offline OCR, Reader search, and `"Search library"`:

- **Page status:** `PageText.status` is exactly one of `nativeText` (embedded text layer used), `noText` (whitespace-only text layer, no cached OCR), `ocrSuccess` (cached/fresh OCR overrides the page), or `ocrFailed` (OCR ran and found nothing readable; no text is fabricated).
- **Paragraph & column splitting:** Takes `List<TextLine>` in PDFium/OCR order (no heuristic header/footer stripping; whitespace-only → `noText`). Starts a new paragraph on vertical gaps clearly above the page median (threshold tuned in Gate 2), on **negative** vertical deltas (preventing 2-column merges), or at blank lines. Rejoins English cross-line hyphenation (`exam-` + `ple` → `example`); never de-hyphenates Arabic. Preserves all Arabic *tashkil*.
- **Per-paragraph BiDi direction:** First strong directional character (skipping digits/punctuation/whitespace), falling back to page majority strong direction, then active UI locale. Output: `PageText { pageIndex, paragraphs: List<Paragraph(text, direction)>, status }`.
- **Arabic-normalized search & highlight spans:** Strips *tashkil* and Tatweel (`ـ`, `U+0640`), normalizes Alef (`أ/إ/آ/ٱ → ا`), applies Unicode NFKC via `unorm_dart` (Dart has no built-in normalization; NFKC folds the Arabic Presentation Forms `U+FB50–U+FDFF` / `U+FE70–U+FEFF` that PDFium often emits), keeps `ة`/`ه` and `ى`/`ي` distinct, lowercases English, and maps match ranges back to UTF-16 indices keeping trailing *tashkil* attached to their base letter.
- **OCR BiDi reordering (Phase 4):** Visual-to-logical reordering for Arabic OCR lines (preserving embedded LTR digits/Latin tokens) plus RTL row sorting before paragraph splitting.

---

## 6. Milestone M2 Outline — Offline OCR (Phase 4)

Kept concise until Gates 1–2 complete and Gate 3 (`T-13`) empirically selects thresholds and model tier:

- **Engine & models:** `flutter_onnxruntime` + `image` behind `session/`'s internal `OcrBackend` seam, running native async `session.run(...)` off the UI thread (never passing `OrtSession`/`OrtValue` across Dart isolates). Start with lightweight mobile ONNX models (`~15–25 MB` total in `app/assets/models/`): `det.onnx`, `rec_ar.onnx` + `dict_ar.txt`, `rec_en.onnx` + `dict_en.txt` (no `cls.onnx` in v1; escalate via Git LFS / build script only if Gate 3 requires server models).
- **Pipeline:** Render capped bitmap → `det.onnx` → `rec_ar.onnx` first, falling back to `rec_en.onnx` on low confidence or predominantly Latin output → `DocumentText` visual-to-logical BiDi reorder + paragraph split.
- **Caching, precedence & cancellation:** `autoOcrEmptyPages` runs only on whitespace-only (`noText`) pages after `~300ms` debounce and skips any cached `ocr_pages` row (including `ocrFailed`). Cached `ocrSuccess` overrides native text (reversible via `"Revert to PDF text"`, which deletes the `ocrSuccess` result so the page returns to `nativeText`), and failed manual `"Re-run OCR"` preserves prior good text. Cancel cooperatively after render, after `det.onnx`, and before each line crop; discard stale results on page change.

---

## 7. Test Fixtures, CI & Local Release Packaging

- **Synthetic fixtures (`T-02`):** `app/tool/fixtures/generate_fixtures.py` (Python, Playwright headless Chromium with bundled static `Noto Sans Arabic`, `pikepdf`, `img2pdf`) regenerates committed fixtures in `app/test/fixtures/` (English, Arabic with *tashkil*, mixed RTL/LTR, scanned Arabic & English, encrypted, corrupt, 300-page PDF + expected-text `.txt`). CI never runs the generator.
- **Test tags (`app/dart_test.yaml`):** declares a `native` tag for tests that need real PDFium or ONNX Runtime. Local `fvm flutter test` on Windows runs everything.
- **CI (`.github/workflows/ci.yml`):** `verify` on `ubuntu-latest` (`pub get --enforce-lockfile`, `dart format`, `flutter analyze --fatal-infos`, `flutter test --exclude-tags native` — pure-Dart, widget, and real `sqflite_common_ffi` tests with fake `PdfBackend`/`OcrBackend`/`CredentialStore`); `test-native` on `windows-latest` (`flutter test --tags native` for `pdfrx` and `flutter_onnxruntime`); `build-android` (release-mode APK, then fail if `aapt2 dump permissions` lists `android.permission.INTERNET`); `build-windows`; artifact uploads.
- **Release packaging (`T-16`):** High-contrast app icons, Android ProGuard ONNX keep rule, unsigned portable Windows `.zip` (bundling PDFium, ONNX models, and verified MSVC DLLs; SmartScreen note in release notes), and signed split Android APKs (`--split-per-abi`: `arm64-v8a` required; `armeabi-v7a` best-effort).
