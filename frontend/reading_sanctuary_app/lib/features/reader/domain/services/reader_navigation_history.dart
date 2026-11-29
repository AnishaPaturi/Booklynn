import '../../data/models/reader_position.dart';

class ReaderNavigationHistory {
  final _positions = <ReaderPosition>[];

  List<ReaderPosition> get recent => List.unmodifiable(_positions.reversed);

  void record(ReaderPosition position) {
    if (position.locationValue.trim().isEmpty) return;
    _positions.removeWhere((previous) =>
        previous.locationType == position.locationType &&
        previous.locationValue == position.locationValue);
    _positions.add(position);
    if (_positions.length > 50) _positions.removeAt(0);
  }
}
