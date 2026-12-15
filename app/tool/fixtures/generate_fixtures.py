#!/usr/bin/env python3
"""Regenerates committed synthetic PDF fixtures and expected-text files.

Run locally whenever fixtures change (CI never executes this script):

    cd app/tool/fixtures
    python -m venv .venv
    .venv/Scripts/pip install -r requirements.txt
    .venv/Scripts/python generate_fixtures.py

Requires Playwright's Chromium (`playwright install chromium`) or an installed
Microsoft Edge / Google Chrome channel (auto-detected if bundled Chromium is
absent, or pass `--browser-channel msedge`).
"""

from __future__ import annotations

import argparse
import base64
import io
from pathlib import Path

import img2pdf
import pikepdf
from PIL import Image
from playwright.sync_api import Browser, Playwright, sync_playwright

APP_DIR = Path(__file__).resolve().parents[2]
FONTS_DIR = APP_DIR / "assets" / "fonts"
FIXTURES_DIR = APP_DIR / "test" / "fixtures"

ENCRYPTED_USER_PASSWORD = "dalil-test-pass"
ENCRYPTED_OWNER_PASSWORD = "dalil-owner-pass"


def _font_data_uri(filename: str) -> str:
    font_path = FONTS_DIR / filename
    if not font_path.is_file():
        raise FileNotFoundError(f"Missing bundled font: {font_path}")
    encoded = base64.b64encode(font_path.read_bytes()).decode("ascii")
    return f"data:font/ttf;base64,{encoded}"


def _build_base_css() -> str:
    regular_uri = _font_data_uri("NotoSansArabic-Regular.ttf")
    bold_uri = _font_data_uri("NotoSansArabic-Bold.ttf")
    return f"""
    @font-face {{
      font-family: 'Noto Sans Arabic';
      src: url('{regular_uri}') format('truetype');
      font-weight: 400;
      font-style: normal;
    }}
    @font-face {{
      font-family: 'Noto Sans Arabic';
      src: url('{bold_uri}') format('truetype');
      font-weight: 700;
      font-style: normal;
    }}
    @page {{
      size: A4;
      margin: 22mm 18mm;
    }}
    * {{
      box-sizing: border-box;
    }}
    body {{
      font-family: 'Noto Sans Arabic', 'Segoe UI', Arial, sans-serif;
      font-size: 16pt;
      line-height: 1.85;
      color: #111111;
      background: #ffffff;
      margin: 0;
      padding: 0;
    }}
    h1, h2 {{
      font-weight: 700;
      margin: 0 0 14pt 0;
      line-height: 1.7;
    }}
    h1 {{ font-size: 21pt; }}
    h2 {{ font-size: 17pt; }}
    p {{
      margin: 0 0 14pt 0;
    }}
    .rtl {{
      direction: rtl;
      text-align: right;
    }}
    .ltr {{
      direction: ltr;
      text-align: left;
    }}
    .page-break {{
      page-break-before: always;
    }}
    .two-col {{
      display: flex;
      flex-direction: row;
      gap: 28pt;
      align-items: flex-start;
    }}
    .two-col > div {{
      flex: 1;
    }}
    .narrow-hyphen {{
      width: 195pt;
    }}
    """


def _wrap_html(body_html: str, base_css: str, *, dir_attr: str = "ltr") -> str:
    return (
        "<!DOCTYPE html>\n"
        f'<html dir="{dir_attr}">\n'
        "<head>\n"
        '<meta charset="utf-8">\n'
        f"<style>{base_css}</style>\n"
        "</head>\n"
        f"<body>{body_html}</body>\n"
        "</html>\n"
    )


def _launch_browser(p: Playwright, channel: str | None) -> tuple[Browser, str]:
    if channel:
        return p.chromium.launch(channel=channel, headless=True), channel

    attempts: list[tuple[str | None, str]] = [
        (None, "chromium (bundled)"),
        ("msedge", "msedge"),
        ("chrome", "chrome"),
    ]
    last_error: Exception | None = None
    for ch, label in attempts:
        try:
            kwargs = {"headless": True}
            if ch is not None:
                kwargs["channel"] = ch
            return p.chromium.launch(**kwargs), label
        except Exception as exc:  # noqa: BLE001
            last_error = exc
    raise RuntimeError(
        "No Playwright Chromium/Edge/Chrome browser available. "
        "Run `playwright install chromium` or pass `--browser-channel msedge`."
    ) from last_error


