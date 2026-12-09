# SPEC.md — Dalil Lite Technical & Product Specification

Single source of truth for **what** Dalil Lite is and **how** every subsystem behaves.  
See [AGENTS.md](AGENTS.md) for coding-agent rules/commands, [PLAN.md](PLAN.md) for the sequential execution checklist (`T-01`–`T-26`) and acceptance criteria (`AC-01`–`AC-24`), and [docs/DESIGN_RATIONALE.md](docs/DESIGN_RATIONALE.md) for design rationales and glossary definitions.

---

## 1. Product Overview, Target Platforms & Non-Goals

Dalil Lite is an accessible, local-first PDF reader built for blind and low-vision users reading Arabic (including *tashkil*), English, and mixed RTL/LTR documents, with offline OCR for scanned pages and optional privacy-first Cloud AI study assistance.

### Target Platforms & Identity
- **Windows:** Windows 10 (64-bit, 22H2+) & Windows 11 (64-bit); window title `"Dalil Lite"`; NVDA (primary screen reader).
- **Android:** Android 10+ (API 29+, `minSdk = 29`); `applicationId = "com.dalil.dalil_lite"`, `android:label="Dalil Lite"`, `android:supportsRtl="true"`, `android:allowBackup="false"`, `<uses-permission android:name="android.permission.INTERNET" />` in `src/main/AndroidManifest.xml`; TalkBack (primary screen reader).
- **Framework:** Flutter `3.50.0` (stable) / Dart `^3.14.0` (pinned via `.fvmrc`), using `package:material_ui/material_ui.dart`.

### Explicit Non-Goals
- No iOS, macOS, Linux, or Web targets.
- No cross-device cloud sync (local-first; schema and SHA-256 identity remain sync-compatible for future versions).
- No custom keyboard shortcuts or custom touch gestures (rely strictly on NVDA/TalkBack native navigation).
- No Google ML Kit (lacks Arabic OCR support).
- No mandatory user account (all local reading, bookmarks, and offline OCR work 100% offline without signing in).

---

## 2. System Architecture & Module Boundaries

```mermaid
flowchart TB
    subgraph Client["Flutter Client (app/) — Windows & Android"]
        UI["ui/: Welcome, Library, Reader, Search, Settings, Bookmarks, OCR, Cloud, Figure"]
        Core["core/: Theme, EN/AR l10n, Navigator routes, Accessibility"]
        Engine["engine/: PdfEngine (pdfrx), Paragraph/BiDi Splitter, OcrEngine (PaddleOCR ONNX)"]
        Storage["storage/: SettingsStore (JSON), SQLite (dalil_lite.db), PDF Importer, Secure Storage"]
        Cloud["cloud/: AuthClient (Google Sign-In), HTTPS CloudClient"]
        UI --> Core
        UI --> Engine
        UI --> Storage
        UI --> Cloud
    end

    subgraph Server["Python / FastAPI Proxy (backend/) — Phase 5+"]
        AuthMW["google-auth Verifier & Windows PKCE Exchange/Refresh"]
        Policy["Pydantic Validators, Atomic Quotas & $5/day Cap"]
        Adapter["OpenAI-Compatible Adapter (AI_PROVIDER_MODE: mock | local | cloud)"]
        Repo["Account & Quota Repository (SQLite local / Firestore prod)"]
        Logger["Zero-Content Privacy Logger"]
        AuthMW --> Policy --> Adapter
        Policy --> Repo
        Policy --> Logger
    end

    Cloud -- "HTTPS + Bearer Google ID Token" --> AuthMW
    Adapter -. "mock / local loopback ($0)" .-> LocalLLM["Local Model (Ollama / LM Studio) or Mock"]
    Adapter -. "cloud (explicit prod opt-in only)" .-> CloudLLM["External Multimodal AI Provider"]
```

### State Management & Dependency Injection
- Built-in `ChangeNotifier` / `ValueNotifier` controllers and `Navigator` (1.0) routing.
- Constructor dependency injection for `PdfEngine`, `OcrEngine`, `SettingsStore`, `LibraryStore`, `ReadingPositionStore`, `BookmarkStore`, `OcrCacheStore`, `ConversationStore`, `AuthClient`, and `CloudClient`.

---

## 3. Document Engine & Text Segmentation

