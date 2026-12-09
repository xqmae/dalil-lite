# Dalil Lite — Risk Log & Privacy Rules

Aligned with [SPEC.md](SPEC.md) and [PLAN.md](PLAN.md).

## 1. Risk Log

| Risk ID | Risk Description | Severity | Mitigation / Gate |
| :--- | :--- | :--- | :--- |
| **R1** | Windows NVDA / UIA accessibility gaps with Flutter text widgets (`Semantics.hint` dropped by UIA, live-region double announcements, dialog focus loss) | High | Validated early in **Human Gate 1 (`T-03`)**; add minimal Windows paragraph TTS fallback only if Gate 1 triggers it. |
| **R2** | `pdfrx` Arabic text extraction ordering or *tashkil* (diacritic) loss, or Windows 10 diacritic clipping | High | Validated in **Human Gate 2 (`T-04`)** against synthetic & real-world fixtures (`T-02`); bundle `Noto Sans Arabic` (`height >= 1.6`) in `T-08`. |
| **R3** | PaddleOCR (ONNX Runtime) Arabic visual-LTR reversal corrupting embedded digits/Latin runs, RTL box ordering, or peak RAM on 4 GB Windows / older Android | High | Isolated behind `OcrEngine` off the UI thread using `det.onnx` + `rec_ar`/`rec_en` fallback, **BiDi-aware visual-to-logical reordering** (on `rec_ar` lines only), `150–200 DPI` / `<= 2048px` bitmap cap, and validated in **Human Gate 3 (`T-13`)**. |
| **R4** | Platform Google Sign-In failure or unauthenticated OAuth proxy abuse (`/v1/auth/google/*`) | Medium | Explicit `GOOGLE_ALLOWED_AUDIENCES = [DESKTOP_CLIENT_ID, WEB_CLIENT_ID]`, loopback `redirectUri` regex + IP rate limiting (`T-17`), and validated in **Human Gate 4 (`T-20`)** (with local-first fallback in `docs/decisions/gate4_auth.md`). |
| **R5** | Accidental pre-production AI billing, production spend overrun, delete-recreate quota bypass, or accidental secret/content leakage | High | Fail-closed defaults (`AI_PROVIDER_MODE=local`, `ALLOW_PAID_CLOUD_AI=false`, loopback-only in `local`, zero network in `mock`) block all paid external AI APIs until production activation (`T-17`, `T-18`, `T-25`); production enforces atomic quotas (`20`/account, `1,000` global), **`$5.00`/UTC day** spend cutoff, salted-hash 24h quota ledger, CI privacy log test, and binary secret scan (`AC-23`). |
| **R6** | Android Auto Backup leaking local PDFs/SQLite DB to Google Drive or SQLite `ON DELETE CASCADE` silently disabled | High | Explicitly set `android:allowBackup="false"` in `AndroidManifest.xml` (`T-01`) and execute `PRAGMA foreign_keys = ON` on every SQLite connection (`T-07`). |

## 2. Privacy & Security Rules
- Local reading, bookmarks, and offline OCR require **no account** and send **zero** network requests.
- Never ship AI provider API keys or OAuth `client_secret` in Windows or Android client binaries.
- Show an explicit, autofocused consent dialog once per session (with optional `"Don't ask again"` toggle resettable in Settings) before text cloud requests, and always show figure preview + Send/Cancel before transmitting any image.
- Backend logs only `timestamp`, `accountHash`, `action`, `status`, `tokenCount`, `estimatedCostUsd`, and `latencyMs` — never document text, questions, captions, image bytes, or answers.
