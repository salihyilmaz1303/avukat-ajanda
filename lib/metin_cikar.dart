import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:pdfrx/pdfrx.dart';

/// Belgeden düz metin çıkarır (PDF, UYAP .udf, .docx, .txt).
/// Taranmış (resim) PDF'lerde metin bulunmaz; boş dize döner.
Future<String> metinCikar(Uint8List veri, String uzanti) async {
  final u = uzanti.toLowerCase().replaceFirst('.', '');
  try {
    switch (u) {
      case 'pdf':
        return await _pdf(veri);
      case 'udf':
        return _udf(veri);
      case 'docx':
        return _docx(veri);
      case 'txt':
        return utf8.decode(veri, allowMalformed: true);
      default:
        return '';
    }
  } catch (_) {
    return '';
  }
}

Future<String> _pdf(Uint8List veri) async {
  await pdfrxFlutterInitialize();
  final doc = await PdfDocument.openData(veri);
  try {
    final b = StringBuffer();
    for (final p in doc.pages) {
      final t = await p.loadText();
      if (t != null) b.writeln(t.fullText);
    }
    return b.toString();
  } finally {
    await doc.dispose();
  }
}

String _udf(Uint8List veri) {
  final a = ZipDecoder().decodeBytes(veri);
  final f = a.findFile('content.xml');
  if (f == null) return '';
  final xml = utf8.decode(f.content, allowMalformed: true);
  final m = RegExp(r'<!\[CDATA\[([\s\S]*?)\]\]>').firstMatch(xml);
  if (m != null) return m.group(1)!;
  return _etiketsiz(xml);
}

String _docx(Uint8List veri) {
  final a = ZipDecoder().decodeBytes(veri);
  final f = a.findFile('word/document.xml');
  if (f == null) return '';
  var xml = utf8.decode(f.content, allowMalformed: true);
  xml = xml.replaceAll(RegExp(r'</w:p>'), '\n').replaceAll('<w:tab/>', ' ');
  return _etiketsiz(xml);
}

String _etiketsiz(String xml) => xml
    .replaceAll(RegExp(r'<[^>]+>'), '')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'");
