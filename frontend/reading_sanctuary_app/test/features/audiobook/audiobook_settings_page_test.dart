import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/widgets/clay_components.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/datasources/audiobook_local_datasource.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/datasources/audiobook_storage.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/models/audio_settings.dart';
import 'package:reading_sanctuary_app/features/audiobook/presentation/pages/audiobook_settings_page.dart';
import 'package:reading_sanctuary_app/features/audiobook/presentation/providers/audiobook_providers.dart';
import 'package:reading_sanctuary_app/features/audiobook/services/audiobook_playback_service.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/reader_sidebar.dart';

class _InMemoryStorageBackend implements AudiobookStorageBackend {
  final Map<String, String> _store = <String, String>{};

  @override
  Future<void> init() async {}

  @override
  Future<String?> readStore(String key) async => _store[key];

  @override
  Future<void> writeStore(String key, String value) async {
    _store[key] = value;
  }
}

void main() {
  Future<AudiobookLocalDatasource> createDatasource([
    AudioSettings? initialSettings,
  ]) async {
    final ds = AudiobookLocalDatasource(
      storageBackend: _InMemoryStorageBackend(),
    );
    await ds.init();
    if (initialSettings != null) {
      await ds.saveSettings(initialSettings);
    }
    return ds;
  }

  Widget wrapPage({
    required AudiobookLocalDatasource localDb,
    Size size = const Size(412, 892),
  }) {
    final playbackService = AudiobookPlaybackService(localDatasource: localDb);
    return ProviderScope(
      overrides: [
        audiobookLocalDatasourceProvider.overrideWithValue(localDb),
        audiobookPlaybackServiceProvider.overrideWithValue(playbackService),
      ],
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: size),
          child: const AudiobookSettingsPage(),
        ),
      ),
    );
  }

  group('AudiobookSettingsPage', () {
    testWidgets('renders all sections, settings controls, and clay bottom nav',
        (tester) async {
      tester.view.physicalSize = const Size(412, 892);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final ds = await createDatasource(const AudioSettings());

      await tester.pumpWidget(wrapPage(localDb: ds));
      await tester.pumpAndSettle();

      expect(find.text('Audiobook Settings'), findsOneWidget);
      expect(find.text('PLAYBACK PREFERENCES'), findsOneWidget);
      expect(find.text('Default Speed'), findsOneWidget);
      expect(find.text('1.0x'), findsOneWidget);
      expect(find.text('Auto Rewind on Resume'), findsOneWidget);
      expect(find.text('3 sec'), findsOneWidget);
      expect(find.text('Skip Silence'), findsOneWidget);
      expect(find.text('Volume Boost'), findsOneWidget);

      expect(find.text('SLEEP & NIGHT MODE'), findsOneWidget);
      expect(find.text('Shake to Extend'), findsOneWidget);
      expect(find.text('Night Appearance Default'), findsOneWidget);

      expect(find.text('APPEARANCE & ACCENT'), findsOneWidget);
      expect(find.byType(ClayBottomNav), findsOneWidget);
      expect(find.byType(ReaderSidebar), findsNothing);
    });

    testWidgets('updates speed, auto rewind, toggles, and accent color',
        (tester) async {
      tester.view.physicalSize = const Size(412, 892);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final ds = await createDatasource(const AudioSettings());

      await tester.pumpWidget(wrapPage(localDb: ds));
      await tester.pumpAndSettle();

      // Change Default Speed
      await tester.tap(find.text('1.0x'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1.5x').last);
      await tester.pumpAndSettle();
      expect(ds.getSettings().playbackSpeed, 1.5);
      expect(find.text('1.5x'), findsOneWidget);

      // Change Auto Rewind
      await tester.tap(find.text('3 sec'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('10 sec').last);
      await tester.pumpAndSettle();
      expect(ds.getSettings().autoRewindSeconds, 10);
      expect(find.text('10 sec'), findsOneWidget);

      // Toggle Skip Silence
      final skipRow = find.ancestor(
        of: find.text('Skip Silence'),
        matching: find.byType(Row),
      ).first;
      await tester.ensureVisible(skipRow);
      await tester.tap(
        find.descendant(of: skipRow, matching: find.byType(GestureDetector)).first,
      );
      await tester.pumpAndSettle();
      expect(ds.getSettings().silenceSkipping, isTrue);

      // Scroll down to Appearance & Accent and choose Gold
      await tester.scrollUntilVisible(find.text('Gold'), 200);
      await tester.tap(find.text('Gold'));
      await tester.pumpAndSettle();
      expect(ds.getSettings().customAccentColor, 0xFFD4AF37);
    });

    testWidgets('renders sidebar instead of bottom nav on wide screen',
        (tester) async {
      tester.view.physicalSize = const Size(1100, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final ds = await createDatasource(const AudioSettings());

      await tester.pumpWidget(wrapPage(localDb: ds, size: const Size(1100, 900)));
      await tester.pumpAndSettle();

      expect(find.byType(ReaderSidebar), findsOneWidget);
      expect(find.byType(ClayBottomNav), findsNothing);
    });
  });
}
