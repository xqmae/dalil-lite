# C1 — Platform and Device Baseline (Dalil Lite, Phase 1)

**Owner:** Mina Kamal (Member C) · **Approver:** Member A · **Date:** 2026-12-01
**Status:** PROPOSED. Windows evidence is recorded. Arabic voice, team devices and approval are still open (see section 6).
**Scope:** Windows only, per `TARGET_PLATFORM.md`.

## 1. Baseline decision (proposed)

| Target | Baseline | Reason |
|--------|----------|--------|
| Windows | **Windows 10 22H2 (build 19045) and Windows 11.** Floor = Windows 10 22H2. | Windows 10 22H2 is the machine Member C has, and `flutter doctor` passes on it. 22H2 is the final Windows 10 release, and Microsoft's regular support for Windows 10 ended 14 Oct 2025, so Windows 11 is also accepted wherever a member has it. |
| Android | Out of scope for Phase 1 | Team decision, see `TARGET_PLATFORM.md`. |

Not promised: anything older than the above, until the team tests it.

## 2. Device inventory

| ID | Device | OS / build | RAM / CPU | Owner | Role |
|----|--------|-----------|-----------|-------|------|
| W1 | Dell laptop (model: ______) | Windows 10 Pro 22H2, build 19045.6466 | 4 GB / Intel Core i5-3317U 1.70 GHz | Mina | Primary Windows test device. Low RAM, so builds are slow. |
| — | Team devices | to collect from Seif, Omar, Hossam | | | |

## 3. Toolchain evidence (from `flutter doctor -v` on W1)

- Flutter 3.50.1 (stable), Dart 3.14.0, installed at `C:\src\flutter`
- Windows version: Windows 10 Pro 22H2, build 19045.6466
- Visual Studio Community 2026 18.1 with the Windows 10 SDK 10.0.26100.0
- Connected devices include `windows`
- Android toolchain: not installed, not needed (Windows only)

## 4. Assistive technology and TTS voices

| Platform | Screen reader | English voice | Arabic voice |
|----------|---------------|---------------|--------------|
| Windows W1 | Narrator (built in); NVDA 2025.3.3 (build 54605) | ______ (exact name) | **None installed** by default. See section 5. |

## 5. Findings and risks

1. **W1 has 4 GB RAM.** Flutter builds are slow. Mitigation: use VS Code, close other apps while building, and run heavy builds on a teammate's PC if needed.
2. **No Arabic TTS voice on Windows by default.** Only English is installed. The Arabic voice must be added through an Arabic language pack. This is also a product finding: Windows 10 users who want Arabic reading will need to install it. Record the exact voice name once installed.
3. **No virtual machine fallback on W1.** 4 GB of RAM is too little to run one. Fallback is a teammate's Windows PC.
4. **No Android fallback for TTS progress events.** See `TARGET_PLATFORM.md`.

## 6. Acceptance checklist

- [x] Windows baseline proposed (Windows 10 22H2 + Windows 11)
- [x] Windows device recorded (W1)
- [x] Toolchain evidence recorded (`flutter doctor`)
- [x] NVDA version recorded (2025.3.3)
- [ ] Narrator availability confirmed
- [ ] Arabic and English voice names recorded
- [ ] Team devices collected
- [ ] Every member can run the app on Windows (Day 3 checkpoint)
- [ ] Member A approval
