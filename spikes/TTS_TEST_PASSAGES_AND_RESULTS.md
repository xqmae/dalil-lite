# C2 — Test Passages and Results Sheet

Use these passages **unchanged** on every platform and every candidate engine, so results are comparable.

## Passages

**P1 — Arabic, short**
مرحبًا بك في تطبيق دليل لايت. يساعدك التطبيق على قراءة المستندات والتنقل بين الصفحات. ابدأ القراءة، ثم أوقف الصوت مؤقتًا، وبعد ذلك استكمل من نفس الموضع.

**P2 — English, short**
Welcome to Dalil Lite. The application helps users read documents and move between pages. Start reading, pause the speech, and then continue from the same position.

**P3 — Mixed Arabic / English**
افتح ملف Report.pdf من المكتبة، ثم انتقل إلى الصفحة 12 لقراءة الفصل الثالث.
Open the file التقرير النهائي.pdf, then go to page 12.

**P4 — Numbers and dates**
تم تسليم المشروع يوم 3 ديسمبر 2026 في تمام الساعة 10:30 صباحًا، وبلغت التكلفة 1,250 جنيهًا.
The project was delivered on 3 December 2026 at 10:30 a.m., and the cost was $1,250.50.

**P5 — Long paragraphs (for pause/resume position, TTS-04)**

Arabic:
تهدف إمكانية الوصول الرقمي إلى تمكين جميع الأشخاص من استخدام التطبيقات والمستندات بشكل مستقل. عندما يفتح القارئ ملفًا من المكتبة، يجب أن يكون قادرًا على سماع النص بصوت واضح، وعلى التحكم في سرعة القراءة، وعلى إيقافها مؤقتًا ثم استئنافها دون أن يفقد موضعه. في الكثير من الأحيان يحتوي المستند على عناوين وفقرات طويلة وقوائم وأرقام، ولذلك يجب أن تحافظ القراءة على ترتيب النص الصحيح من اليمين إلى اليسار. كما ينبغي أن يعمل التطبيق بسلاسة مع قارئ الشاشة، فلا يتداخل الصوتان، ولا يتكرر الكلام، ولا تضيع عناصر التحكم. وفي حال انقطاع الصوت بسبب مكالمة أو تطبيق آخر، يجب أن يعود المستخدم إلى المكان نفسه بسهولة وأمان.

English:
Digital accessibility means that everyone can use applications and documents independently. When a reader opens a file from the library, they should hear the text clearly, control the reading speed, and pause and resume without losing their place. Documents often contain headings, long paragraphs, lists and numbers, so the reading order must stay correct from start to finish. The application should also work smoothly with a screen reader: the two voices should not overlap, speech should not repeat, and the controls should never disappear. If the audio is interrupted by a phone call or another application, the user should be able to return to the same place easily and safely.

## Environment (fill in before testing)

| Item | Windows |
|------|---------|
| Device / model | Dell laptop (model: ______) |
| OS version / build | Windows 10 Pro 22H2, build 19045.6466 |
| Engine + version (e.g. flutter_tts x.y.z) | |
| Arabic voice name(s) found | |
| English voice name(s) found | |
| Screen reader + version | NVDA 2025.3.3 / Narrator |

## Results (Pass / Fail / Blocked, plus the measured value)

| Req | Windows AR | Windows EN | Notes |
|-----|-----------|-----------|-------|
| TTS-01 read aloud (P1/P2) | | | |
| TTS-02 start latency (s) | | | |
| TTS-03 pause latency (s) | | | |
| TTS-04 resume position (3 pause points, P5) | | | |
| TTS-05 speeds tested (raw values) | | | |
| TTS-06 progress granularity (none / sentence / word) | | | |
| TTS-07 interruption | | | |
| TTS-08 screen-reader coexistence | | | |
| TTS-09 mixed text (P3) | | | |
| TTS-10 numbers/dates (P4) | | | |

**Blockers logged:** _(list any Blocked Must requirement and the fallback chosen)_
