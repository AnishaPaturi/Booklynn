import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:xml/xml.dart';

import '../models/tts_document.dart';

class SavedNarrationSource {
  final String id;
  final String title;
  final String text;
  final String type;
  final String? url;

  const SavedNarrationSource({
    required this.id,
    required this.title,
    required this.text,
    required this.type,
    this.url,
  });

  factory SavedNarrationSource.fromJson(Map<String, dynamic> json) =>
      SavedNarrationSource(
        id: json['id'] as String,
        title: json['title'] as String,
        text: json['text'] as String,
        type: json['type'] as String,
        url: json['url'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'text': text,
        'type': type,
        'url': url,
      };
}

class NarrationImportService {
  static const _indexKey = 'saved_narration_sources_v1';
  static const maxFileBytes = 8 * 1024 * 1024;
  static const maxTextLength = 250000;

  Future<List<SavedNarrationSource>> list() async {
    final prefs = await AccountPreferences.getInstance();
    return (prefs.getStringList(_indexKey) ?? [])
        .map((id) => _read(prefs, id))
        .whereType<SavedNarrationSource>()
        .toList();
  }

  Future<SavedNarrationSource?> get(String id) async =>
      _read(await AccountPreferences.getInstance(), id);

  SavedNarrationSource? _read(AccountPreferences prefs, String id) {
    final raw = prefs.getString('narration_source:$id');
    if (raw == null) return null;
    try {
      return SavedNarrationSource.fromJson(
          jsonDecode(raw) as Map<String, dynamic>);
    } on FormatException {
      return null;
    }
  }

  Future<SavedNarrationSource> add({
    required String title,
    required String text,
    required String type,
    String? url,
  }) async {
    final content = text.trim();
    if (!TtsDocument.containsReadableText(content)) {
      throw const FormatException('No readable text was found.');
    }
    if (content.length > maxTextLength) {
      throw const FormatException(
          'This source is too long. Import a shorter excerpt.');
    }
    final source = SavedNarrationSource(
      id: const Uuid().v4(),
      title: title.trim().isEmpty ? type : title.trim(),
      text: content,
      type: type,
      url: url,
    );
    final prefs = await AccountPreferences.getInstance();
    await prefs.setString(
        'narration_source:${source.id}', jsonEncode(source.toJson()));
    await prefs.setStringList(
        _indexKey, [source.id, ...prefs.getStringList(_indexKey) ?? []]);
    return source;
  }

  Future<SavedNarrationSource> importFile(String name, Uint8List bytes) {
    if (bytes.length > maxFileBytes) {
      throw const FormatException('Choose a file smaller than 8 MB.');
    }
    final spreadsheet = name.toLowerCase().endsWith('.xlsx');
    if (!spreadsheet && !name.toLowerCase().endsWith('.txt')) {
      throw const FormatException('Choose a TXT or XLSX file.');
    }
    return add(
        title: name,
        text: spreadsheet ? spreadsheetText(bytes) : plainText(bytes),
        type: spreadsheet ? 'Spreadsheet' : 'Text file');
  }

  static String plainText(Uint8List bytes) {
    if (bytes.length >= 2 &&
        ((bytes[0] == 255 && bytes[1] == 254) ||
            (bytes[0] == 254 && bytes[1] == 255))) {
      final littleEndian = bytes[0] == 255;
      final data = ByteData.sublistView(bytes);
      if (bytes.length.isOdd) {
        throw const FormatException('The text file is incomplete.');
      }
      return String.fromCharCodes([
        for (var index = 2; index < bytes.length; index += 2)
          data.getUint16(index, littleEndian ? Endian.little : Endian.big),
      ]);
    }
    return utf8.decode(bytes).replaceFirst('\uFEFF', '');
  }