def _render_pdf_bytes(browser: Browser, html: str) -> bytes:
    page = browser.new_page()
    try:
        page.set_content(html, wait_until="load")
        page.evaluate("() => document.fonts.ready")
        return page.pdf(format="A4", print_background=True, prefer_css_page_size=True)
    finally:
        page.close()


def _render_scanned_pdf_bytes(browser: Browser, html: str) -> bytes:
    # 794 x 1123 CSS px at device_scale_factor=2 -> 1588 x 2246 px (~192 DPI A4).
    context = browser.new_context(
        viewport={"width": 794, "height": 1123},
        device_scale_factor=2,
    )
    try:
        page = context.new_page()
        page.set_content(html, wait_until="load")
        page.evaluate("() => document.fonts.ready")
        png_bytes = page.screenshot(type="png", full_page=False)
        a4_layout = img2pdf.get_layout_fun((img2pdf.mm_to_pt(210), img2pdf.mm_to_pt(297)))
        return img2pdf.convert(png_bytes, layout_fun=a4_layout)
    finally:
        context.close()


def _write_text(path: Path, text: str) -> None:
    path.write_text(text.strip() + "\n", encoding="utf-8", newline="\n")


def _generate_english(browser: Browser, base_css: str) -> None:
    html = _wrap_html(
        """
        <section class="ltr">
          <h1>Dalil Lite English Accessibility Sample</h1>
          <p>
            Dalil Lite extracts readable paragraphs in logical order so screen readers
            like NVDA and TalkBack navigate study documents without losing focus.
          </p>
          <p class="narrow-hyphen">
            Careful hyphen-handling keeps exam-<br>ples intact when words wrap across lines.
          </p>
          <p>2026 — (1)</p>
        </section>
        <section class="ltr page-break">
          <h2>Two-Column Layout Check</h2>
          <div class="two-col">
            <div>
              <p>Left column paragraph one introduces the offline reading pipeline.</p>
              <p>Left column paragraph two verifies vertical gap detection.</p>
            </div>
            <div>
              <p>Right column paragraph one must never merge into the left column.</p>
              <p>Right column paragraph two confirms negative vertical delta splitting.</p>
            </div>
          </div>
        </section>
        """,
        base_css,
        dir_attr="ltr",
    )
    (FIXTURES_DIR / "english.pdf").write_bytes(_render_pdf_bytes(browser, html))
    _write_text(
        FIXTURES_DIR / "english.txt",
        """Dalil Lite English Accessibility Sample

Dalil Lite extracts readable paragraphs in logical order so screen readers like NVDA and TalkBack navigate study documents without losing focus.

Careful hyphen-handling keeps examples intact when words wrap across lines.

2026 — (1)

--- PAGE 2 ---

Two-Column Layout Check

Left column paragraph one introduces the offline reading pipeline.

Left column paragraph two verifies vertical gap detection.

Right column paragraph one must never merge into the left column.

Right column paragraph two confirms negative vertical delta splitting.""",
    )


