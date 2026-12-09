# AGENTS.md — Dalil Lite Coding Agent Guide

Operational rules, verification commands, package allowlist, and non-negotiable guardrails for coding agents working in this repository.

---

## 1. Document Map (Single Sources of Truth)

| File | Role |
| :--- | :--- |
| [AGENTS.md](AGENTS.md) | **How to work here** — commands, agent protocol, package allowlist, hard guardrails. |
| [SPEC.md](SPEC.md) | **What to build** — product requirements, architecture, SQLite schema, OCR pipeline, API contracts, security & accessibility spec. |
| [PLAN.md](PLAN.md) | **In what order** — sequential execution checklist (`T-01`–`T-26`) and acceptance checks (`AC-01`–`AC-24`). |
| [RISK_LOG.md](RISK_LOG.md) | Technical risks, mitigations, and privacy rules. |
| [docs/DESIGN_RATIONALE.md](docs/DESIGN_RATIONALE.md) | **Why** — design rationales and glossary for storage, UI/a11y, OCR, OAuth/backend, and release security. |
| `docs/decisions/` | Human Gate verdicts (`gate1_nvda.md`, `gate2_arabic.md`, `gate3_ocr.md`, `gate4_auth.md`). |

---

## 2. Environment & Mandatory Verification Commands

- **Pinned SDK:** Flutter `3.50.0` (stable) / Dart `^3.14.0` via root `.fvmrc` and `app/pubspec.yaml`.
- **Supported Targets:** Windows 10/11 (64-bit) & Android 10+ (`minSdk = 29`) only. Never re-add `ios/`, `linux/`, `macos/`, or `web/`.
- **Platform Prerequisites:** Windows Developer Mode + Visual Studio C++ desktop toolchain (CMake + MSVC + **C++ ATL** for `flutter_secure_storage`); Android SDK (API 29+) + Java 17 (Temurin).
- **Local Git Hooks (once per clone):** `git config core.hooksPath .githooks` (enables fast staged `pre-commit` guardrails and path-aware `pre-push` verification; CI remains the authoritative gate).
- **Flutter client root:** `app/` (run all `fvm flutter` / `fvm dart` commands inside `app/`).
- **Backend root (Phase 5+):** `backend/` (Python + FastAPI).

Before marking any task complete, keep `main` green by running:

```bash
# Inside app/
fvm flutter pub get --enforce-lockfile
fvm dart format --output=none --set-exit-if-changed .
fvm flutter analyze --fatal-infos
fvm flutter test
```

Once `backend/` exists (Phase 5+):

```bash
# Inside backend/
pytest
```

- Always commit updated `app/pubspec.lock` whenever `app/pubspec.yaml` changes (CI enforces `--enforce-lockfile`).
- Respect `app/analysis_options.yaml` lints (`avoid_print`, `prefer_const_constructors`, `--fatal-infos`). Use `debugPrint` instead of `print`.
- Flutter `3.50` uses decoupled Material: import `package:material_ui/material_ui.dart`.

---

## 3. Agent Operating Protocol

