/// Shared by the interactive cabinet and the bounded native widget snapshot.
abstract final class ShelfSlots {
  static const perTier = 8;

  static int figureGap(double position, int books) =>
      ((position.clamp(-1.0, 1.0) + 1) * .5 * books).round();

  static bool includesGap(int index, int start, int count, int total) =>
      index >= start && (start + count >= total || index < start + count);
}
