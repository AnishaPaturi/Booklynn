/// Shared by the interactive cabinet and the bounded native widget snapshot.
abstract final class ShelfSlots {
  static const perTier = 8;

  /// Place a book at a gap in the visible list without losing hidden books.
  /// The gap is measured before the dragged book is removed.
  static List<String> insertAtVisibleGap(
    List<String> fullOrder,
    List<String> visibleOrder,
    String bookId,
    int gap,
  ) {
    final next = fullOrder.where((id) => id != bookId).toList();
    final anchors = visibleOrder.skip(gap.clamp(0, visibleOrder.length));
    for (final anchor in anchors) {
      if (anchor == bookId) continue;
      final index = next.indexOf(anchor);
      if (index >= 0) {
        next.insert(index, bookId);
        return next;
      }
    }
    return [...next, bookId];
  }

  static int figureGap(double position, int books) {
    if (books <= 0) return 0;
    final safePosition = position.isFinite ? position : 0.0;
    return ((safePosition.clamp(-1.0, 1.0) + 1) * .5 * books)
        .round()
        .clamp(0, books)
        .toInt();
  }

  static bool includesGap(int index, int start, int count, int total) {
    if (total < 0 || start < 0 || count < 0 ||
        start > total || index < 0 || index > total) {
      return false;
    }
    if (count == 0) return start == total && index == total;
    return index >= start &&
        (start + count >= total || index < start + count);
  }
}
