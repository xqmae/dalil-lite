# Design Rationale & Glossary

Companion reference to [SPEC.md](../SPEC.md) and [PLAN.md](../PLAN.md) explaining **why** key architecture decisions were made and defining technical terms used across the project.

---

## 1. Local Storage & SQLite

### Hybrid Local Storage (`settings.json` + SQLite + `pdfs/`)
Each storage layer matches the shape of its data:
- **`settings.json`:** Stores 7 small, flat app preferences (`localeCode`, `themeMode`, `highContrast`, `fontSizePt`, `autoOcrEmptyPages`, `skipCloudConsent`, `hasCompletedOnboarding`). Reading a tiny JSON file at startup before the first frame is fast and simple (no DB open or migrations needed just to select theme/locale or check first-run onboarding), human-readable, and safely falls back to defaults if missing or corrupt without touching the library database. Atomic writes (`*.tmp` → flush → rename) prevent half-written files on crashes.
- **SQLite (`dalil_lite.db`):** Stores relational, growing, multi-row data (`library_items`, `reading_positions`, `bookmarks`, `ocr_pages`, `cloud_conversations`, `cloud_messages`) where foreign keys, `ON DELETE CASCADE`, `CHECK`/`UNIQUE` constraints, indexed lookups/sorting, and transactions are needed without loading all OCR caches or chat histories into RAM.
- **Filesystem (`pdfs/<sha256>.pdf`):** Keeps large binary PDFs outside SQLite BLOBs so PDFium can stream/read them directly without bloating the database. On Windows, `<app_private_dir>` resolves via `path_provider.getApplicationSupportDirectory()` (`%APPDATA%\...`) rather than next to the `.exe`, so user data survives extracting updated portable `.zip` releases and works in read-only folders.