  static String spreadsheetText(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    XmlDocument? readXml(String name) {
      final file = archive.findFile(name);
      if (file == null) return null;
      if (file.size > maxFileBytes) {
        throw const FormatException(
            'A spreadsheet tab is too large to import.');
      }
      return XmlDocument.parse(utf8.decode(file.content));
    }

    final workbook = readXml('xl/workbook.xml');
    final relations = readXml('xl/_rels/workbook.xml.rels');
    if (workbook == null || relations == null) {
      throw const FormatException('This file is not a readable XLSX workbook.');
    }
    final paths = <String, String>{
      for (final relation in relations.findAllElements('Relationship'))
        if (relation.getAttribute('Target') != null &&
            relation.getAttribute('TargetMode') != 'External')
          relation.getAttribute('Id') ?? '': Uri.parse('/xl/workbook.xml')
              .resolve(relation.getAttribute('Target')!)
              .path
              .substring(1),
    };
    final shared = readXml('xl/sharedStrings.xml')
            ?.findAllElements('si')
            .map((element) => element
                .findAllElements('t')
                .map((node) => node.innerText)
                .join())
            .toList() ??
        [];
    final out = StringBuffer();
    for (final sheet in workbook.findAllElements('sheet')) {
      final id = sheet.getAttribute('r:id');
      final path = paths[id];
      if (path == null || !path.startsWith('xl/worksheets/')) continue;
      final xml = readXml(path);
      if (xml == null) continue;
      final rows = StringBuffer();
      for (final row in xml.findAllElements('row')) {
        final values = <String>[];
        for (final cell in row.findElements('c')) {
          final value = cell.getElement('v')?.innerText ?? '';
          final type = cell.getAttribute('t');
          final index = type == 's' ? int.tryParse(value) : null;
          final words = switch (type) {
            's' => index != null && index >= 0 && index < shared.length
                ? shared[index]
                : '',
            'inlineStr' =>
              cell.findAllElements('t').map((item) => item.innerText).join(),
            'b' => value == '1' ? 'True' : 'False',
            'e' => '',
            _ => value,
          };
          if (words.trim().isNotEmpty) values.add(words.trim());
        }
        if (values.isNotEmpty) rows.writeln('${values.join(', ')}.');
        if (out.length + rows.length > maxTextLength) {
          throw const FormatException(
              'The workbook contains too much text to import.');
        }
      }
      if (rows.isNotEmpty) {
        out.writeln(sheet.getAttribute('name') ?? 'Worksheet');
        out.writeln(rows);
      }
    }
    return out.toString();
  }

  Future<SavedNarrationSource> importLink(String value) async {
    final result = await fetchLink(value);
    return add(
        title: result.title,
        text: result.text,
        type: result.type,
        url: result.url);
  }

  Future<({String title, String text, String type, String url})> fetchLink(
      String value) async {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        !{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('Enter an HTTP or HTTPS link.');
    }
    final client = http.Client();
    try {
      final response = await client
          .send(http.Request('GET', uri)
            ..headers['Accept'] = 'text/html, text/plain'
            ..maxRedirects = 4)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw FormatException(
            'The website returned HTTP ${response.statusCode}.');
      }
      final contentType = response.headers['content-type'] ?? '';
      if (!contentType.contains('text/html') &&
          !contentType.contains('text/plain') &&
          !contentType.contains('application/xhtml+xml')) {
        throw const FormatException(
            'This link does not point to a text article or webpage.');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk
          in response.stream.timeout(const Duration(seconds: 15))) {
        if (bytes.length + chunk.length > 2 * 1024 * 1024) {
          throw const FormatException('This webpage is too large.');
        }
        bytes.add(chunk);
      }
      final body = utf8.decode(bytes.takeBytes(), allowMalformed: true);
      if (contentType.contains('text/plain')) {
        return (
          title: uri.host,
          text: body,
          type: 'Web text',
          url: uri.toString()
        );
      }
      final article = articleText(body);
      return (
        title: article.$1.isEmpty ? uri.host : article.$1,
        text: article.$2,
        type: 'Web article',
        url: uri.toString(),
      );
    } finally {
      client.close();
    }
  }

  static (String, String) articleText(String body) {
    final document = html.parse(body);
    final title = document.querySelector('title')?.text.trim() ?? '';
    for (final element in document.querySelectorAll(
      'script,style,nav,aside,header,footer,form,noscript,button,[hidden],[aria-hidden="true"]',
    )) {
      element.remove();
    }
    final root = document.querySelector('article') ??
        document.querySelector('main') ??
        document.body;
    if (root == null) return (title, '');
    final blocks = root.querySelectorAll('h1,h2,h3,h4,p,li,blockquote,pre');
    final text = blocks.isEmpty
        ? root.text.trim()
        : blocks
            .map((element) =>
                element.text.replaceAll(RegExp(r'\s+'), ' ').trim())
            .where((value) => value.isNotEmpty)
            .join('\n\n');
    return (title, text);
  }
}