def _generate_arabic_tashkil(browser: Browser, base_css: str) -> None:
    html = _wrap_html(
        """
        <section class="rtl">
          <h1>دَلِيلُ القِرَاءَةِ المَيْسُورَةِ بِالتَّشْكِيلِ</h1>
          <p>
            أَخْبَرَ الأُسْتَاذُ الطُّلَّابَ أَنَّ القِرَاءَةَ الوَاضِحَةَ تَحْفَظُ التَّشْكِيلَ الكَامِلَ
            مِنْ فَتْحَةٍ وَضَمَّةٍ وَكَسْرَةٍ وَشَدَّةٍ وَسُكُونٍ وَتَنْوِينٍ دُونَ قَصٍّ.
          </p>
          <p>
            إِسْلَامُ وَآفَاقُ العِـلْـمِ تَبْدَأُ بِقَوْلِهِ: ٱقْرَأْ بِتَأَنٍّ.
            تُفَرِّقُ المَدْرَسَةُ بَيْنَ مِيَاهٍ صَافِيَةٍ وَمَدْرَسَةٍ كَبِيرَةٍ،
            وَتُحَافِظُ عَلَى الفَرْقِ بَيْنَ عَلَى وَعَلِيٍّ.
          </p>
        </section>
        """,
        base_css,
        dir_attr="rtl",
    )
    (FIXTURES_DIR / "arabic_tashkil.pdf").write_bytes(_render_pdf_bytes(browser, html))
    _write_text(
        FIXTURES_DIR / "arabic_tashkil.txt",
        """دَلِيلُ القِرَاءَةِ المَيْسُورَةِ بِالتَّشْكِيلِ

أَخْبَرَ الأُسْتَاذُ الطُّلَّابَ أَنَّ القِرَاءَةَ الوَاضِحَةَ تَحْفَظُ التَّشْكِيلَ الكَامِلَ مِنْ فَتْحَةٍ وَضَمَّةٍ وَكَسْرَةٍ وَشَدَّةٍ وَسُكُونٍ وَتَنْوِينٍ دُونَ قَصٍّ.

إِسْلَامُ وَآفَاقُ العِـلْـمِ تَبْدَأُ بِقَوْلِهِ: ٱقْرَأْ بِتَأَنٍّ. تُفَرِّقُ المَدْرَسَةُ بَيْنَ مِيَاهٍ صَافِيَةٍ وَمَدْرَسَةٍ كَبِيرَةٍ، وَتُحَافِظُ عَلَى الفَرْقِ بَيْنَ عَلَى وَعَلِيٍّ.""",
    )


def _generate_mixed_rtl_ltr(browser: Browser, base_css: str) -> None:
    html = _wrap_html(
        """
        <section>
          <h1 class="rtl">نَصٌّ مُخْتَلِطٌ عَرَبِيٌّ وَإِنْجِلِيزِيٌّ</h1>
          <p class="rtl">
            يَسْتَخْدِمُ بَرْنَامَجُ Dalil Lite الإِصْدَارَ 1.0 لِقِرَاءَةِ مَلَفَّاتِ PDF بِدُونِ إِنْتَرْنِت.
          </p>
          <p class="ltr">
            Each paragraph keeps its own reading direction even when the app language changes.
            The Arabic term تَشْكِيل refers to vowel diacritics.
          </p>
          <p class="rtl">2026-12-15 / (42)</p>
        </section>
        """,
        base_css,
        dir_attr="rtl",
    )
    (FIXTURES_DIR / "mixed_rtl_ltr.pdf").write_bytes(_render_pdf_bytes(browser, html))
    _write_text(
        FIXTURES_DIR / "mixed_rtl_ltr.txt",
        """نَصٌّ مُخْتَلِطٌ عَرَبِيٌّ وَإِنْجِلِيزِيٌّ

يَسْتَخْدِمُ بَرْنَامَجُ Dalil Lite الإِصْدَارَ 1.0 لِقِرَاءَةِ مَلَفَّاتِ PDF بِدُونِ إِنْتَرْنِت.

Each paragraph keeps its own reading direction even when the app language changes. The Arabic term تَشْكِيل refers to vowel diacritics.

2026-12-15 / (42)""",
    )


