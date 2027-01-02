/// EPUB location indexes are zero-based. Only a confirmed end-of-book
/// position is 100%; an intermediate last generated location is not.
double? epubWholeBookProgress({
  required double fallbackFraction,
  int? ordinal,
  int? count,
  bool atEnd = false,
  bool locationsReady = true,
}) {
  if (atEnd) return 100.0;
  final validLocations = ordinal != null && count != null &&
      count > 1 && ordinal >= 0 && ordinal < count;
  if (!validLocations && !locationsReady) return null;
  final fraction = validLocations ? ordinal / (count - 1) : fallbackFraction;
  if (!fraction.isFinite || fraction < 0 || fraction > 1) return null;
  return (fraction * 100).clamp(0.0, 99.9).toDouble();
}
