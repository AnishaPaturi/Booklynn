import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:reading_sanctuary_app/features/reader/application/canonical_sync_service.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/presentation/screens/ai_multi_voice_screen.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';

void main() {
  CanonicalReadingPosition position(int chapter, double fraction, double percentage,
      {String status = 'ALIGNED', double confidence = 0.95}) =>
      CanonicalReadingPosition(bookId: 'book-1', chapterId: 'chapter:$chapter',
          chapterFraction: fraction, overallPercentage: percentage,
          compatibilityStatus: status, alignmentConfidence: confidence);

  test('aligned chapter order overrides edition percentage', () {
    expect(CanonicalSyncService.compareProgress(
        position(39, 0.5, 40), position(30, 0.9, 70)), greaterThan(0));
    expect(CanonicalSyncService.compareProgress(
        position(30, 0.9, 70), position(39, 0.5, 40)), lessThan(0));
  });

  test('aligned within-chapter progress overrides edition percentage', () {
    expect(CanonicalSyncService.compareProgress(
        position(39, 0.5, 40), position(39, 0.2, 70)), greaterThan(0));
  });

  test('unaligned or low confidence positions fall back to percentage', () {
    expect(CanonicalSyncService.compareProgress(
        position(39, 0.5, 40, status: 'UNALIGNED'), position(30, 0.9, 70)), lessThan(0));
    expect(CanonicalSyncService.compareProgress(
        position(39, 0.5, 40, confidence: 0.5), position(30, 0.9, 70)), lessThan(0));
  });

  test('CanonicalSyncService maps percentages symmetrically across pages and audio', () {
    expect(CanonicalSyncService.mapPercentageToPage(50.0, 400), 200);
    expect(CanonicalSyncService.mapPercentageToAudioMs(50.0, 1200000), 600000);

    const pos = CanonicalReadingPosition(
      bookId: 'book-1',
      chapterIndex: 45,
      overallPercentage: 72.5,
      furthestPercentage: 72.5,
      lastActiveMode: SyncReadingMode.audiobook,
    );
    final payload = pos.toPayload(intentionalBackward: true);
    expect(payload['lastActiveMode'], 'AUDIOBOOK');
    expect(payload['chapterIndex'], 45);
    expect(payload['intentionalBackward'], true);
  });

  testWidgets('AiMultiVoiceScreen renders studio controls and styles cleanly',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          booksProvider.overrideWith(() => _StubBooksNotifier()),
        ],
        child: const MaterialApp(
          home: AiMultiVoiceScreen(
            bookId: 'b1',
            bookTitle: 'The Onyx Trial',
            author: 'A. Author',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AI Multi-Voice Studio'), findsOneWidget);
    expect(find.text('Analyze Characters & Dialogue'), findsOneWidget);
    expect(find.text('Expressive'), findsOneWidget);
    expect(find.text('Cinematic'), findsOneWidget);
  });
}

class _StubBooksNotifier extends BooksNotifier {
  @override
  Future<List<Book>> build() async => const [];
}
