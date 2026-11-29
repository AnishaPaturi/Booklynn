enum NarrationSkip {
  footnotes('Footnotes'),
  citations('Citations and references'),
  headers('Repeated headers'),
  footers('Repeated footers and page numbers'),
  tables('Tables');

  const NarrationSkip(this.label);
  final String label;
}

/// Masks detected content without changing UTF-16 offsets used by speech
/// callbacks and saved reading positions.
String maskNarration(
  String text,
  Iterable<String> otherChunks,
  Set<NarrationSkip> options,
) {
  if (options.isEmpty) return text;
  final units = text.codeUnits.toList();
  void mask(int start, int end) {
    for (var i = start; i < end; i++) {
      if (units[i] != 10 && units[i] != 13) units[i] = 32;
    }
  }

  final lines = RegExp(r'[^\r\n]+').allMatches(text).toList();
  final headers = <String>{};
  final footers = <String>{};
  for (final chunk in otherChunks) {
    final content = chunk
        .split(RegExp(r'[\r\n]+'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty);
    if (content.isEmpty) continue;
    headers.add(content.first.toLowerCase());
    footers.add(content.last.toLowerCase());
  }

  var notesSection = false;
  var referenceSection = false;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final value = line.group(0)!.trim();
    if (value.isEmpty) continue;
    final lower = value.toLowerCase();
    if (RegExp(r'^(?:chapter|part)\s+\w', caseSensitive: false)
        .hasMatch(value)) {
      notesSection = false;
      referenceSection = false;
    }
    notesSection |= lower == 'footnotes' || lower == 'endnotes';
    referenceSection |=
        const {'references', 'bibliography', 'works cited'}.contains(lower);
    final skipNote = options.contains(NarrationSkip.footnotes) &&
        (notesSection || RegExp(r'^\[\d+\]\s+\S').hasMatch(value));
    final skipReference =
        options.contains(NarrationSkip.citations) && referenceSection;
    final skipHeader = options.contains(NarrationSkip.headers) &&
        i == 0 &&
        value.length <= 100 &&
        headers.contains(lower);
    final skipFooter = options.contains(NarrationSkip.footers) &&
        (RegExp(r'^(?:page\s+)?\d{1,5}(?:\s+of\s+\d+)?$', caseSensitive: false)
                .hasMatch(value) ||
            (i == lines.length - 1 &&
                value.length <= 100 &&
                footers.contains(lower)));
    final skipTable = options.contains(NarrationSkip.tables) &&
        (RegExp(r'(?:\|[^|]*){2,}|(?:\t[^\t]*){2,}').hasMatch(value) ||
            RegExp(r'^table\s+\d+[.:]', caseSensitive: false).hasMatch(value));
    if (skipNote || skipReference || skipHeader || skipFooter || skipTable) {
      mask(line.start, line.end);
    }
  }
  if (options.contains(NarrationSkip.citations)) {
    for (final citation in RegExp(
      r'\[\d+(?:\s*[,;?-]\s*\d+)*\]|\([^()\n]{1,90}(?:,|\bet al\.)\s*(?:18|19|20)\d{2}[a-z]?\)',
    ).allMatches(text)) {
      mask(citation.start, citation.end);
    }
  }
  return String.fromCharCodes(units);
}

/// Joins visual line wraps in extracted PDF prose while keeping text offsets.
String smoothPdfNarration(String text) {
  final units = text.codeUnits.toList();
  final softBreak = RegExp(
      r'([^\s.!?:;\u3002\uFF01\uFF1F])([ \t]*)(\r?\n)([ \t]*)([\p{Ll}])',
      unicode: true);
  for (final match in softBreak.allMatches(text)) {
    final breakStart = match.start + match[1]!.length + match[2]!.length;
    for (var i = breakStart; i < breakStart + match[3]!.length; i++) {
      units[i] = 32;
    }
  }
  return String.fromCharCodes(units);
}
