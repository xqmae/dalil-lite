# Human Gate 2 Verdict — Raw PDFium Extraction, Arabic Normalization & Line-Gap Threshold

Empirical evaluation of `pdfrx` (`3.7.0`) against the synthetic English, Arabic *tashkil*, mixed RTL/LTR, encrypted, and 300-page fixtures established three rules for `DocumentText` (`T-05`) and `PdfBackend` (`T-06`): extract lines from **`page.loadText()` (`PdfPageRawText.fullText` + `charRects`)** instead of `loadStructuredText().fragments`, apply script-safe normalization (`U+0002` soft-hyphen stripping, Shadda canonicalization, `unorm_dart` NFKC, and conditional visual-order Arabic geometry reconstruction), and split paragraphs using **line-center vertical delta (`dCenterY`)** at `> 1.22 × medianLineStep` or `< 0`.

## Considered Options

- **Using `page.loadStructuredText().fragments` directly:** Rejected. `pdfrx`'s `PdfTextFormatter.splitLine` breaks fragments whenever consecutive character boxes change angle by `> 1.5 rad`, which triggers on every Arabic *tashkil* mark sitting above or below a base letter (shattering 5 visual lines of `arabic_tashkil.pdf` into 82 fragments).
- **Splitting paragraphs by raw edge-to-edge gap (`next.top - prev.bottom`) alone:** Rejected. Protruding Arabic *kasra* and *shadda* marks make intra-paragraph edge gaps wobble (`6.4–10.6 pt`), whereas line-center vertical delta (`dCenterY = next.centerY - prev.centerY`) stays stable (`~31–33 pt` intra-paragraph vs `40–50 pt` inter-paragraph on Arabic; `~29.8 pt` vs `43.3–48.8 pt` on English; `-132.6 pt` on 2-column jumps).

## Consequences

- **`PdfBackend` (`T-06`):** Read `page.loadText()` (`fullText` + `charRects`) and convert PDF bottom-up coordinates (`topDownY = page.height - pdfY`) into visual `List<TextLine>`. Leave clean logical-order streams untouched; apply geometry-based Arabic line reconstruction (band interval merging + exact-Y-preferring *tashkil* attachment + RTL/LTR run ordering) only when Arabic runs are detected as visual-order or diacritic-fragmented.
- **Normalization (`T-05`):**
  - Strip PDFium's `U+0002` (STX) soft-hyphen marker between Latin characters alongside standard `-\n` English de-hyphenation; never de-hyphenate Arabic.
  - Preserve 100% of Arabic *tashkil* (measured `166/166`, `57/57`, `37/37`, `43/43` across fixtures) and canonicalize Shadda (`U+0651`) before vowel/tanwin marks on the same base letter.
  - Keep `unorm_dart` NFKC for Arabic-normalized search and Presentation Form (`U+FB50–U+FEFF`) folding (synthetic `Noto Sans Arabic` fixtures emitted `0` Presentation Forms, but real-world Word/legacy Arabic PDFs commonly emit them).
- **Paragraph splitting (`T-05`):** Start a new paragraph on `dCenterY < 0` (2-column jump), `dCenterY > 1.22 × medianLineStep` (falling back to `> 1.4 × lineHeight` on pages with `< 3` lines), or an explicit blank line.
- **Known PDFium `/ActualText` limitation:** Chromium/Skia Print-to-PDF emits Arabic GPOS diacritics via vertical `Td` offsets wrapped in `/Span << /ActualText >>`, which PDFium ignores, occasionally shrinking a base letter's box to its `2–3 pt` diacritic box and causing minor Arabic word-space drift. Offline OCR override (`"Re-run OCR on this page"`, Milestone M2) remains the user escape hatch for any malformed embedded text layer.
