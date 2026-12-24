/// Conservative chapter identity matching. Never infer a chapter from its
/// position in a table of contents or from a bare track number.
class ChapterIdentity {
  static const _small = [
    'zero','one','two','three','four','five','six','seven','eight','nine',
    'ten','eleven','twelve','thirteen','fourteen','fifteen','sixteen',
    'seventeen','eighteen','nineteen',
  ];
  static const _tens = [
    '', '', 'twenty','thirty','forty','fifty','sixty','seventy','eighty','ninety',
  ];

  static String? key(String title) {
    final normalized = title.trim().toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.isEmpty) return null;
    final canonical = RegExp(r'^chapter:([1-9][0-9]*)
    if (normalized == 'prologue' || normalized == 'epilogue') {
      return normalized;
    }
    final match = RegExp(r'^chapter\s+(.+)$').firstMatch(normalized);
    if (match == null) return null;
    final token = match.group(1)!.split(RegExp(r':|\s+[–—-]\s+')).first.trim();
    int? number;
    if (RegExp(r'^\d+$').hasMatch(token)) {
      number = int.tryParse(token);
    } else {
      final words = token.replaceAll('-', ' ').split(' ');
      if (words.length == 1) {
        final small = _small.indexOf(words.first);
        final tens = _tens.indexOf(words.first);
        if (small >= 0) number = small;
        if (tens >= 2) number = tens * 10;
      } else if (words.length == 2) {
        final tens = _tens.indexOf(words.first);
        final unit = _small.indexOf(words.last);
        if (tens >= 2 && unit >= 1 && unit <= 9) {
          number = tens * 10 + unit;
        }
      }
    }
    return number != null && number > 0 ? 'chapter:$number' : null;
  }

  /// Edition-local fraction within a verified chapter interval.
  static double? fraction(int position, int start, int endExclusive) {
    if (start < 0 || endExclusive <= start ||
        position < start || position >= endExclusive) return null;
    return (position - start) / (endExclusive - start);
  }

  /// Approximate target within an independently matched chapter.
  static int? project(double fraction, int start, int endExclusive) {
    if (!fraction.isFinite || fraction < 0 || fraction >= 1 ||
        start < 0 || endExclusive <= start) return null;
    return start + (fraction * (endExclusive - start)).floor();
  }

  static int? uniqueMatch(String source, Iterable<String> targets) {
    final identity = key(source);
    if (identity == null) return null;
    int? found;
    var index = 0;
    for (final target in targets) {
      if (key(target) == identity) {
        if (found != null) return null;
        found = index;
      }
      index++;
    }
    return found;
  }
}
).firstMatch(normalized);
    if (canonical != null) return normalized;
    if (normalized == 'prologue' || normalized == 'epilogue') {
      return normalized;
    }
    final match = RegExp(r'^chapter\s+(.+)$').firstMatch(normalized);
    if (match == null) return null;
    final token = match.group(1)!.split(RegExp(r'[:.]|\s+[–—-]\s+')).first.trim();
    int? number;
    if (RegExp(r'^\d+$').hasMatch(token)) {
      number = int.tryParse(token);
    } else {
      final words = token.replaceAll('-', ' ').split(' ');
      if (words.length == 1) {
        final small = _small.indexOf(words.first);
        final tens = _tens.indexOf(words.first);
        if (small >= 0) number = small;
        if (tens >= 2) number = tens * 10;
      } else if (words.length == 2) {
        final tens = _tens.indexOf(words.first);
        final unit = _small.indexOf(words.last);
        if (tens >= 2 && unit >= 1 && unit <= 9) {
          number = tens * 10 + unit;
        }
      }
    }
    return number != null && number > 0 ? 'chapter:$number' : null;
  }

  static int? uniqueMatch(String source, Iterable<String> targets) {
    final identity = key(source);
    if (identity == null) return null;
    int? found;
    var index = 0;
    for (final target in targets) {
      if (key(target) == identity) {
        if (found != null) return null;
        found = index;
      }
      index++;
    }
    return found;
  }
}