1. **State Tracking:** Update `- [ ]` to `- [x]` in [PLAN.md](PLAN.md) **only after** the task's **Done when** condition and all automated checks pass.
2. **Human Gates (`[HUMAN GATE]`):** Pause and prompt the user for manual verification / written verdict before proceeding past any `[HUMAN GATE]` task (NVDA/TalkBack checks, Arabic extraction/OCR accuracy, Google Cloud Console OAuth setup, release checks).
3. **Scheduled Decisions (`[DECISION]`):** Pause and get explicit user approval before implementing any task tagged `[DECISION]` (none currently open — `T-18` Google Cloud Run + Firestore and `T-21` unlimited local conversation retention are specified in [SPEC.md §7](SPEC.md#7-auth-backend-proxy-cloud-ai--zero-billing-guardrails)).
4. **No Scope Creep:** Do not add custom keyboard shortcuts, custom touch gestures, cloud sync, Google ML Kit, or unapproved packages.
5. **Branching Workflow:** Work on one clean branch per task (e.g., `feat/t01-platform-baseline`) so CI checks each PR before merging into `main`.
6. **Local Git Hooks Auto-Setup:** Before your first commit on a clone, check `git config --get core.hooksPath`; if not `.githooks`, run `git config core.hooksPath .githooks` so teammates who skipped setup still get `.githooks/` protection.

---

## 4. Approved Package Allowlist (`app/pubspec.yaml`)

Add each package **only in the phase it is needed**. Never add dependencies outside this table without explicit user approval.

| Phase | Packages |
| :--- | :--- |
| **Baseline** | `material_ui` (runtime), `flutter_lints` (dev only) |
| **Phase 1–2** | `pdfrx` (`^3.2.0`), `crypto`, `path_provider`, `sqflite_common_ffi`, `sqlite3_flutter_libs` |
| **Phase 3** | `flutter_localizations` (SDK), `intl`, `file_picker`, `flutter_secure_storage` |
| **Phase 4** | `flutter_onnxruntime` |
| **Phase 5–6** | `http`, `google_sign_in` (`v7+`), `url_launcher`, `image` |

State management & routing use Flutter built-ins only (`ChangeNotifier` / `ValueNotifier` + `Navigator` + constructor DI).

---

## 5. Non-Negotiable Engineering Guardrails

### Zero Pre-Production Cloud Billing
- `backend/` must fail closed by default: `AI_PROVIDER_MODE=local` and `ALLOW_PAID_CLOUD_AI=false`.
- `mock` mode makes zero network calls; `local` mode permits **loopback-only** `AI_BASE_URL` (`127.0.0.1` / `localhost` / `[::1]`) and hard-rejects external URLs.
- Paid `cloud` mode activates **only** when the developer explicitly configures `AI_PROVIDER_MODE=cloud`, `ALLOW_PAID_CLOUD_AI=true`, HTTPS `AI_BASE_URL`, non-empty `AI_MODEL` and `AI_API_KEY`, and `DAILY_SPEND_CAP_USD` (default `5.00`) in production (`T-25`).
- All pre-production tests (including the `$5.00` spend cutoff test) must run at **`$0.00` real cost** using `mock`/`local` providers and simulated token rates.

### Security & Privacy
- **Zero secrets in client binaries (`AC-23`):** Never embed AI provider API keys or `GOOGLE_DESKTOP_CLIENT_SECRET` in Windows or Android builds. Route Windows OAuth code exchange and refresh through `backend/` (`/v1/auth/google/exchange`, `/v1/auth/google/refresh`).
- **HTTPS enforcement:** Client receives `API_BASE_URL` and non-secret OAuth client IDs via compile-time `--dart-define`. Unset/empty `API_BASE_URL` disables cloud features cleanly; release builds assert `https://` whenever non-empty.
- **Zero-content backend logging:** Backend may log **only** `timestamp`, `accountHash`, `action`, `status`, `tokenCount`, `estimatedCostUsd`, `latencyMs`. Never log document text, questions, captions, image bytes, or answers.
- **Local privacy:** Keep `android:allowBackup="false"` in `app/android/app/src/main/AndroidManifest.xml` so local PDFs and SQLite databases are never uploaded to Google Drive. For encrypted PDFs, persist `ocr_pages` to SQLite or backfill `library_items.page_count` **only** when `"Remember password"` is enabled (disclosed on the checkbox), and clear password, `page_count` (`NULL`), and cached `ocr_pages` on `"Forget saved password"`.
- **Auth & backend hardening:** Verify Google ID tokens against `GOOGLE_ALLOWED_AUDIENCES = [DESKTOP_CLIENT_ID, WEB_CLIENT_ID]`; enforce strict loopback regex (`^http://127\.0\.0\.1:\d{1,5}(/.*)?$`) + IP rate limiting on unauthenticated `/v1/auth/google/*`; link users by `googleSub`.

### Storage & Native Resources
- Execute `PRAGMA foreign_keys = ON` and `PRAGMA journal_mode = WAL` on every SQLite connection so `ON DELETE CASCADE` always fires.
- Use atomic writes (`*.tmp` → flush → rename) for `settings.json` and for copying imported PDFs to `pdfs/<sha256>.pdf`; fall back safely to defaults if `settings.json` is corrupt/missing.
- Always dispose native PDFium document handles (`PdfEngine.close()`) and rendered page bitmaps; delete temporary cropped figure files on completion or cancel.
- Flush `ReadingPosition` immediately on Android pause/background and Windows `WidgetsBindingObserver.didRequestAppExit()`.

### Accessibility & BiDi
- Rely on NVDA (Windows) and TalkBack (Android). Never rely on `Semantics.hint` on Windows (dropped by UIA).
- Keep `android:supportsRtl="true"` in `AndroidManifest.xml`.
- Wrap every document paragraph widget in explicit `Directionality(textDirection: paragraph.direction)` so an Arabic (RTL) UI never flips an English (LTR) paragraph and vice versa.
- Add minimal Windows paragraph TTS fallback **only** if Human Gate 1 (`T-03`) explicitly triggers it.

---

## 6. Repository Layout

```text
dalil-lite/
├── .fvmrc                         # Pinned Flutter SDK version (3.50.0)
├── .githooks/                     # Tracked pre-commit & path-aware pre-push hooks
├── AGENTS.md                      # Agent rules, commands & guardrails (this file)
├── SPEC.md                        # Full product & technical specification
├── PLAN.md                        # Sequential checklist (T-01–T-26) & ACs (AC-01–AC-24)
├── README.md
├── RISK_LOG.md
├── docs/
│   ├── DESIGN_RATIONALE.md        # Architecture rationales & glossary
│   └── decisions/                 # Human Gate verdicts (gate1–gate4)
├── app/                           # Flutter client (Windows & Android only)
│   ├── lib/
│   │   ├── main.dart
│   │   ├── core/                  # Theme, l10n, routes, errors, accessibility helpers
│   │   ├── engine/                # PdfEngine, pdfrx impl, paragraph/BiDi, OcrEngine (PaddleOCR)
│   │   ├── storage/               # SettingsStore, SQLite DB & Stores, PDF importer
│   │   ├── cloud/                 # AuthClient, secure storage, HTTPS CloudClient
│   │   └── ui/                    # Welcome, Library, Reader, Search, Settings, Bookmarks, OCR, Cloud, Figure
│   ├── assets/
│   │   ├── fonts/                 # Noto Sans Arabic (committed in T-02)
│   │   └── models/                # PaddleOCR ONNX models (Phase 4)
│   ├── tool/
│   │   └── fixtures/              # Python fixture generator (not run in CI)
│   └── test/
│       └── fixtures/              # Committed synthetic test PDFs + expected-text .txt
├── backend/                       # Python/FastAPI HTTPS Cloud AI Proxy (Phase 5+)
└── .github/workflows/             # CI & release pipelines
```