def _generate_scanned_arabic(browser: Browser, base_css: str) -> None:
    scan_css = base_css + "\nbody { padding: 48px 44px; font-size: 24px; line-height: 2.0; }"
    html = _wrap_html(
        """
        <section class="rtl">
          <h1>صَفْحَةٌ مَمْسُوحَةٌ ضَوْئِيًّا بِالعَرَبِيَّةِ</h1>
          <p>
            هَذِهِ صَفْحَةُ اخْتِبَارٍ لِلتَّعَرُّفِ الضَّوْئِيِّ عَلَى الحُرُوفِ دُونَ اتِّصَالٍ بِالشَّبَكَةِ.
          </p>
          <p>
            يَقْرَأُ الطَّالِبُ النَّصَّ العَرَبِيَّ الوَاضِحَ بِسُهُولَةٍ مَعَ الأَرْقَامِ 2026.
          </p>
        </section>
        """,
        scan_css,
        dir_attr="rtl",
    )
    (FIXTURES_DIR / "scanned_arabic.pdf").write_bytes(_render_scanned_pdf_bytes(browser, html))
    _write_text(
        FIXTURES_DIR / "scanned_arabic.txt",
        """صَفْحَةٌ مَمْسُوحَةٌ ضَوْئِيًّا بِالعَرَبِيَّةِ

هَذِهِ صَفْحَةُ اخْتِبَارٍ لِلتَّعَرُّفِ الضَّوْئِيِّ عَلَى الحُرُوفِ دُونَ اتِّصَالٍ بِالشَّبَكَةِ.

يَقْرَأُ الطَّالِبُ النَّصَّ العَرَبِيَّ الوَاضِحَ بِسُهُولَةٍ مَعَ الأَرْقَامِ 2026.""",
    )


def _generate_scanned_english(browser: Browser, base_css: str) -> None:
    scan_css = base_css + "\nbody { padding: 48px 44px; font-size: 22px; line-height: 1.9; }"
    html = _wrap_html(
        """
        <section class="ltr">
          <h1>Scanned English Study Page</h1>
          <p>
            This image-only page has no embedded PDF text layer.
            Offline OCR recovers every paragraph locally on the device.
          </p>
          <p>
            Chapter 4 covers accessible typography and contrast ratios above 7 to 1.
          </p>
        </section>
        """,
        scan_css,
        dir_attr="ltr",
    )
    (FIXTURES_DIR / "scanned_english.pdf").write_bytes(_render_scanned_pdf_bytes(browser, html))
    _write_text(
        FIXTURES_DIR / "scanned_english.txt",
        """Scanned English Study Page

This image-only page has no embedded PDF text layer. Offline OCR recovers every paragraph locally on the device.

Chapter 4 covers accessible typography and contrast ratios above 7 to 1.""",
    )


def _generate_scanned_blank() -> None:
    # Subtle off-white scan page with zero readable glyphs for AC-14 (ocrFailed).
    img = Image.new("RGB", (1240, 1754), color=(252, 252, 250))
    pixels = img.load()
    for i in range(12):
        pixels[100 + i * 83, 150 + i * 121] = (232, 232, 230)
    png_buf = io.BytesIO()
    img.save(png_buf, format="PNG", optimize=True)
    a4_layout = img2pdf.get_layout_fun((img2pdf.mm_to_pt(210), img2pdf.mm_to_pt(297)))
    pdf_bytes = img2pdf.convert(png_buf.getvalue(), layout_fun=a4_layout)
    (FIXTURES_DIR / "scanned_blank.pdf").write_bytes(pdf_bytes)


def _generate_encrypted(browser: Browser, base_css: str) -> None:
    html = _wrap_html(
        """
        <section>
          <h1 class="ltr">Encrypted Dalil Lite Fixture</h1>
          <p class="rtl">هَذَا المَلَفُّ مَحْمِيٌّ بِكَلِمَةِ مُرُورٍ لِاخْتِبَارِ الوَضْعِ المُؤَقَّتِ وَالدَّائِمِ.</p>
          <p class="ltr">Remember password OFF must write zero derived bytes to disk.</p>
        </section>
        """,
        base_css,
        dir_attr="ltr",
    )
    raw_pdf = _render_pdf_bytes(browser, html)
    with pikepdf.open(io.BytesIO(raw_pdf)) as pdf:
        pdf.save(
            FIXTURES_DIR / "encrypted.pdf",
            encryption=pikepdf.Encryption(
                user=ENCRYPTED_USER_PASSWORD,
                owner=ENCRYPTED_OWNER_PASSWORD,
                R=6,
            ),
        )
    _write_text(
        FIXTURES_DIR / "encrypted.txt",
        """Encrypted Dalil Lite Fixture

هَذَا المَلَفُّ مَحْمِيٌّ بِكَلِمَةِ مُرُورٍ لِاخْتِبَارِ الوَضْعِ المُؤَقَّتِ وَالدَّائِمِ.

Remember password OFF must write zero derived bytes to disk.""",
    )


