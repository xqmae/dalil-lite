# AGENTS.md — Dalil Lite Coding Agent Guide

## 1. Context Pointers

Read the matching document before editing that area (one home per fact):

- **Domain vocabulary** → [GLOSSARY.md](GLOSSARY.md)
- **Product behavior, accessibility & offline privacy rules, non-goals** → [SPEC.md](SPEC.md)
- **Deep module structure, platform configs, SQLite schema, OCR outline & CI** → [ARCHITECTURE.md](ARCHITECTURE.md)
- **Task sequence (`T-01`–`T-17`), Human Gates, acceptance checks (`AC-01`–`AC-20`) & risk register** → [TASKS.md](TASKS.md)
- **Architectural decisions & Human Gate verdicts** → [docs/adr/](docs/adr/)

## 2. Workspace & Verification Gate

- **Targets:** Windows 10/11 (64-bit) and Android 10+ (`minSdk = 29`) exclusively.
- **Root:** Flutter client in `app/` (run `fvm flutter` / `fvm dart` there; import `package:material_ui/material_ui.dart` for Flutter `3.50` decoupled Material; use `debugPrint` for logging).
- **Hooks:** Before your first commit on a clone, verify `git config --get core.hooksPath` equals `.githooks`; if not, run `git config core.hooksPath .githooks`.

Every command below must exit `0` (and `app/pubspec.lock` must be committed whenever `app/pubspec.yaml` changes) before marking any task complete:

```bash
# Inside app/
fvm flutter pub get --enforce-lockfile
fvm dart format --output=none --set-exit-if-changed .
fvm flutter analyze --fatal-infos
fvm flutter test
```

## 3. Execution Protocol

1. **Branching:** Work on one clean branch per task (e.g. `feat/t01-platform-baseline`).
2. **Completion gate:** Flip `- [ ]` to `- [x]` in [TASKS.md](TASKS.md) only after the task's **Done when** criterion is verified and all checks in §2 exit `0`.
3. **Human Gates (`[HUMAN GATE]`):** Stop and prompt the user for manual verification and a written ADR verdict in `docs/adr/` before proceeding past any `[HUMAN GATE]` task.
4. **Scope discipline:** Keep v1 strictly offline (no `INTERNET` permission, no backend, no cloud packages; see [ADR 0001](docs/adr/0001-offline-only-v1.md)). Rely strictly on native NVDA/TalkBack navigation, local SQLite storage, on-device PaddleOCR (ONNX), Flutter built-in state/routing (`ChangeNotifier`/`ValueNotifier` + `Navigator` + constructor injection), and the phase package allowlist below.

## 4. Phase Package Allowlist (`app/pubspec.yaml`)

Add each package only in the phase it is needed; ask the user before introducing any other dependency (including a Windows TTS package if Human Gate 1 requires the paragraph TTS fallback).

| Phase | Packages |
| :--- | :--- |
| **Baseline** | `material_ui` (runtime), `flutter_lints` (dev) |
| **Phase 1–2** | `pdfrx` (`^3.2.0`), `crypto`, `path`, `path_provider`, `sqflite_common_ffi` (`^2.4.0`; bundles SQLite via `sqlite3` 3.x build hooks — never add the end-of-life `sqlite3_flutter_libs`), `flutter_secure_storage`, `unorm_dart` (NFKC for `text/`) |
| **Phase 3** | `flutter_localizations` (SDK), `intl`, `file_picker` |
| **Phase 4** | `flutter_onnxruntime`, `image` |
