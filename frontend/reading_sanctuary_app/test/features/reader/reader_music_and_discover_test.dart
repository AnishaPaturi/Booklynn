import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/features/discover/data/discover_repository.dart';
import 'package:reading_sanctuary_app/features/discover/discover_logic.dart';
import 'package:reading_sanctuary_app/features/discover/presentation/discover_screen.dart';
import 'package:reading_sanctuary_app/features/discover/services/ai_discover_service.dart';
import 'package:reading_sanctuary_app/features/reader/application/reader_music_service.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/widgets/booklynn_reader_chrome.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/widgets/reader_music_sheet.dart';
import 'package:reading_sanctuary_app/shared/services/book_repository.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';

class _FakeReaderAudioBackend implements ReaderAudioBackend {
  String? lastPlayedTrackId;
  String? lastPlayedPath;
  double lastVolume = 0.55;
  bool lastLoop = true;
  bool playing = false;
  bool stopped = false;

  @override
  Future<void> dispose() async {}

  @override
  Future<void> pause() async {
    playing = false;
  }

  @override
  Future<void> playFile(String path) async {
    lastPlayedPath = path;
    playing = true;
  }

  @override
  Future<void> playWavBytes(Uint8List wavBytes, String trackId) async {
    lastPlayedTrackId = trackId;
    playing = true;
  }

  @override
  Future<void> resume() async {
    playing = true;
  }

  @override
  Future<void> setLoop(bool loop) async {
    lastLoop = loop;
  }

  @override
  Future<void> setVolume(double volume) async {
    lastVolume = volume;
  }

  @override
  Future<void> stop() async {
    playing = false;
    stopped = true;
  }
}

void main() {
  test('ReaderMusicSynth produces valid RIFF WAV audio for all presets', () {
    for (final preset in ReaderMusicSynth.presets) {
      final wav = ReaderMusicSynth.buildPresetWav(preset.id);
      expect(wav.length, greaterThan(44));
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    }
  });

  test('ReaderMusicNotifier plays, pauses, loops, adjusts volume, and stops',
      () async {
    SharedPreferences.setMockInitialValues({});
    final backend = _FakeReaderAudioBackend();
    final notifier = ReaderMusicNotifier(
      backend: backend,
      prefsFactory: AccountPreferences.getInstance,
    );

    await notifier.playTrack(ReaderMusicSynth.presets.first);
    expect(notifier.state.isPlaying, isTrue);
    expect(backend.lastPlayedTrackId, 'lofi_keys');

    await notifier.setVolume(0.3);
    expect(notifier.state.volume, closeTo(0.3, 0.001));
    expect(backend.lastVolume, closeTo(0.3, 0.001));

    await notifier.togglePlayPause();
    expect(notifier.state.isPlaying, isFalse);

    await notifier.toggleLoop();
    expect(notifier.state.loopEnabled, isFalse);

    await notifier.stop();
    expect(notifier.state.isPlaying, isFalse);
    expect(backend.stopped, isTrue);
  });

  testWidgets(
      'BooklynnReaderHeader shows music button and ReaderMusicSheet shows tracks & file picker',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    var openedMusic = false;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                BooklynnReaderHeader(
                  isBookmarked: false,
                  isMusicPlaying: false,
                  onToggleBookmark: () {},
                  onOpenMusic: () => openedMusic = true,
                  onOpenSettings: () {},
                  onOpenTableOfContents: () {},
                  onOpenAnnotations: () {},
                ),
                const Expanded(child: ReaderMusicSheet()),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Reading Music'));
    expect(openedMusic, isTrue);
    expect(find.text('Select Music File'), findsOneWidget);
    expect(find.text('Midnight Lo-Fi Keys'), findsOneWidget);
    expect(find.text('Moonlit Harp'), findsOneWidget);
  });

  test(
      'AiDiscoverService routes NATURAL mode via AI Gateway and throws on catalogue error',
      () async {
    final aiClient = MockClient((req) async {
      if (req.url.path.endsWith('/ai-gateway/discover/recommend')) {
        return http.Response(
          jsonEncode({
            'status': 'COMPLETED',
            'aiUsed': true,
            'books': [
              {
                'title': 'Legends & Lattes',
                'author': 'Travis Baldree',
                'matchReason': 'Cozy fantasy about an orc opening a coffee shop',
                'isbn': '9781250886088',
              }
            ],
          }),
          200,
        );
      }
      return http.Response('unexpected', 500);
    });

    final apiClient = ApiClient(
      baseUrl: 'https://example.test/api/v1',
      tokenProvider: () => 'jwt-token',
      client: aiClient,
    );
    final service = AiDiscoverService(apiClient: apiClient, httpClient: aiClient);
    final found = await service.searchCatalogue(
      query: 'cozy fantasy coffee shop',
      mode: 'NATURAL',
    );
    expect(found, hasLength(1));
    expect(found.first.title, 'Legends & Lattes');
    expect(found.first.matchReason, contains('Cozy fantasy'));

    final errorClient = MockClient((_) async => http.Response('boom', 502));
    final failingService = AiDiscoverService(httpClient: errorClient);
    expect(
      () => failingService.searchCatalogue(query: 'Dune', mode: 'TITLE_AUTHOR'),
      throwsStateError,
    );
  });

  testWidgets('DiscoverScreen surfaces AI & Online discovery action',
      (tester) async {
    final sampleRepo = MockBookRepository(MockBookRepository.sample());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bookRepositoryProvider.overrideWithValue(sampleRepo),
          discoverRepositoryProvider.overrideWithValue(MockDiscoverRepository()),
        ],
        child: const MaterialApp(home: DiscoverScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('AI & Online'), findsOneWidget);
  });
}