def _generate_corrupt_and_zero_pages() -> None:
    (FIXTURES_DIR / "corrupt.pdf").write_bytes(
        b"%PDF-1.4\n%corrupt-dalil-lite-fixture\n1 0 obj\n<< /Type /Catalog /Broken"
    )
    with pikepdf.Pdf.new() as empty_pdf:
        empty_pdf.save(FIXTURES_DIR / "zero_pages.pdf")


def _generate_large_300_pages(browser: Browser, base_css: str) -> None:
    p250_html = _wrap_html(
        """
        <section>
          <h1 class="rtl">الفَصْلُ المِائَتَانِ وَالخَمْسُونَ</h1>
          <p class="rtl">هَذِهِ هِيَ الصَّفْحَةُ 250 لِاخْتِبَارِ القَفْزِ السَّرِيعِ وَالبَحْثِ العَرَبِيِّ.</p>
          <p class="ltr">Page 250 benchmark paragraph for Dalil Lite navigation and search.</p>
        </section>
        """,
        base_css,
        dir_attr="rtl",
    )
    p250_bytes = _render_pdf_bytes(browser, p250_html)

    with pikepdf.Pdf.new() as out_pdf, pikepdf.open(io.BytesIO(p250_bytes)) as p250_pdf:
        font_dict = out_pdf.make_indirect(
            pikepdf.Dictionary(
                Type=pikepdf.Name.Font,
                Subtype=pikepdf.Name.Type1,
                BaseFont=pikepdf.Name.Helvetica,
            )
        )
        resources = out_pdf.make_indirect(
            pikepdf.Dictionary(Font=pikepdf.Dictionary(F1=font_dict))
        )

        for page_num in range(1, 301):
            if page_num == 250:
                out_pdf.pages.append(p250_pdf.pages[0])
                continue
            stream_data = (
                f"BT /F1 14 Tf 72 740 Td "
                f"(Dalil Lite 300-Page Benchmark - Page {page_num} of 300) Tj ET\n"
            ).encode("ascii")
            page_dict = pikepdf.Dictionary(
                Type=pikepdf.Name.Page,
                MediaBox=pikepdf.Array([0, 0, 595, 842]),
                Resources=resources,
                Contents=out_pdf.make_stream(stream_data),
            )
            out_pdf.pages.append(pikepdf.Page(page_dict))

        out_pdf.save(FIXTURES_DIR / "large_300_pages.pdf", linearize=False)

    _write_text(
        FIXTURES_DIR / "large_300_pages_p250.txt",
        """الفَصْلُ المِائَتَانِ وَالخَمْسُونَ

هَذِهِ هِيَ الصَّفْحَةُ 250 لِاخْتِبَارِ القَفْزِ السَّرِيعِ وَالبَحْثِ العَرَبِيِّ.

Page 250 benchmark paragraph for Dalil Lite navigation and search.""",
    )


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate Dalil Lite synthetic PDF fixtures.")
    parser.add_argument(
        "--browser-channel",
        default=None,
        help="Optional Playwright Chromium channel (e.g., msedge, chrome).",
    )
    args = parser.parse_args()

    FIXTURES_DIR.mkdir(parents=True, exist_ok=True)
    base_css = _build_base_css()

    with sync_playwright() as p:
        browser, label = _launch_browser(p, args.browser_channel)
        print(f"Using Playwright browser: {label}")
        try:
            _generate_english(browser, base_css)
            _generate_arabic_tashkil(browser, base_css)
            _generate_mixed_rtl_ltr(browser, base_css)
            _generate_scanned_arabic(browser, base_css)
            _generate_scanned_english(browser, base_css)
            _generate_scanned_blank()
            _generate_encrypted(browser, base_css)
            _generate_corrupt_and_zero_pages()
            _generate_large_300_pages(browser, base_css)
        finally:
            browser.close()

    total_bytes = sum(
        f.stat().st_size for f in FIXTURES_DIR.iterdir() if f.is_file() and f.suffix in {".pdf", ".txt"}
    )
    print(f"Generated fixtures in {FIXTURES_DIR} (total {total_bytes / 1024:.1f} KiB).")


if __name__ == "__main__":
    main()
