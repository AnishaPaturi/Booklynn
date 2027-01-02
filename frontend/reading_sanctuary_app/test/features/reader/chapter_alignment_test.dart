import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/features/reader/application/canonical_sync_service.dart';
import 'package:reading_sanctuary_app/features/reader/application/chapter_alignment.dart';
import 'package:reading_sanctuary_app/features/reader/data/models/reader_chapter.dart';
import 'package:reading_sanctuary_app/features/reader/data/models/reader_position.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('chapter 39 matches unique named anchors across editions', () async {
    const toc = [
      ReaderChapter(title: 'Intro', pageNumber: 1),
      ReaderChapter(
          title: 'Chapter 39 — Home',
          pageNumber: 407,
          href: 'home.xhtml#start'),
    ];
    expect(
        ChapterAlignment.current(
            toc,
            const ReaderPosition(
                locationType: 'PDF_PAGE',
                locationValue: '410',
                pageNumber: 410,
                progressPercentage: 70)),
        39);
    expect(
        ChapterAlignment.current(
            toc,
            const ReaderPosition(
                locationType: 'EPUB_CFI',
                locationValue: 'cfi',
                sectionHref: 'home.xhtml',
                progressPercentage: 76)),
        39);
    expect(ChapterAlignment.match(['Intro', 'Chapter 039'], 39), 1);
    expect(ChapterAlignment.match(['Track 39', null], 39), isNull);
    expect(ChapterAlignment.match(['Chapter 39', 'Ch. 39'], 39), isNull);
    await ChapterAlignment.record('book', 'audio', 39);
    expect(await ChapterAlignment.target('book', 'epub'), 39);
    expect(await ChapterAlignment.target('book', 'audio'), isNull);
    expect(await ChapterAlignment.target('other', 'pdf'), isNull);
  });

  test('a newer seek uses the version of an in-flight save', () async {
    final started = Completer<void>();
    final release = Completer<void>();
    final versions = <int>[];
    final service = CanonicalSyncService(
        apiClient: ApiClient(
      baseUrl: 'https://example.test',
      tokenProvider: () => 'token',
      client: MockClient((request) async {
        versions.add(jsonDecode(request.body)['expectedVersion'] as int);
        if (versions.length == 1) {
          started.complete();
          await release.future;
        }
        return http.Response(
            jsonEncode({'exists': true, 'version': versions.length + 1}), 200);
      }),
    ));
    const pos = CanonicalReadingPosition(
        bookId: 'race', version: 1, overallPercentage: 30);
    final first = service.updatePosition(pos, immediateCloudSync: true);
    await started.future;
    final second = service.updatePosition(pos.copyWith(overallPercentage: 15),
        intentionalBackward: true, immediateCloudSync: true);
    await Future<void>.delayed(Duration.zero);
    release.complete();
    await Future.wait([first, second]);
    expect(versions, [1, 2]);
    final saved = await CanonicalSyncService().load('race');
    expect(saved.version, 3);
    expect(saved.overallPercentage, 15);
    expect(saved.furthestPercentage, 30);
  });

  test('late GET cannot undo an intentional backward seek', () async {
    final started = Completer<void>();
    final response = Completer<http.Response>();
    final service = CanonicalSyncService(
        apiClient: ApiClient(
      baseUrl: 'https://example.test',
      tokenProvider: () => 'token',
      client: MockClient((request) {
        started.complete();
        return response.future;
      }),
    ));
    final loading = service.load('book');
    await started.future;
    final local = CanonicalSyncService();
    await local.updatePosition(
        const CanonicalReadingPosition(
            bookId: 'book',
            overallPercentage: 21,
            furthestPercentage: 84,
            version: 3),
        intentionalBackward: true);
    response.complete(http.Response(
        '{"exists":true,"version":3,"overallPercentage":84}', 200));
    expect((await loading).overallPercentage, 21);
    final restored = await local.load('book');
    expect(restored.version, 3);
    expect(restored.furthestPercentage, 84);
  });
}