### `PdfEngine` Interface (`pdfrx: ^3.2.0`)
- Initialize via `WidgetsFlutterBinding.ensureInitialized()` and `await pdfrxFlutterInitialize()` in `main()`.
- Operations:
  - `open(path, {password})`: returns handle or throws typed `PdfOpenError` (`passwordRequired`, `wrongPassword`, `invalidFile`, `unknown`). Because `pdfrx`'s `passwordProvider` retries repeatedly until returning `null`, the wrapper supplies `password` **at most once** (then `null` on retry) to avoid infinite loops and cleanly separate `passwordRequired` (`password == null`) from `wrongPassword` (`password != null`).
  - `pageCount`: integer page count (`>= 1`).
  - `pageText(pageIndex)`: returns `RawPageText` (`fullText: String`, `lines: List<TextLine>` where `TextLine = { text: String, bounds: Rect }`, sourced from `page.loadStructuredText(ensureLoaded: true)` and `PdfPageText.fragments`). Returns empty `RawPageText` when a page has no text layer. (Whole-PDF search may use lightweight `page.loadText()` for plain-text scanning.)
  - `renderPageBitmap(pageIndex, {dpi})`: renders page via `PdfPage.render()` **only** for offline OCR and figure capture, capped at `150–200 DPI` / max `2048px`, with explicit native bitmap disposal.
  - `extractEmbeddedImages(pageIndex)`: extracts embedded images via `PdfPage.loadImages()` for figure selection.
  - `close()`: releases native PDFium handles cleanly without leaks.

### Shared Paragraph & BiDi Splitter (`PageText`)
Used identically for `pdfrx` text extraction (`T-06`) and PaddleOCR output (`T-14`):
1. Input: `List<TextLine>` in PDFium/OCR reading order (faithful extraction — no heuristic stripping of repeating headers/footers that risks deleting real content; raw text fallback when bounds are unavailable).
2. Measure the median vertical gap between consecutive lines.
3. Start a new paragraph when a vertical gap clearly exceeds the median (threshold tuned from Gate 2 metrics in `docs/decisions/gate2_arabic.md`) or at blank lines.
4. Join wrapped lines within a paragraph using a single space; rejoin **English** cross-line hyphenation (`exam-` + `ple` → `example`); **never** de-hyphenate Arabic.
5. Normalize intra-paragraph whitespace while **preserving all Arabic *tashkil* (diacritics)** (apply extra Unicode normalization only if Gate 2 records it).
6. Detect per-paragraph `direction` (`"rtl"` or `"ltr"`) via the **first strong directional character** (skipping digits, whitespace, and punctuation).
7. Output `PageText = { pageIndex: int (0-based), paragraphs: List<Paragraph>, status: "hasText" | "noText" | "ocrSuccess" | "ocrFailed" }`, where `Paragraph = { text: String, direction: "rtl" | "ltr" }`.

---

## 4. Local Storage, SQLite Schema & Import Pipeline

