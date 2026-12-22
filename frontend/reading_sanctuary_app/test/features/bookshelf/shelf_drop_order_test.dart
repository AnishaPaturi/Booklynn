import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/bookshelf/application/shelf_slots.dart';

void main() {
  test('cross-shelf drops retain their gap, including empty shelves', () {
    expect(ShelfSlots.insertAtVisibleGap([], [], 'new', 0), ['new']);
    expect(ShelfSlots.insertAtVisibleGap(['a', 'b'], ['a', 'b'], 'new', 2),
        ['a', 'b', 'new']);
    expect(ShelfSlots.insertAtVisibleGap(['a', 'b'], ['a', 'b'], 'new', 1),
        ['a', 'new', 'b']);
  });

  test('filtered drops preserve hidden books and avoid duplicates', () {
    expect(ShelfSlots.insertAtVisibleGap(
        ['a', 'hidden', 'b'], ['a', 'b'], 'new', 1),
        ['a', 'hidden', 'new', 'b']);
    expect(ShelfSlots.insertAtVisibleGap(
        ['a', 'hidden', 'b'], ['a', 'b'], 'b', 0),
        ['b', 'a', 'hidden']);
  });
}
