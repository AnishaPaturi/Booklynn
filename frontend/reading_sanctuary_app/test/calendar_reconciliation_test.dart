import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/calendar/application/reading_calendar_controller.dart';

void main() {
  test(
      'offline leap month accounts for reading, listening and replayed events once',
      () {
    final month =
        ReadingCalendarNotifier.emptyMonth(2024, 2, DateTime(2024, 3, 1));
    final rows = [
      for (final kind in ['PDF', 'PDF', 'READING', 'LISTENING'])
        {
          'day': '2024-02-29',
          'id': kind,
          'kind': kind,
          'book': 'a',
          'label': 'Sample',
          'seconds': 60
        }
    ];
    final first = ReadingCalendarNotifier.reconcile(month, rows);
    final again = ReadingCalendarNotifier.reconcile(first, rows);
    expect(again.days.length, 29);
    expect(again.daysRead, 1);
    expect(again.totalPagesRead, 1);
    expect(again.totalMinutesRead, 2);
    expect(again.days.last.books.single.title, 'Sample');
  });
}