### Hybrid App-Private Storage Layout
Small startup preferences live in JSON (fast read before first frame, safe fallback to defaults), relational/growing data lives in SQLite, and large raw PDFs stay on the filesystem for direct PDFium streaming (see [docs/DESIGN_RATIONALE.md §1](docs/DESIGN_RATIONALE.md#1-local-storage--sqlite)). `<app_private_dir>` resolves via `path_provider.getApplicationSupportDirectory()` (on Windows `%APPDATA%\...`, so local data survives extracting new portable `.zip` releases and works in read-only folders):
```text
<app_private_dir>/
├── settings.json           # Atomic JSON (temp -> flush -> rename); corrupt/missing falls back to defaults
├── dalil_lite.db           # SQLite v1 (sqflite_common_ffi + sqlite3_flutter_libs, no codegen)
└── pdfs/
    └── <sha256>.pdf        # Copied on BOTH Windows & Android via *.tmp -> flush -> atomic rename
```

### `settings.json` Schema
```json
{
  "localeCode": null,
  "themeMode": "system",
  "highContrast": false,
  "fontSizePt": 18.0,
  "autoOcrEmptyPages": false,
  "skipCloudConsent": false,
  "hasCompletedOnboarding": false
}
```
- `localeCode`: `null` (follow OS locale), `"en"`, or `"ar"`.
- `themeMode`: `"system"`, `"light"`, or `"dark"`.
- `fontSizePt`: clamped to `18.0..32.0`.
- `hasCompletedOnboarding`: `false` on first launch (shows one-time Welcome screen for Language, Theme/High-Contrast, and Font Size before entering `LibraryScreen`).

### SQLite v1 Schema (`dalil_lite.db`)
Both Windows and Android initialize `sqfliteFfiInit()` and `databaseFactory = databaseFactoryFfi` (backed by `sqlite3_flutter_libs`) opening `<app_private_dir>/dalil_lite.db`. Every connection executes `PRAGMA foreign_keys = ON;` in `onConfigure` (SQLite disables FK enforcement by default per connection, so this guarantees `ON DELETE CASCADE` always runs) and `rawQuery('PRAGMA journal_mode = WAL')` on open (Write-Ahead Logging for concurrent reads, fast commits, and crash safety; `rawQuery` avoids errors on bindings where `execute` rejects result-returning pragmas). All **6 tables** are created upfront in `version: 1` with an `onUpgrade` hook scaffold (version-guarded callback ready for future schema migrations):

```sql
CREATE TABLE library_items (
  id             TEXT PRIMARY KEY,          -- 64-char lowercase SHA-256 of PDF bytes (immutable identity & disk filename)
  display_name   TEXT NOT NULL,             -- User-editable title shown in LibraryScreen (defaults to filename without extension)
  page_count     INTEGER,                   -- NULL for encrypted PDFs ("page count unknown")
  added_at       TEXT NOT NULL,             -- ISO-8601 UTC
  last_opened_at TEXT,                      -- ISO-8601 UTC (used for recent sorting)
  file_name      TEXT NOT NULL              -- Original imported filename (informational provenance)
);

CREATE TABLE reading_positions (
  item_id        TEXT PRIMARY KEY REFERENCES library_items(id) ON DELETE CASCADE,
  page_index     INTEGER NOT NULL,          -- 0-based internally; UI displays page_index + 1
  updated_at     TEXT NOT NULL              -- ISO-8601 UTC (recency / future sync readiness)
);

CREATE TABLE bookmarks (
  id             TEXT PRIMARY KEY,
  item_id        TEXT NOT NULL REFERENCES library_items(id) ON DELETE CASCADE,
  page_index     INTEGER NOT NULL,          -- 0-based
  label          TEXT NOT NULL,
  created_at     TEXT NOT NULL              -- ISO-8601 UTC
);

CREATE TABLE ocr_pages (
  item_id        TEXT NOT NULL REFERENCES library_items(id) ON DELETE CASCADE,
  page_index     INTEGER NOT NULL,          -- 0-based
  status         TEXT NOT NULL CHECK (status IN ('ocrSuccess', 'ocrFailed')),
  paragraphs_json TEXT NOT NULL,            -- JSON array of { text, direction }
  updated_at     TEXT NOT NULL,             -- ISO-8601 UTC (diagnostics / cache lifecycle / sync readiness)
  PRIMARY KEY (item_id, page_index)
);

CREATE TABLE cloud_conversations (
  id             TEXT PRIMARY KEY,
  item_id        TEXT NOT NULL REFERENCES library_items(id) ON DELETE CASCADE,
  page_index     INTEGER NOT NULL,
  kind           TEXT NOT NULL CHECK (kind IN ('summarize', 'explain', 'ask', 'figure')), -- Thread-level mode; text and figure threads are separate
  detail_mode    TEXT CHECK (detail_mode IN ('concise', 'detailed')), -- Figure-only description verbosity (NULL for text kinds)
  figure_source  TEXT,                      -- Specific image/crop on the page (distinct from PDF item_id): {"embeddedImageIndex":2} or {"crop":{"left":0,"top":0.5,"right":1,"bottom":1}}
  created_at     TEXT NOT NULL,
  updated_at     TEXT NOT NULL
);

CREATE TABLE cloud_messages (
  id              TEXT PRIMARY KEY,
  conversation_id TEXT NOT NULL REFERENCES cloud_conversations(id) ON DELETE CASCADE,
  seq             INTEGER NOT NULL,         -- Monotonic per-conversation order (prevents timestamp ties)
  role            TEXT NOT NULL CHECK (role IN ('user', 'assistant')),
  content         TEXT NOT NULL,
  created_at      TEXT NOT NULL,            -- ISO-8601 UTC wall-clock timestamp (UI display & diagnostics)
  UNIQUE (conversation_id, seq)
);

CREATE INDEX idx_bookmarks_item ON bookmarks(item_id, page_index);
CREATE INDEX idx_conversations_item_updated ON cloud_conversations(item_id, updated_at DESC);
```

### PDF Import, Deletion & Resume Rules
- **Import flow:** Supports multi-PDF batch selection (ending with one accessible summary announcement, e.g., imported/duplicate/failed counts). Per file: reject files exceeding configurable `maxImportBytes` (default `200 MB`) pre-copy → streamed chunked SHA-256 hash → if `id` already exists, return existing `LibraryItem` → copy via `pdfs/<id>.pdf.tmp` → flush → atomic rename to `pdfs/<id>.pdf` → open via `PdfEngine` to read `pageCount` (saving `null` on `passwordRequired`) → close handle → insert `library_items` row (run hashing/copying of large PDFs off the UI thread with accessible progress feedback if needed). Any failure removes temp/copied files so zero stray files remain.
- **Cascading delete:** After confirmation dialog, delete the `library_items` row (cascading `reading_positions`, `bookmarks`, `ocr_pages`, `cloud_conversations`, `cloud_messages`), delete `pdfs/<id>.pdf`, and remove any remembered password in `flutter_secure_storage`.
- **Reading position flush:** Save on page change (including jumping to a bookmark) with a `1s` debounce (avoids excessive writes during rapid flipping), plus an immediate unthrottled flush on Android pause/background and Windows `WidgetsBindingObserver.didRequestAppExit()` (cancels the debounce so closing within `1s` never loses the last page). Clamp saved `pageIndex` into `0..pageCount - 1` on reopen.
- **Encrypted PDF passwords:** Prompt on open (re-prompt on `wrongPassword`, allow Cancel) with an optional **"Remember password"** checkbox storing the password in `flutter_secure_storage` (Windows Credential Manager / Android Keystore) keyed by `itemId`, clearly disclosing to the user that enabling it also allows caching offline OCR text on the device (otherwise encrypted-PDF OCR stays in memory for the current unlocked session only and `library_items.page_count` stays `NULL` in SQLite; when remembered, `page_count` may be backfilled on unlock). Expose a **`"Forget saved password"`** action in the Reader menu for encrypted PDFs with a saved password, which removes the stored password, resets `page_count` to `NULL`, and immediately deletes its cached `ocr_pages` rows.

---

## 5. UI, Localization, Themes & Accessibility

- **Localization (`l10n`):** English (`en`, LTR) and Arabic (`ar`, RTL) via `flutter_localizations` + `intl` ARB files, defaulting to OS locale with an accessible in-app language toggle in `SettingsScreen` persisted in `settings.json`.
- **Typography:** Bundle open-source `Noto Sans Arabic` in `app/assets/fonts/` (committed in `T-02`) with line height `>= 1.6` so Arabic *tashkil* renders cleanly across Windows 10/11 and Android.
- **Themes & Font Scaling:** Light, Dark, and High-Contrast themes (all color pairs `>= 4.5:1` contrast) plus an in-app font size slider (`18pt–32pt`), all persisted in `settings.json`.
- **Screens:**
  - **`WelcomeScreen` (first-run only):** Shown once when `hasCompletedOnboarding == false`, letting users pick Language (`EN`/`AR`), Theme/High-Contrast, and Font Size (`18–32pt`) before continuing to `LibraryScreen` (all changeable anytime in `SettingsScreen`).
  - **`LibraryScreen`:** In-app PDF-only multi-file `file_picker` (no OS `"Open with / Share"` intent handling in v1; single accessible summary announcement per batch; importing a single already-existing PDF announces `"Already in library: <displayName>"` and stays on `LibraryScreen`), accessible `"Search library"` title filter box (Arabic *tashkil*/Alef & English case-insensitive matching over `displayName`; hidden when library is empty), list sorted by most recently opened/added (showing `displayName`, page count or `"page count unknown"`, added date), rename `displayName`, accessible empty-state message (explicit guidance when no PDFs are imported yet), cascading delete confirmation dialog, and navigation to `SettingsScreen`.
  - **`ReaderScreen`:** Lazy `ListView.builder` (instantiates visible paragraphs on demand to keep memory and the accessibility tree light) rendering one accessible text widget per `Paragraph` wrapped in explicit `Directionality(textDirection: paragraph.direction)` (isolated from UI locale); `"This page has no text."` state; `Next` / `Previous` buttons (disabled at bounds; keep focus on `Next`/`Previous` so users can flip multiple pages smoothly while a single-announcement live region announces `"Page X of Y"`); go-to-page input (1-based) with accessible validation (moves focus to the page header/first paragraph on jump); **Text Search** (both quick **Find on current page** with Next/Previous match + `"Match X of Y"` announcements, and cancellable **Search whole PDF** via async page-by-page scanning reusing the open unlocked `PdfDocument` handle through `pdfrx`'s internal worker — `page.loadText()` + cached `ocr_pages`, yielding between pages rather than passing native handles across Dart isolates — with page + snippet results jumping to the matching paragraph and explicitly announcing skipped un-OCR'd scanned pages in the results summary, e.g. `"3 matches found — 95 scanned pages without OCR were not searched"`; search matching strips Arabic *tashkil* (diacritics), normalizes Alef forms `أ/إ/آ → ا`, and matches English case-insensitively while leaving displayed Reader text untouched); `"Copy page text"` Reader menu action (`Clipboard.setData`, announcing `"Copied to clipboard"`); direct access to `SettingsScreen` from the Reader menu (returning to the exact same page with updated font size/theme/Auto-OCR applied immediately); missing-file error dialog offering `"Remove from library"` (cascading delete) and `"Back to library"`; Bookmarks UI (multiple named bookmarks allowed per page; Add dialog prompting for a custom bookmark label, list with Jump — which updates `reading_positions` like normal navigation — Rename, Delete); `"Forget saved password"` Reader menu action for encrypted PDFs with a saved password; OCR, Cloud Text, Saved Conversations, and Figure actions; minimal Windows paragraph TTS fallback **only** if Gate 1 (`T-03`) triggers it.
  - **`SettingsScreen`:** Single predictable destination (reachable from both `LibraryScreen` and `ReaderScreen`'s menu) for Language (EN/AR), Theme / High-Contrast / Font Size (`18–32pt`), `"Auto-OCR empty pages"` toggle, Cloud Consent reset (`skipCloudConsent`), Google Sign-In / Sign-Out, Clear Conversations, and Delete Account.
- **Screen-Reader Rules:** Assign explicit Windows UIA-compatible accessible names and roles; avoid relying on `Semantics.hint` on Windows (dropped by Flutter's Windows UIA bridge); ensure single-announcement live regions for async states (so widget rebuilds do not double-announce status updates) and clean focus restoration on dialog close (validated in Gate 1; see [docs/DESIGN_RATIONALE.md §2](docs/DESIGN_RATIONALE.md#2-ui-localization--accessibility)).

---

## 6. Offline OCR Pipeline (PaddleOCR via ONNX Runtime)

- **Engine & Models:** `flutter_onnxruntime` behind `OcrEngine`, relying on the plugin's native async `await session.run(inputs)` off the UI thread (never passing live `OrtSession`/`OrtValue` pointers across custom Dart isolates or calling `Isolate.kill` mid-FFI; Android release builds include ProGuard keep rule `-keep class ai.onnxruntime.** { *; }` in `app/android/app/proguard-rules.pro` at `T-25`). Start with **lightweight mobile ONNX models** (~15–25 MB total) committed in `app/assets/models/` and bundled inside Windows `.zip` and split Android `.apk` releases; validate accuracy in Human Gate 3 (`T-13`) and escalate to server ONNX models only if mobile accuracy is insufficient:
  - `det.onnx` — language-agnostic text-line detection
  - `rec_ar.onnx` + `dict_ar.txt` — Arabic recognition
  - `rec_en.onnx` + `dict_en.txt` — English recognition
- **Per-Line Recognition & BiDi Post-Processing:**
  1. Run `det.onnx` on the capped page bitmap (`150–200 DPI` / `<= 2048px`).
  2. Read each detected line crop with `rec_ar.onnx` first.
  3. If confidence falls below the Gate 3 threshold OR the output is predominantly Latin letters, re-read with `rec_en.onnx`; prefer `rec_en` on predominantly Latin lines or when `rec_en` achieves higher confidence.
  4. Apply **BiDi-aware visual-to-logical reordering** (converting visual LTR OCR output into logical RTL Arabic while preserving embedded LTR digits and Latin tokens like `12` or `PDF`, instead of reversing them to `21`/`FDP`) **only** on lines recognized by `rec_ar`, plus RTL row sorting on Arabic pages.
  5. Feed ordered `TextLine`s into the shared paragraph splitter (`T-06`).
- **Triggers, Override Precedence & Caching:**
  - **Empty-text pages:** Page-by-page OCR only in v1 (batch OCR deferred to v2). Show `"Run OCR on this page"` button by default; when `autoOcrEmptyPages` is enabled, trigger automatically on page entry after a brief `~300ms` debounce (prevents wasted OCR jobs while rapidly flipping pages). `autoOcrEmptyPages` **never triggers on pages that already have a PDF text layer** (`status: "hasText"`).
  - **Garbled text-layer override:** Secondary Reader menu action `"Re-run OCR on this page"` runs PaddleOCR on any page to replace broken scanner text layers.
  - **Precedence & Encrypted-PDF Caching:** Cached `ocr_pages` rows with `status = 'ocrSuccess'` take precedence over `PdfEngine.pageText` for Reader display, whole-PDF text search, and Cloud AI, with a `"Revert to PDF text"` action to remove the override. `ocrFailed` announces failure clearly without fabricating text or overwriting an existing PDF text layer. For **encrypted PDFs**, persist `ocr_pages` to SQLite **only** when `"Remember password"` is enabled (disclosed on the checkbox); otherwise keep OCR results in memory only for the current unlocked session so plaintext OCR does not bypass PDF password protection.
  - **Cancellation:** Expose Cancel button; use **cooperative per-stage / per-line cancellation** (checking the cancel token after bitmap render, after `det.onnx`, and before each line crop — never `Isolate.kill` mid-FFI) whenever the user cancels or navigates to another page, and discard any stale results.

---

## 7. Auth, Backend Proxy, Cloud AI & Zero-Billing Guardrails

### Authentication (`AuthClient` — Direct Google Sign-In)
- **3 Google OAuth Clients:**
  1. **Desktop Client** (Windows temporary in-app loopback `127.0.0.1` callback listener + PKCE; not a separate deployed server)
  2. **Android Client** (with both Debug and Release SHA-1 fingerprints)
  3. **Web Client** (passed as `serverClientId` to `google_sign_in` v7+ Credential Manager on Android so Google mints a backend-verifiable ID token whose `aud` matches `WEB_CLIENT_ID`)
- **Client Config:** Compile-time `--dart-define` for `API_BASE_URL` and non-secret OAuth client IDs. `API_BASE_URL` selects only the central backend host (empty/unset disables cloud features cleanly in Phases 1–4; release builds assert `https://` whenever non-empty; debug-only Android localhost cleartext is allowed strictly in debug builds for local backend testing in `T-18`)—AI provider mode (`mock`/`local`/`cloud`) is controlled exclusively on the backend.
- **Zero-Secret Windows Exchange:** Windows exchanges initial PKCE authorization codes (`POST /v1/auth/google/exchange` → `{ idToken, refreshToken, expiresIn }`) and silently refreshes expired ID tokens (`POST /v1/auth/google/refresh` → `{ idToken, expiresIn }`, reusing the stored refresh token) via the single central `backend/`, keeping `GOOGLE_DESKTOP_CLIENT_SECRET` strictly in backend env vars. Both endpoints enforce strict loopback `redirectUri` regex (`^http://127\.0\.0\.1:\d{1,5}(/.*)?$`) and **in-memory per-instance** IP rate limiting (never writing unauthenticated bot floods to Firestore).
- **Session Lifecycle:**
  - **Windows:** Store `{ idToken, refreshToken }` in `flutter_secure_storage`; silently refresh `idToken` via `/v1/auth/google/refresh` before 1-hour expiry; sign-out clears stored tokens.
  - **Android (`google_sign_in` v7+ / Credential Manager):** Initialize once via `GoogleSignIn.instance.initialize(serverClientId: WEB_CLIENT_ID)` and observe `authenticationEvents` (no client `refreshToken` is issued); refresh expired ~1-hour `idToken`s via `GoogleSignIn.instance.attemptLightweightAuthentication()` (falling back to interactive `authenticate()` on failure); sign-out calls `GoogleSignIn.instance.signOut()`.
  - **Both platforms:** Signing out clears local auth state while keeping saved conversations readable offline (continuing requires signing in again).
- **Backend Identity:** Verify `Authorization: Bearer <googleIdToken>` via isolated `google-auth` middleware checking `GOOGLE_ALLOWED_AUDIENCES = [DESKTOP_CLIENT_ID, WEB_CLIENT_ID]` and link accounts by `googleSub` (enabling non-breaking future migration to Firebase/Supabase).

### Backend Proxy (`backend/` — Single Central Python + FastAPI Server)
One central hosted **FastAPI** proxy on **Google Cloud Run** (deployed manually via a documented `gcloud run deploy` command/script with `--min-instances=0` and `--max-instances=2` plus a GCP Billing Budget Alert so hosting stays safely inside the free tier and paid cloud activation stays under explicit developer control; FastAPI chosen over Django/Flask for lightweight async I/O and Pydantic validation — see [docs/DESIGN_RATIONALE.md §4](docs/DESIGN_RATIONALE.md#4-central-backend-oauth--cloud-ai-guardrails)) serves all Windows and Android clients that opt into Cloud AI; offline/signed-out users never contact it. Persistence sits behind a Python repository interface (**SQLite** for local dev/`pytest`; **Firestore** in production using atomic transactions for quotas and the `$5.00`/UTC day spend cap, keeping hosting and Google OAuth in one Google Cloud project). The upstream adapter remains provider-agnostic (`AI_BASE_URL`, `AI_MODEL`, `AI_API_KEY`; exact production model selected right before `T-25`) and returns **non-streaming single JSON responses** for clean screen-reader live regions and atomic spend accounting.
- **Endpoints (`Request → Response`):**
  - `GET /health` → `200 OK`
  - `POST /v1/auth/google/exchange` `{ code, codeVerifier, redirectUri }` → `{ idToken, refreshToken, expiresIn }` *(Windows initial sign-in)*
  - `POST /v1/auth/google/refresh` `{ refreshToken }` → `{ idToken, expiresIn }` *(Windows silent ~1h token renewal)*
  - `POST /v1/study/text` `{ action: "summarize" | "explain" | "ask", uiLocale: "en" | "ar", pageText (<= 20,000 chars), question? (required & non-empty when action == "ask" or history is non-empty; <= 1,000 chars), history?: List<{ role: "user" | "assistant", content: String }> (<= 4,000 chars total) }` → `{ answer, remainingDailyQuota }` *(non-streaming JSON)*
  - `POST /v1/study/figure` `{ imageBase64 (decoded PNG/JPEG <= 2 MB, raw header magic-byte verified), detailMode: "concise" | "detailed", uiLocale: "en" | "ar", caption? (<= 500 chars), question? (required & non-empty when history is non-empty; <= 1,000 chars), history?: List<{ role: "user" | "assistant", content: String }> (<= 4,000 chars total) }` → `{ answer, remainingDailyQuota }` *(non-streaming JSON)*
  - `DELETE /v1/account` → `204 No Content` / `200 OK` *(deletes user profile, retains a salted-hash 24h UTC quota counter until `00:00 UTC`, and retains a `deletedAt` tombstone until `max(next 00:00 UTC, deletedAt + 1 hour)` so pre-deletion tokens with `iat <= deletedAt` always return `401`/`403` even across midnight UTC, while a brand-new sign-in with `iat > deletedAt` may create a fresh account that still inherits the remaining 24h quota until `00:00 UTC`)*
  - **Error envelope:** All non-2xx responses return `{ "error": { "code": "<machine_code>", "message": "<safe_summary>" } }` for reliable `CloudClient` error mapping.
- **Fail-Closed Zero-Billing Gate (`AI_PROVIDER_MODE` + `ALLOW_PAID_CLOUD_AI`):**
  - `AI_PROVIDER_MODE=mock`: deterministic in-process mock (CI/`pytest`, zero network, `$0.00`).
  - `AI_PROVIDER_MODE=local` *(default)*: loopback-only `AI_BASE_URL` (`127.0.0.1` / `localhost` / `[::1]`, e.g. Ollama / LM Studio); external URLs hard-rejected (`$0.00`).
  - `AI_PROVIDER_MODE=cloud` *(production opt-in only)*: requires `AI_PROVIDER_MODE=cloud`, `ALLOW_PAID_CLOUD_AI=true`, HTTPS `AI_BASE_URL`, non-empty `AI_MODEL` and `AI_API_KEY`, and `DAILY_SPEND_CAP_USD` (default `5.00`); fails closed otherwise.
- **Quotas, Spend Cap & Prompts:**
  - Configurable env defaults: `20` req/account/UTC day, `1,000` req/UTC day globally, **`$5.00` USD/UTC day** developer-paid global budget circuit-breaker (no user billing; active only in production `cloud` mode; verified pre-production via simulated token rates at `$0.00` real cost; char-based token fallback if `usage` omitted). Pre-check daily spend (`< DAILY_SPEND_CAP_USD`) and atomically reserve user/global request quota before calling the upstream provider; reconcile actual token cost atomically post-call, and **refund the user's request quota on upstream provider `5xx`/timeout** so backend errors do not consume daily quota.
  - `30s` provider timeout (prevents hung backend workers and returns timely accessible `timeout` errors with Retry); strictly grounded prompts (explicitly state uncertainty instead of guessing; always match the app UI language `uiLocale` for Summarize, Explain, and Describe Figure unless the user types a question in another language).
- **Zero-Content Privacy Logger:** Governs all backend logs (enforced by an automated CI privacy-leak test), recording **only** `timestamp`, `accountHash`, `action`, `status`, `tokenCount`, `estimatedCostUsd`, `latencyMs` — never document text, questions, captions, image bytes, or answers. Upstream AI calls are stateless (no server-side conversation storage); external provider transit is disclosed upfront via the client consent/preview dialogs.

### Client Cloud UX, Saved Conversations & Figure Description
- **Signed-Out Discoverability:** When `API_BASE_URL` is configured, keep Cloud Study buttons visible in `ReaderScreen`; tapping one while signed out shows a purely local accessible prompt (*"Sign in with Google to use Cloud Study Assistant"*) with a direct **"Sign in"** button (sending zero network requests while signed out) and returns to the same page after sign-in.
- **Consent:** Autofocused consent dialog once per session (action, char count, data-departure notice, optional `"Don't ask again"` toggle resettable in `SettingsScreen`, Send/Cancel). Figure flow always shows visual/accessible preview + Send/Cancel before sending an image.
- **Text Study (`CloudClient`):** Hard-block pages `> 20,000` chars with a clear accessible notice; non-streaming single JSON response returning `answer` + `remainingDailyQuota` (displayed subtly in the Cloud Study UI and announced via live region only when low, e.g. `<= 3` remaining, or on `429` quota reached) with typed error mapping (`answer | offline | timeout | unauthorized | quotaReached | serverError`); every assistant answer exposes an accessible **`"Copy answer"`** button (`Clipboard.setData`, announcing `"Copied to clipboard"`); failed requests preserve the user's typed question with a `Retry` button (and if the Google session expired/revoked on `unauthorized`, clear invalid local tokens, preserve the typed question, announce *"Your Google session expired. Please sign in again."*, and show an inline **"Sign in"** button right there).
- **Saved Conversations (`ConversationStore`):** Save the full Q&A history locally (`cloud_conversations` + `cloud_messages`) containing questions & answers only (never duplicating page text or image bytes, avoiding DB bloat and preventing encrypted-PDF leakage) with **unlimited local retention** sorted newest-first by `updated_at` (no silent auto-eviction). The Saved Conversations view inside a PDF shows **all saved conversations for the current PDF** by default (labeled with kind + page number, with Open/Continue, Jump to page, and Delete) plus a quick **`"This page only"`** filter toggle. Text threads (`summarize`/`explain`/`ask`) and figure threads (`figure`) remain separate conversations (see [docs/DESIGN_RATIONALE.md §5](docs/DESIGN_RATIONALE.md#5-saved-conversations--context-windows)). Readable offline anytime; continuing requires signing in and unlocking the PDF (prompting for password if encrypted & not remembered), re-derives page text (`ocr_pages` or PDF text) or figure crop (`figure_source`), and sends a network sliding window of the most recent complete user+assistant turns fitting `<= 4,000` chars alongside the freshly re-derived page/figure. Wiped only by delete-one, clear-for-PDF, clear-all, item deletion, or account deletion.
- **Figure Selection & Cropping:** List embedded images (`PdfPage.loadImages()`) + accessible preset-quadrant fallback (`Full Page`, `Top/Bottom Half`, `Quadrants`) by default, with an optional collapsed **`"Adjust crop"`** section (`Top`/`Bottom`/`Left`/`Right` `±10%` accessible stepper buttons so blind users never have to tab through crop controls), resize/JPEG compression (`<= 2 MB`), optional caption, concise/detailed modes + follow-up (with `"Copy answer"` on every assistant response and subtle `remainingDailyQuota` display), guaranteed temp crop file deletion on completion/cancel, and restoration of prior reading position on exit.

---

## 8. Test Fixtures, CI & Release Packaging

- **Synthetic Fixtures (`T-02`):** `app/tool/fixtures/generate_fixtures.py` (Python, Playwright headless Chromium using bundled `Noto Sans Arabic` for accurate Arabic ligature/*tashkil* shaping, `pikepdf`, `img2pdf`) regenerates `app/test/fixtures/` (English, Arabic with *tashkil*, mixed RTL/LTR, scanned Arabic & English, embedded/vector figure, encrypted, corrupt, 300-page PDF + expected-text `.txt` files). Generated fixtures are committed so CI stays fast and deterministic and never executes the generator; supplemented by real-world PDFs at manual gates.
- **CI (`.github/workflows/ci.yml`):** `verify` (`pub get --enforce-lockfile`, `dart format`, `flutter analyze --fatal-infos`, `flutter test` with `xvfb-run` on Linux if needed for PDFium), `build-android`, `build-windows`, artifact uploads (`T-11`), and `backend/` `pytest` (`T-17`).
- **Release Packaging (`T-25`):** Self-contained portable Windows `.zip` (including PDFium & PaddleOCR/ONNX assets) and signed split Android APKs (`--split-per-abi`: `arm64-v8a` clearly labeled as recommended for most Android phones + `armeabi-v7a`, keystore via CI secrets) published on GitHub Releases, verified by an automated binary secret scan (unpacking and scanning the built `.zip` and every release `.apk` for leaked keys) and backend privacy log audit (`AC-23`; see [docs/DESIGN_RATIONALE.md §6](docs/DESIGN_RATIONALE.md#6-test-fixtures--release-security)).
