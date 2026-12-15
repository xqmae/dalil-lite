import 'dart:convert';
import 'dart:typed_data';

/// Builds a minimal, valid 1-page PDF 1.4 document in memory for T-01 smoke checks.
/// Replaced once synthetic fixtures (T-02) and the real Reader UI (T-08) land.
Uint8List buildMinimalSamplePdfBytes() {
  const contentStream = 'BT\n/F1 18 Tf\n72 720 Td\n(Hello Dalil Lite) Tj\nET\n';
  final objects = <String>[
    '1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n',
    '2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n',
    '3 0 obj\n'
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] '
        '/Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>\n'
        'endobj\n',
    '4 0 obj\n'
        '<< /Length ${contentStream.length} >>\n'
        'stream\n'
        '$contentStream'
        'endstream\n'
        'endobj\n',
    '5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n',
  ];

  final buffer = BytesBuilder(copy: false);
  void writeAscii(String text) => buffer.add(ascii.encode(text));

  writeAscii('%PDF-1.4\n');
  final offsets = <int>[];
  for (final obj in objects) {
    offsets.add(buffer.length);
    writeAscii(obj);
  }

  final xrefOffset = buffer.length;
  writeAscii('xref\n');
  writeAscii('0 ${objects.length + 1}\n');
  writeAscii('0000000000 65535 f \n');
  for (final offset in offsets) {
    writeAscii('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  writeAscii(
    'trailer\n'
    '<< /Size ${objects.length + 1} /Root 1 0 R >>\n'
    'startxref\n'
    '$xrefOffset\n'
    '%%EOF\n',
  );

  return buffer.toBytes();
}
