# Decision — Target Platform for Phase 1

**Status:** PROPOSED RECORD. Reported by Member C (Mina Kamal) on 2026-12-01 as a team decision. Team members to confirm in the PR comments.

## Decision
Dalil Lite Phase 1 targets **Windows only**. Android is out of scope for Phase 1.

## What this replaces
The Phase 1 Execution Plan says "Windows and Android," and its gate says "both platforms open and navigate PDFs." For Phase 1, read both as "Windows."

## Effects
- **Removed:** Android baseline, Android devices and emulator, TalkBack testing, and the Android toolchain setup.
- **Windows baseline:** Windows 10 22H2 and Windows 11 (see `PLATFORM_DEVICE_BASELINE.md`).
- **TTS risk grows:** `flutter_tts` does not list speech marks (progress events) for Windows, and there is no Android route to fall back on. If C3 finds no usable progress events on Windows, the app speaks one sentence at a time (see `spikes/TTS_REQUIREMENTS.md`).
- **Gate wording:** "both platforms" in the plan should be read as "Windows."

## To confirm
- Who made the decision, and when.
- Whether Android returns in Phase 2. This record does not decide that.
