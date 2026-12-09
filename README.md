# Dalil Lite

Accessible, local-first PDF reader with Arabic (including *tashkil*) and English support, offline OCR, and optional cloud study assistance.

**Target Platforms:** Windows 10/11 (64-bit) & Android 10+ (API 29+)

## Repository Layout

- `AGENTS.md` — Coding-agent rules, verification commands, package allowlist, and guardrails
- `SPEC.md` — Full product, architecture, SQLite schema, OCR, and API specification
- `PLAN.md` — Sequential execution checklist (`T-01`–`T-26`) and acceptance criteria (`AC-01`–`AC-24`)
- `docs/DESIGN_RATIONALE.md` — Design rationales and glossary explaining key architecture choices
- `docs/decisions/` — Human Gate verdicts (`gate1_nvda.md`–`gate4_auth.md`)
- `app/` — Flutter client (Windows & Android, English & Arabic UI)
- `backend/` — Python/FastAPI HTTPS Cloud AI proxy (Phase 5+)
- `.githooks/` — Tracked `pre-commit` (fast staged guardrails) and path-aware `pre-push` hooks
- `.fvmrc` — Pinned Flutter SDK version (`3.50.0` / Dart `3.14.0`)

## Local Development (FVM)

**Prerequisites:** Windows Developer Mode + Visual Studio C++ desktop toolchain (CMake + MSVC + **C++ ATL** for `flutter_secure_storage`); Android SDK (API 29+) + Java 17 (Temurin).

Enable the tracked Git hooks once per clone:

```bash
git config core.hooksPath .githooks
```

Run Flutter commands from `app/`:

```bash
cd app
fvm flutter pub get --enforce-lockfile
fvm dart format --output=none --set-exit-if-changed .
fvm flutter analyze --fatal-infos
fvm flutter test
```
