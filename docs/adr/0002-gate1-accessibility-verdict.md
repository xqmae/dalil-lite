# Human Gate 1 Verdict — Reader Paragraph Widget, Announcements & TTS

Manual testing of the `T-03` harness with **NVDA on Windows** and **TalkBack on Android** established the accessibility primitives for Phase 3 (`T-08`–`T-10`): Reader paragraphs will render in **read-only `TextField`** widgets (`readOnly: true`, `maxLines: null`), async announcements will use a **platform-split helper** (`SemanticsService.sendAnnouncement` on Windows; `Semantics(liveRegion: true)` on Android), autofocused `AlertDialog` focus restoration works with `addPostFrameCallback`, and **no Windows paragraph TTS fallback package** is needed.

## Considered Options

- **Paragraph widget — `SelectableText` (1B):** Rejected. Does not receive keyboard `Tab` focus on Windows and only announces when explicitly selected or hovered.
- **Paragraph widget — Focusable `Text` (1A):** Rejected in favor of read-only `TextField` (1C). Works on `Tab`, but read-only `TextField` gave better NVDA reading and navigation ergonomics through Windows UIA `TextPattern`.
- **Single live-region pattern (`Semantics(liveRegion: true)`) on both platforms:** Rejected. Works on Android TalkBack, but is completely silent on Windows NVDA; `SemanticsService.sendAnnouncement` works reliably on Windows.
- **Windows paragraph TTS fallback package:** Not added now. NVDA reads read-only `TextField` paragraphs directly. An optional opt-in bilingual `"Read aloud"` feature (`flutter_tts` switching OS Arabic/English voices per run) is explicitly deferred and can be revisited at `T-09` or after Milestone M1 (`T-12`) with user approval per `AGENTS.md §4`.

## Consequences

- **Reader paragraphs (`T-09`):** Render each `Paragraph` inside an explicit `Directionality(textDirection: paragraph.direction)` using a read-only multiline `TextField` styled as clean reading prose (no input chrome clutter, `NotoSansArabic`, line height `>= 1.6`). Per-run `Locale('ar')`/`Locale('en')` tagging (`LocaleStringAttribute`) was tested in Gate 1 (`1E`) and did not trigger automatic voice switching in Windows NVDA (Flutter's Windows UIA bridge does not currently forward culture attributes); it remains low-cost and harmless to keep if helpful on Android TalkBack.
- **Async announcements (`T-08`–`T-10`):** Build one shared `ui/` announcement helper that calls `SemanticsService.sendAnnouncement(View.of(context), message, textDirection)` on Windows and updates a `Semantics(liveRegion: true)` node on Android — never firing both on the same platform so neither NVDA nor TalkBack double-announces.
- **Dialog focus restoration (`T-08`–`T-10`):** Own dialog `TextEditingController`s inside a dedicated `StatefulWidget` dialog (avoiding post-pop disposal crashes during exit animations) and restore focus to the opener `FocusNode` inside `WidgetsBinding.instance.addPostFrameCallback`.
- **Voice selection note (release notes / onboarding):** Neither NVDA nor TalkBack switches TTS voices automatically between Arabic and English; readers must select an Arabic-capable voice for Arabic documents (and an Arabic voice may mispronounce embedded English words). This is standard OS screen-reader behavior and will be documented in `T-17` known limitations.
- **Deferred `T-01` manual check:** Confirmed passing (`Pages: 1` on both Windows and Android).
