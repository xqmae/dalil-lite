# Dalil Lite

Accessible, strictly offline PDF reader for blind and low-vision readers working with Arabic (including *tashkil*), English, and mixed RTL/LTR documents — with on-device OCR and zero network permissions.

**Target Platforms:** Windows 10/11 (64-bit, NVDA) & Android 10+ (API 29+, TalkBack)

## Repository Layout

- [GLOSSARY.md](GLOSSARY.md) — Canonical domain vocabulary
- [SPEC.md](SPEC.md) — Product specification (what Dalil Lite does and why)
- [ARCHITECTURE.md](ARCHITECTURE.md) — Technical architecture (`DocumentLibrary`, `DocumentSession`, `DocumentText`, platform configs, OCR outline, CI)
- [TASKS.md](TASKS.md) — Sequential execution checklist (`T-01`–`T-17`), acceptance criteria (`AC-01`–`AC-20`), and risk register
- [docs/adr/](docs/adr/) — Architecture Decision Records & Human Gate verdicts
- [AGENTS.md](AGENTS.md) — Coding-agent workflow, verification commands & package allowlist
- `app/` — Flutter client (`library/`, `session/`, `text/`, `ui/`)
- `.githooks/` — Tracked `pre-commit` and `pre-push` hooks
- `.fvmrc` — Pinned Flutter SDK version (`3.50.0` / Dart `3.14.0`)

## Local Development (FVM)

**Prerequisites:** Windows Developer Mode + Visual Studio C++ desktop toolchain (CMake + MSVC + **C++ ATL** for `flutter_secure_storage`); Android SDK (API 29+) + Java 17 (Temurin).

Enable the tracked Git hooks once per clone:

```bash
git config core.hooksPath .githooks
```

Run Flutter checks from `app/`:

```bash
cd app
fvm flutter pub get --enforce-lockfile
fvm dart format --output=none --set-exit-if-changed .
fvm flutter analyze --fatal-infos
fvm flutter test
```
