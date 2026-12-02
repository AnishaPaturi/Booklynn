import 'package:html/parser.dart' as html;

String readableMetadata(String value) {
  var text = value.trim();
  final markup = RegExp(r'</?[a-z][^>]*>|&(?:#\d+|#x[0-9a-f]+|[a-z]+);',
      caseSensitive: false);
  for (var pass = 0; pass < 3 && markup.hasMatch(text); pass++) {
    final fragment = html.parseFragment(text.replaceAll(
      RegExp(r'<(?:br\b[^>]*|/(?:p|div|li|h[1-6]))\s*/?>',
          caseSensitive: false),
      '\n',
    ));
    for (final element in fragment.querySelectorAll('script, style')) {
      element.remove();
    }
    final plain = fragment.text ?? '';
    if (plain == text) break;
    text = plain;
  }
  return text
      .replaceAll('\u00a0', ' ')
      .replaceAll(RegExp(r'\n[ \t]*\n+'), '\n\n')
      .trim();
}