### SHA-256 Document Identity (`id`)
See also [SPEC.md §4](../SPEC.md#4-local-storage-sqlite-schema--import-pipeline).
- **Content-based deduplication:** Hashing file bytes produces a deterministic 64-character lowercase hex ID. Importing the same PDF twice (even from different folders or under different filenames) resolves to the existing `LibraryItem` instead of duplicating storage or splitting bookmarks/OCR caches.
- **Safe, collision-free paths:** Pure ASCII hex avoids OS path issues (Unicode/Arabic filename quirks, illegal path characters, or two distinct PDFs sharing the filename `lecture1.pdf`).
- **Future sync compatibility:** If optional cross-device sync is ever added in a future version, devices derive the identical `id` for the same PDF without central ID coordination.
- **Limitations & large files:** Modifying even one byte of a PDF changes its SHA-256 hash, so a re-saved/edited PDF is treated as a distinct library item; hashing and copying very large PDFs (e.g., 300+ pages) runs off the UI thread with accessible progress feedback if needed.

### `PRAGMA foreign_keys = ON;` and `PRAGMA journal_mode = WAL;` on Every Open
See also [RISK_LOG.md](../RISK_LOG.md) (`R6`).
- **`PRAGMA foreign_keys = ON;`:** SQLite disables foreign-key enforcement **by default on every new connection** for backward compatibility. Executing this pragma on every open guarantees `ON DELETE CASCADE` actually runs when a `library_items` row is deleted, preventing orphaned bookmarks, OCR pages, or conversations.
- **`PRAGMA journal_mode = WAL;`:** Enables **Write-Ahead Logging** instead of the default rollback journal, allowing concurrent reads during writes (e.g., reading the library while OCR caches a page or reading position saves), faster commits, and stronger crash resilience.

### `onUpgrade` Hook Scaffold
SQLite opens with a schema `version` (`version: 1`) and accepts `onCreate` (for fresh installs) plus `onUpgrade(db, oldVersion, newVersion)` (for migrating existing users when a future release bumps `version` to `2+`). Creating an `onUpgrade` scaffold in v1 puts a clean, version-guarded migration entry point in place before any schema changes are needed.

### `id` vs. `file_name` vs. `display_name`
See also [SPEC.md §4](../SPEC.md#4-local-storage-sqlite-schema--import-pipeline).
- **`id`:** Immutable SHA-256 primary key and disk filename (`pdfs/<id>.pdf`). Never changes.
- **`file_name`:** Original imported filename (e.g., `ch03_final.pdf`), preserved as provenance metadata.
- **`display_name`:** User-facing, **editable** title shown in `LibraryScreen` (defaults to `file_name` without extension). Separating it lets users rename a document to `"Biology Chapter 3"` without renaming disk files or losing original filename metadata.

### `updated_at` Columns (`reading_positions`, `ocr_pages`, `cloud_conversations`)
- **Recency & UX:** Orders conversations by most recent activity and records when OCR cache entries or positions were last saved.
- **Diagnostics & cache lifecycle:** Helps troubleshoot when OCR results or reading positions were last updated.
- **Sync readiness:** Provides timestamps for last-write-wins conflict resolution if optional sync is ever added.

### Reading Position: `1s` Debounce + Immediate Pause/Exit Flush
See also [SPEC.md §4](../SPEC.md#4-local-storage-sqlite-schema--import-pipeline).
- Rapid page flipping (e.g., page 1 → 2 → 3 → 4) uses a **1-second debounce** so SQLite isn't hit on every button press. Jumping to a bookmark updates `reading_positions` like any other navigation so reopening resumes on the last viewed page.
- However, if the user navigates to page 5 and closes or backgrounds the app *within that 1 second*, the pending debounced write would be lost.
- Hooking into Android pause/background (Android can terminate backgrounded apps anytime) and Windows `WidgetsBindingObserver.didRequestAppExit()` cancels the debounce timer and performs an **immediate unthrottled flush** so the current page is never lost on quick exit.

---

## 2. UI, Localization & Accessibility

### `l10n` (Localization)
Standard shorthand for **localization** (`l` + 10 letters + `n`, analogous to `i18n` for internationalization). In Dalil Lite (`app/lib/core/l10n/`), `flutter_localizations` + `intl` ARB files (`app_en.arb`, `app_ar.arb`) provide English (`en`, LTR) and Arabic (`ar`, RTL) UI strings and layout mirroring.

### Empty-State Message
Accessible placeholder text shown when a view has no items yet (e.g., `LibraryScreen` before importing any PDF). Prevents screen-reader users from hearing silence on a blank screen and wondering whether the app is still loading or broken.

### Lazy `ListView.builder`
A Flutter scrollable list that instantiates and lays out paragraph widgets **on demand** (only for paragraphs currently visible plus a small cache buffer), rather than creating widgets for the entire page upfront. This keeps memory low, navigation responsive, and avoids bloating the Windows UIA / Android TalkBack accessibility tree.

### Bookmarks Add Dialog
A modal dialog triggered when bookmarking the current page that lets the user enter (or accept a default) custom `label` (e.g., `"Exam formulas"`) with explicit Save/Cancel controls and predictable focus restoration on close. Because each bookmark has its own `id`, multiple named bookmarks are allowed on the same page.

### Avoiding `Semantics.hint` on Windows & Single-Announcement Live Regions
See also [RISK_LOG.md](../RISK_LOG.md) (`R1`).
- **Why avoid `Semantics.hint` on Windows:** Flutter's Windows UI Automation (UIA) bridge drops `Semantics.hint`, so NVDA never speaks text placed there. Essential context must go into explicit accessible `label`s and roles instead.
- **Single-announcement live regions & page-turn focus:** A live region (`Semantics(liveRegion: true)`) automatically announces async state transitions (e.g., `"Running OCR…"`, `"OCR complete"`, `"Page 5 of 40"`). Naive Flutter rebuilds can re-trigger the same live region multiple times ("double announcements"); a single-announcement pattern ensures each state transition is spoken **exactly once**. On `Next`/`Previous`, focus stays on the button so blind users can flip several pages smoothly while the live region announces the new page number; on `Go to page`, focus moves directly to the page header/first paragraph.
- **Accessible figure cropping (`T-24`):** Totally blind users select from Embedded Images or presets (`Full Page`, `Top/Bottom Half`, `Quadrants`), while low-vision users can expand an optional collapsed **`"Adjust crop"`** section (`Top`/`Bottom`/`Left`/`Right` `±10%` stepper buttons)—keeping tab order uncluttered for blind users while remaining 100% keyboard/screen-reader operable.
- **Arabic-normalized Text Search (`T-10`/`T-14`):** Both **Find on current page** and cancellable **Search whole PDF** (native PDF text + cached `ocr_pages`) strip Arabic *tashkil* (diacritics), normalize Alef forms (`أ/إ/آ → ا`), and match English case-insensitively during search matching—so typing unvocalized Arabic still matches vocalized textbook text (`الْحَمْدُ`)—while leaving displayed Reader text completely untouched with full *tashkil*. Whole-PDF search explicitly announces how many un-OCR'd scanned pages were skipped so blind users aren't misled into thinking a term isn't in the book, and `LibraryScreen` reuses the same matcher for its `"Search library"` title filter.
- **Faithful PDF extraction (`T-06`):** Trusts PDFium reading order and line-gap splitting without heuristic header/footer deletion so real headings, dates, or short lines are never accidentally stripped.

---

## 3. Offline OCR & BiDi

### `"Auto-OCR empty pages"` Toggle (`autoOcrEmptyPages`)
- **Off (default):** Opening a scanned page with no text layer displays `"This page has no text."` and a `"Run OCR on this page"` button so the user opts in before spending CPU/battery.
- **On:** Entering an empty-text page (`status: "noText"`) waits `~300ms` (so rapid page flipping doesn't spawn wasted jobs), then starts offline PaddleOCR in the background (unless a cached `ocr_pages` row already exists), announces progress/completion, caches the result, and **immediately cancels** any in-flight OCR if the user navigates away. Page-by-page OCR keeps v1 RAM/battery safe (batch OCR deferred to v2).
- **When a PDF text layer already exists (`status: "hasText"`):** Auto-OCR **does not run**—the native PDF text layer displays immediately. If a scanned PDF has a *garbled/corrupted* embedded text layer, the user can manually trigger **`"Re-run OCR on this page"`** from the secondary Reader menu; a cached `ocrSuccess` result then overrides the broken layer, and `"Revert to PDF text"` restores the original text layer.

### PaddleOCR Model Tier & Encrypted-PDF OCR Caching
- **Mobile-first ONNX models (`T-13`):** Bundling lightweight mobile ONNX models (~15–25 MB total) keeps APK size small and CPU/RAM usage safe on 4 GB Windows laptops and Android 10 devices; Human Gate 3 (`T-13`) validates accuracy and escalates to larger server ONNX models only if mobile accuracy is insufficient.
- **Encrypted-PDF privacy boundary (`T-09`/`T-14`):** Because `dalil_lite.db` is unencrypted, persisting OCR text or metadata for a password-protected PDF whose password was not remembered would leak decrypted information to disk. Dalil Lite therefore persists `ocr_pages` and backfills `library_items.page_count` for encrypted PDFs **only** when the user explicitly opts into `"Remember password"` (disclosed directly on the checkbox); otherwise encrypted-PDF OCR stays in memory for the current unlocked session only and `page_count` remains `NULL`. Revoking via **`"Forget saved password"`** in the Reader menu removes the stored password, resets `page_count` to `NULL`, and immediately deletes its cached `ocr_pages` rows.

### BiDi-Aware Visual-to-Logical Reordering
See also [RISK_LOG.md](../RISK_LOG.md) (`R3`).
OCR models scan cropped line images left-to-right (visual order). For Arabic (RTL), raw `rec_ar` output arrives in visual LTR order—the reverse of Unicode logical reading order. Naively reversing the whole string breaks embedded LTR tokens (turning `12` into `21` and `PDF` into `FDP`). **BiDi-aware visual-to-logical reordering** reverses the RTL Arabic base direction into logical order while preserving embedded LTR runs (digits and Latin words) so screen readers read `"الصفحة 12 من ملف PDF"` accurately.

---

## 4. Central Backend, OAuth & Cloud AI Guardrails

See also [SPEC.md §7](../SPEC.md#7-auth-backend-proxy-cloud-ai--zero-billing-guardrails).

### Single Central FastAPI Backend (Why FastAPI, Not Django or Flask)
- **One central server (Google Cloud Run + Firestore):** In production, there is **one central hosted backend** (`backend/` at `API_BASE_URL`) running on **Google Cloud Run** (deployed manually via a documented `gcloud run deploy` command/script with `--min-instances=0` for `$0` idle, `--max-instances=2` so a traffic flood cannot push compute past the free tier, and a GCP Billing Budget Alert) with **Firestore** (atomic transactions for quotas & spend cap, fast ~1–2s cold starts, generous free tier, and same Google Cloud project as OAuth in `T-16`), while local dev/`pytest` uses SQLite behind the same Python repository interface. Users who stay signed out or offline never contact it. Centralizing the proxy keeps `AI_API_KEY` and `GOOGLE_DESKTOP_CLIENT_SECRET` off user devices and allows enforcing per-account (`20`/day), global (`1,000`/day), and global spend (`$5.00`/UTC day) limits.
- **Provider-agnostic & non-streaming responses:** The OpenAI-compatible adapter (`AI_BASE_URL` + `AI_MODEL` + `AI_API_KEY`) stays provider-agnostic so the exact production model can be selected right before `T-25`. Study endpoints return **non-streaming single JSON responses** so NVDA/TalkBack announce loading once and then read the complete answer cleanly without speech interruptions, while Firestore records exact token usage atomically. Prompts match the app UI language (`uiLocale: "en" | "ar"`) for Summarize, Explain, and Describe Figure unless the user types a question in another language.
- **Why FastAPI (not Django or Flask):** Django's ORM/admin/template stack is unnecessary overhead for a lean 6-endpoint JSON proxy. Compared to Flask, FastAPI provides native `async`/`await` (ideal for waiting on outbound Google OAuth and LLM calls up to `30s` without blocking workers), built-in **Pydantic** validation, and clean dependency injection for auth middleware and repository interfaces.

### Why Three Google OAuth Clients (Including the Web Client)
See also [SPEC.md §7](../SPEC.md#7-auth-backend-proxy-cloud-ai--zero-billing-guardrails).
1. **Desktop Client:** Required by Google for Windows native loopback (`127.0.0.1`) + PKCE browser sign-in.
2. **Android Client:** Ties the Android app's package name (`com.dalil.dalil_lite`) and Debug/Release SHA-1 signing certificates to Google Sign-In.
3. **Web Client (`serverClientId`):** On Android, `google_sign_in` v7+ (Credential Manager) cannot mint a backend-verifiable Google ID token using only an Android Client ID—it requires a Web Client ID passed as `serverClientId`, which becomes the token's `aud` (audience) claim verified by `backend/`.

### `--dart-define API_BASE_URL` vs. Backend `AI_PROVIDER_MODE`
- **`API_BASE_URL` (client compile-time flag):** Only tells the Flutter client *where the backend lives* (or disables Cloud AI UI cleanly when unset/empty).
- **`AI_PROVIDER_MODE` + `ALLOW_PAID_CLOUD_AI` (backend env vars):** Exclusively control whether the backend responds via `mock` (zero network), `local` (loopback-only Ollama/LM Studio, default), or paid `cloud` (explicit production opt-in). A client can never trigger paid billing.

### Zero-Secret Windows Exchange (`/v1/auth/google/exchange` & `/refresh`)
A Windows `.exe` is a public client—any secret embedded inside it can be extracted (`AC-23`). Because Google's Desktop OAuth token endpoint expects `GOOGLE_DESKTOP_CLIENT_SECRET`, Windows routes code exchange and refresh through the central FastAPI backend:
- **Temporary in-app loopback listener (not a second server):** During sign-in only, the Windows Flutter app opens a short-lived Dart `HttpServer` socket on `127.0.0.1:<random_port>` (RFC 8252—same pattern as VS Code and GitHub CLI) to receive Google's browser redirect (`?code=...`), then immediately closes the port.
- **`POST /v1/auth/google/exchange` → `{ idToken, refreshToken, expiresIn }`:** Runs once after browser login. Windows sends `{ code, codeVerifier, redirectUri }` to the backend; the backend validates `redirectUri` against `^http://127\.0\.0\.1:\d{1,5}(/.*)?$`, attaches `GOOGLE_DESKTOP_CLIENT_SECRET`, exchanges the code with Google, and returns the ~1-hour `idToken`, long-lived `refreshToken` (saved in Windows Credential Manager via `flutter_secure_storage`), and `expiresIn` (seconds).
- **`POST /v1/auth/google/refresh` → `{ idToken, expiresIn }`:** Runs silently in the background before the ~1-hour `idToken` expires. Windows sends its stored `refreshToken`; the backend attaches `GOOGLE_DESKTOP_CLIENT_SECRET` and returns a fresh `{ idToken, expiresIn }` while Google reuses the existing long-lived refresh token.
- Both unauthenticated endpoints enforce the strict loopback `redirectUri` regex and **in-memory per-instance** IP rate limiting to prevent open-proxy abuse without burning Firestore writes on unauthenticated bot floods.

### Isolated `google-auth` Middleware, `GOOGLE_ALLOWED_AUDIENCES`, and `googleSub`
- **Isolated middleware:** Keeps JWT verification out of route handlers so auth can later migrate to Firebase/Supabase without rewriting study endpoints.
- **`GOOGLE_ALLOWED_AUDIENCES = [DESKTOP_CLIENT_ID, WEB_CLIENT_ID]`:** Verifies signature, issuer, expiry, *and* that the JWT `aud` matches either Windows (Desktop Client) or Android (`serverClientId` Web Client)—blocking "confused deputy" attacks using valid Google tokens issued for unrelated apps.
- **`googleSub` & `DELETE /v1/account` (`deletedAt` vs. `iat`):** `sub` is Google's permanent, immutable user ID (unlike email addresses, which can change), used as the stable account key. On `DELETE /v1/account`, the backend deletes the profile, keeps a salted-hash 24h UTC quota counter until `00:00 UTC`, and retains a `deletedAt` tombstone until `max(next 00:00 UTC, deletedAt + 1 hour)` so pre-deletion tokens (`iat <= deletedAt`) always return `401`/`403` even across midnight UTC, while a brand-new sign-in (`iat > deletedAt`) may create a fresh account that still inherits the remaining 24h quota until `00:00 UTC` (preventing delete-and-recreate quota bypass).

### Payload Caps, Figure `<= 2 MB`, and Magic-Byte Verification
- **Text limits (`20,000` `pageText`, `1,000` `question`, `4,000` `history` chars):** Bound worst-case token cost per request (accounting for Arabic's higher token-to-char ratio) under the `$5/day` cap while comfortably fitting dense textbook pages (~2,000–5,000 chars typical), thorough questions, and recent follow-up turns.
- **Figure `<= 2 MB`:** If a selected image or crop exceeds 2 MB, the **client automatically resizes and JPEG-compresses it** to `<= 2 MB` before upload; the backend enforces `<= 2 MB` post-Base64 decoding as a hard guardrail. A 2048px JPEG diagram is typically 150–600 KB and fully sharp for vision models (which downsample large images anyway), so 2 MB is ample without wasting mobile bandwidth or risking timeouts.
- **Magic-byte verification:** Instead of trusting spoofable filenames or MIME headers, the backend inspects the raw leading bytes of the decoded image (`89 50 4E 47 0D 0A 1A 0A` for PNG; `FF D8 FF` for JPEG) before forwarding to the AI provider.

### Developer-Paid `$5.00`/UTC Day Cap & `30s` Provider Timeout
- **`$5.00`/UTC day spend cutoff & `remainingDailyQuota`:** Dalil Lite has no user billing—the developer owns `AI_API_KEY` and pays the upstream provider. This atomic global cap acts as a **developer budget circuit-breaker** (verified pre-production at `$0.00` real cost using simulated token rates). Study endpoints also return `remainingDailyQuota` so the UI can display remaining daily requests subtly and announce via live region only when low (`<= 3` remaining) or on `429`.
- **`30s` provider timeout:** Prevents stalled upstream LLM calls from hanging backend workers indefinitely and ensures screen-reader users receive a timely, accessible `timeout` error with their typed question preserved and a `Retry` button.

### Zero-Content Privacy Logger & External AI Provider Boundary
- **Our backend logs** (enforced by an automated CI privacy-leak test) record **only 7 operational fields**—never document text, questions, captions, image bytes, or answers:
  1. `timestamp` — UTC request time (auditing/debugging).
  2. `accountHash` — One-way hash of account identity (correlates quotas/abuse without logging PII like email or raw `googleSub`).
  3. `action` — Endpoint operation (`summarize`, `explain`, `ask`, `figure`).
  4. `status` — Outcome / HTTP status (`200`, `429`, `timeout`, etc.).
  5. `tokenCount` — Input + output tokens consumed.
  6. `estimatedCostUsd` — Estimated USD cost for tracking against the `$5/day` cap.
  7. `latencyMs` — End-to-end duration in milliseconds.
- **External AI provider boundary:** In production `cloud` mode, requests are sent via stateless chat-completion calls (no persistent server-side threads), so our backend saves zero content. The external AI provider still processes the prompt/image in transit (and may apply its own standard API abuse-monitoring retention policy), which is why Dalil Lite requires an explicit **data-departure consent dialog** for text and a **figure preview + Send/Cancel** before sending any image.

---

## 5. Saved Conversations & Context Windows

### Local Conversation Storage (and Future Sync)
Saving conversations locally in SQLite (`cloud_conversations` + `cloud_messages`) keeps our backend zero-content (privacy + zero cloud DB cost), makes past summaries/explanations/figure descriptions readable offline even after signing out, and lets PDF deletion cascade cleanly. Cross-device sync is an **explicit non-goal** in v1; if optional sync is ever added later, synced items would naturally require remote storage (ideally opt-in and end-to-end encrypted).

### `kind` on `cloud_conversations` (Separate Text vs. Figure Threads)
`kind` (`'summarize' | 'explain' | 'ask' | 'figure'`) lives on `cloud_conversations` rather than `cloud_messages` because it defines the workflow and endpoint of the whole thread:
- **Text conversations (`summarize`, `explain`, `ask`):** Route to `/v1/study/text` with `pageText` + follow-ups. Within one text thread, the user can ask any follow-up (e.g., summarize first, then explain a specific concept on the page).
- **Figure conversations (`figure`):** Anchored to one `figure_source` + `detail_mode` (`'concise'` for quick screen-reader overviews vs. `'detailed'` for full breakdowns) and route to `/v1/study/figure`.
- Keeping text and figure threads separate ensures images are never silently bundled into text chats without explicit preview/consent, avoids paying vision-model token costs on text-only follow-ups, and keeps the Saved Conversations list clear.

### `figure_source` vs. `item_id`
`item_id` (+ `page_index`) identifies **which PDF and which page**; `figure_source` identifies **which specific embedded image or normalized crop rectangle on that page** (`{"embeddedImageIndex": 2}` or `{"crop": {"left":0, "top":0.5, "right":1, "bottom":1}}`). Because raw image bytes are not stored in SQLite, `figure_source` lets the app deterministically re-extract or re-crop the same figure locally when continuing a saved figure conversation.

### `seq` vs. `created_at` in `cloud_messages`
- **`seq`:** Monotonic per-conversation integer (`1, 2, 3, ...`, `UNIQUE (conversation_id, seq)`) guaranteeing exact, tie-free turn order even if two writes happen within the same millisecond or the device clock jumps.
- **`created_at`:** ISO-8601 UTC wall-clock timestamp for displaying dates/times in the UI and diagnostics.

### Why No Page Text/Image Bytes in `cloud_messages` & Why a `4,000`-Char Sliding Window
- **No duplicated page text or image bytes:** Reopening a saved conversation displays the saved Q&A text (not an embedded image copy). Avoiding copies keeps `dalil_lite.db` small and—critically—prevents **leaking decrypted text or images from password-protected PDFs** into an unencrypted SQLite table. Continuing a saved conversation requires unlocking the PDF (prompting for password if needed) and re-derives `pageText` (`ocr_pages` or PDF text) or the figure crop (`figure_source`) locally.
- **Unlimited local retention vs. `4,000`-char network sliding window:** Every message turn is saved locally in `cloud_messages` with **unlimited retention** (shown across the whole PDF by default, sorted newest-first by `updated_at` with a quick `"This page only"` filter toggle and Jump-to-page action, and zero silent auto-eviction so students never lose saved study notes before exams; removed only via explicit delete/clear actions or PDF/account deletion). Only the follow-up **network payload** trims history to the most recent complete `user + assistant` turns fitting `<= 4,000` chars—because the full current page (`<= 20,000` chars) or re-cropped figure is always re-sent fresh, keeping latency under `30s` and token cost bounded under the `$5/day` cap.

---

## 6. Test Fixtures & Release Security

### Playwright Headless Chromium & Why CI Never Executes the Generator
- **Playwright headless Chromium:** `app/tool/fixtures/generate_fixtures.py` renders HTML/CSS (using the bundled `Noto Sans Arabic` font) in an invisible Chromium browser and prints to PDF—producing accurately shaped Arabic ligatures, *tashkil* (diacritics), and mixed RTL/LTR PDFs that simpler Python PDF libraries often mis-shape.
- **Why CI never executes the generator:** Downloading a ~300 MB Chromium binary and regenerating PDFs on every CI run would be slow, flaky, and could drift across Chromium updates. Developers run the generator locally only when fixtures change and commit the deterministic PDFs and expected-text `.txt` files in `app/test/fixtures/`.

### Binary Secret Scan (`AC-23`) & Split Android APKs (`T-25`)
- **Split Android APKs (`--split-per-abi`):** Because Dalil Lite bundles two large native C++ libraries (PDFium + ONNX Runtime), splitting releases into `arm64-v8a` (clearly labeled as recommended for most Android 10+ phones) and `armeabi-v7a` cuts APK download size roughly in half compared to a single universal fat APK.
- **Binary Secret Scan (`AC-23`):** An automated release verification check that unpacks the compiled Windows `.zip` (`.exe`, `.dll`, `app.so`, assets) and every release Android `.apk` (`classes.dex`, `libapp.so`, resources) and scans their raw bytes/strings to prove zero secrets (`AI_API_KEY`, `GOOGLE_DESKTOP_CLIENT_SECRET`, or secret key prefixes) leaked into what users download—catching build-time leaks (e.g., accidental `--dart-define` or bundled `.env`) that source-only scans miss.
