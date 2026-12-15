# Dalil Lite Synthetic Test Fixtures

Committed, deterministic PDF fixtures and UTF-8 expected-text files used across automated tests and Human Gates (`T-04`, `T-06`, `T-07a`, `T-07b`, `T-13`, `T-14`, `AC-07`–`AC-15`).

**CI never runs the generator.** Regenerate locally only when fixture content changes, then commit the updated files in this directory.

## Fixture Inventory

| Fixture | Expected Text | Pages | Purpose |
| :--- | :--- | :---: | :--- |
| `english.pdf` | `english.txt` | 2 | Multi-paragraph English, cross-line hyphenation, neutral-only line, and 2-column layout on page 2 (`T-04`, `T-05`, `AC-02`) |
| `arabic_tashkil.pdf` | `arabic_tashkil.txt` | 1 | Vocalized Arabic with full *tashkil*, Alef variants (`أ/إ/آ/ٱ`), Tatweel (`ـ`), `ة`/`ه` & `ى`/`ي` distinctions, bold heading (`T-04`, `T-05`, `AC-08`) |
| `mixed_rtl_ltr.pdf` | `mixed_rtl_ltr.txt` | 1 | Alternating RTL/LTR paragraphs, Arabic with inline English/digits, English with inline Arabic, neutral line (`T-04`, `T-05`, `AC-15`) |
| `scanned_arabic.pdf` | `scanned_arabic.txt` | 1 | Image-only ~192 DPI Arabic scan with zero embedded text layer (`T-13`, `T-14`, `AC-13`) |
| `scanned_english.pdf` | `scanned_english.txt` | 1 | Image-only ~192 DPI English scan with zero embedded text layer (`T-13`, `T-14`, `AC-13`) |
| `scanned_blank.pdf` | *(none)* | 1 | Image-only blank/speckled white scan with zero text layer for `ocrFailed` / non-looping Auto-OCR (`T-14`, `AC-14`) |
| `encrypted.pdf` | `encrypted.txt` | 1 | AES-256 password-protected bilingual PDF — **user password:** `dalil-test-pass` (`T-06`, `T-07b`, `AC-09`) |
| `corrupt.pdf` | *(none)* | — | Truncated/malformed PDF bytes (`T-06`, `T-07a`, `AC-07`) |
| `zero_pages.pdf` | *(none)* | 0 | Structurally valid 0-page PDF for `pageCount < 1` rejection (`SPEC.md §2`, `T-06`) |
| `large_300_pages.pdf` | `large_300_pages_p250.txt` | 300 | 300-page benchmark PDF with distinct vocalized Arabic + English text on page 250 (`T-06`, `AC-12`) |

> **Oversized files (`> 200 MB`):** Never commit a 200 MB binary fixture. `DocumentLibrary` tests inject a tiny `maxImportBytes` cap instead (see `ARCHITECTURE.md §1 & §3`).

## Regenerating Locally

Requires Python 3.12 (recommended for prebuilt `pikepdf`/`playwright` wheels) and either Playwright's Chromium (`playwright install chromium`) or Microsoft Edge/Google Chrome.

```powershell
cd app/tool/fixtures
python -m venv .venv
.\.venv\Scripts\pip install -r requirements.txt
.\.venv\Scripts\python generate_fixtures.py
```

Pass `--browser-channel msedge` (or `chrome`) to explicitly select an installed browser channel. `.venv/` and `__pycache__/` are gitignored.
