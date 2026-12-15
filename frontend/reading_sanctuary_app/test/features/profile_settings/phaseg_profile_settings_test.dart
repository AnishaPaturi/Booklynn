import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/app/theme/app_theme.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/core/preferences/booklynn_preferences.dart';
import 'package:reading_sanctuary_app/core/profile3d/profile_notification_scene_controllers.dart';
import 'package:reading_sanctuary_app/core/rendering3d/quality_config.dart';
import 'package:reading_sanctuary_app/core/rendering3d/sanctuary_backend.dart';
import 'package:reading_sanctuary_app/core/rendering3d/sanctuary_viewport.dart';
import 'package:reading_sanctuary_app/core/sync/models/sync_models.dart';
import 'package:reading_sanctuary_app/core/sync/presentation/screens/sync_settings_screen.dart';
import 'package:reading_sanctuary_app/core/sync/providers/sync_providers.dart';
import 'package:reading_sanctuary_app/core/sync/services/local_storage_db.dart';
import 'package:reading_sanctuary_app/core/sync/services/sync_api_service.dart';
import 'package:reading_sanctuary_app/core/sync/services/sync_engine.dart';
import 'package:reading_sanctuary_app/features/help/presentation/screens/help_screen.dart';
import 'package:reading_sanctuary_app/features/notifications/booklynn_notifications.dart';
import 'package:reading_sanctuary_app/features/notifications/notification_models.dart';
import 'package:reading_sanctuary_app/features/notifications/notification_service.dart';
import 'package:reading_sanctuary_app/features/profile/presentation/screens/profile_screen.dart';
import 'package:reading_sanctuary_app/features/settings/presentation/screens/settings_screen.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingEngineHandle implements SanctuaryEngineHandle {
  final List<({SanctuarySceneId scene, Map<String, dynamic>? sceneData})> loads =
      [];
  final List<({String method, Map<String, dynamic>? payload})> commands = [];
  SanctuaryEngineEventCallback? _onEvent;

  void attach(SanctuaryEngineEventCallback onEvent) {
    _onEvent = onEvent;
  }

  void emitEvent(String event, [Map<String, dynamic> payload = const {}]) {
    _onEvent?.call(event, payload);
  }

  @override
  Future<void> loadScene(
    SanctuarySceneId scene, {
    required bool isDark,
    required RenderQualityConfig quality,
    int initialStep = 0,
    Map<String, dynamic>? sceneData,
  }) async {
    loads.add((scene: scene, sceneData: sceneData));
    scheduleMicrotask(() => _onEvent?.call('ready', {'scene': scene.name}));
  }

  @override
  Future<void> setStep(int step) async {}

  @override
  Future<void> sendDrag(double dx, double dy) async {}

  @override
  Future<void> pickNormalized(double normX, double normY) async {}

  @override
  Future<void> sendCommand(
    String method, [
    Map<String, dynamic>? payload,
  ]) async {
    commands.add((method: method, payload: payload));
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> dispose() async {}
}

class _FakeSanctuary3DBackend implements Sanctuary3DBackend {
  final _RecordingEngineHandle handle = _RecordingEngineHandle();

  @override
  Future<SanctuaryEngineHandle?> createHandle() async => handle;

  @override
  Widget buildEngineWidget(
    SanctuaryEngineHandle handle, {
    required SanctuaryEngineEventCallback onEvent,
    required ValueChanged<Object> onError,
  }) {
    if (handle is _RecordingEngineHandle) {
      handle.attach(onEvent);
    }
    return const SizedBox.expand(key: ValueKey('fake-3d-engine-surface'));
  }
}

class _FakeSyncApiService extends SyncApiService {
  _FakeSyncApiService()
      : super(
          baseUrl: 'http://localhost',
          tokenProvider: () => null as String?,
        );

  @override
  Future<List<SyncDeviceModel>> listDevices() async => const [];

  @override
  Future<SyncDeviceModel> registerDevice({
    required String deviceName,
    required String platform,
  }) async =>
      const SyncDeviceModel(
        id: 'dev-test-1',
        deviceName: 'Test Device',
        platform: 'ANDROID',
      );
}

class _FakeNotificationsApiClient extends ApiClient {
  _FakeNotificationsApiClient()
      : super(
          baseUrl: 'http://localhost',
          tokenProvider: () => null as String?,
        );

  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    if (path == '/notifications/preferences') {
      return const NotificationPreferences().toJson();
    }
    if (path == '/notifications') {
      return const {'items': []};
    }
    return const {};
  }

  @override
  Future<dynamic> post(
    String path, {
    dynamic body,
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    if (path == '/notifications/evaluate') {
      return {
        'items': [
          {
            'id': '00000000-0000-4000-8000-000000000001',
            'category': 'MILESTONES',
            'kind': 'BOOK_MILESTONE',
            'title': '10 Books Completed',
            'body': 'You unlocked Grand Archivist status.',
            'actionRoute': '/statistics',
            'read': false,
            'createdAt': DateTime.now().toUtc().toIso8601String(),
          }
        ],
      };
    }
    return const {};
  }
}

Future<void> _pumpBounded(WidgetTester tester, [int frames = 6]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Sanctuary3DRenderRuntime.renderPreferences.value =
        const DeviceRenderPreferences();
  });

  tearDown(() {
    Sanctuary3DRenderRuntime.backend = const ThreeJsWebViewBackend();
    Sanctuary3DRenderRuntime.forceFallbackInTests = false;
    Sanctuary3DRenderRuntime.renderPreferences.value =
        const DeviceRenderPreferences();
  });

  group('Phase G Central Preferences & 3D Quality', () {
    test('DeviceRenderPreferences clamps values and resolves battery saver', () {
      final parsed = DeviceRenderPreferences.fromJson({
        'qualityMode': 'high',
        'maxFps': 15,
        'cacheLimitMb': 99999,
        'unknownKey': 'ignored',
      });
      expect(parsed.qualityMode, RenderQualityMode.high);
      expect(parsed.maxFps, 30);
      expect(parsed.cacheLimitMb, 2048);

      final batteryQuality = RenderQualityConfig.fromPreferences(
        parsed.copyWith(batterySaver3D: true),
      );
      expect(batteryQuality.tier, RenderQualityTier.powerSaver);
      expect(batteryQuality.targetFps, 30);
      expect(batteryQuality.shadowsEnabled, isFalse);
      expect(batteryQuality.fxaaEnabled, isFalse);
      expect(batteryQuality.pixelRatioCap, 1.0);
    });

    test('AccountExperiencePreferences migrates cleanly and stays isolated per user',
        () async {
      final parsed = AccountExperiencePreferences.fromJson({
        'themeChoice': 'dark',
        'readerFontScale': 4.5,
        'defaultReaderEnvironment': 'invalid_env',
        'bookshelfMaterial': 'walnut',
      });
      expect(parsed.themeChoice, AppThemeChoice.dark);
      expect(parsed.readerFontScale, 1.6);
      expect(parsed.defaultReaderEnvironment, 'cozyDesk');
      expect(parsed.bookshelfMaterial, 'walnut');

      // Storage-level isolation: scoped preference keys differ per account, so
      // one user's persisted settings never leak into another's storage keys.
      final prefs = await SharedPreferences.getInstance();
      final storeA = AccountPreferences(prefs, 'user-alpha', scoped: true);
      final storeB = AccountPreferences(prefs, 'user-beta', scoped: true);
      await storeA.setString(
        'experience_preferences_v1',
        '{"themeChoice":"dark"}',
      );
      expect(storeB.getString('experience_preferences_v1'), isNull);

      // In-memory notifier state is per instance and follows its account id.
      final containerA = ProviderContainer(
        overrides: [
          accountPreferencesStateProvider.overrideWith(
            (ref) => AccountExperiencePreferencesNotifier(ref, userId: 'user-alpha'),
          ),
        ],
      );
      addTearDown(containerA.dispose);
      final acctA = containerA.read(accountPreferencesStateProvider.notifier);
      await acctA.setProfileLighting(ProfileLightingPreset.evening);
      expect(acctA.state.profileLighting, ProfileLightingPreset.evening);

      final containerB = ProviderContainer(
        overrides: [
          accountPreferencesStateProvider.overrideWith(
            (ref) => AccountExperiencePreferencesNotifier(ref, userId: 'user-beta'),
          ),
        ],
      );
      addTearDown(containerB.dispose);
      final acctB = containerB.read(accountPreferencesStateProvider.notifier);
      expect(acctB.state.profileLighting, ProfileLightingPreset.warmLamp);
    });

    testWidgets('SanctuaryViewport pushes live setQuality when preferences update',
        (tester) async {
      final fakeBackend = _FakeSanctuary3DBackend();
      Sanctuary3DRenderRuntime.backend = fakeBackend;

      final controller = ProfileSanctuarySceneController(
        displayName: 'Anisha',
        rankLabel: 'Grand Archivist',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SanctuaryViewport(
              controller: controller,
              fallbackBuilder: (_, __) => const Text('Fallback'),
            ),
          ),
        ),
      );
      await _pumpBounded(tester);

      expect(fakeBackend.handle.loads, isNotEmpty);
      expect(
        fakeBackend.handle.loads.first.scene,
        SanctuarySceneId.profileSanctuary,
      );

      Sanctuary3DRenderRuntime.renderPreferences.value =
          const DeviceRenderPreferences(
        qualityMode: RenderQualityMode.low,
        maxFps: 30,
        shadowsEnabled: false,
        batterySaver3D: true,
      );
      await _pumpBounded(tester, 3);

      final setQualityCalls = fakeBackend.handle.commands
          .where((c) => c.method == 'setQuality')
          .toList();
      expect(setQualityCalls, isNotEmpty);
      expect(setQualityCalls.last.payload?['targetFps'], 30);
      expect(setQualityCalls.last.payload?['shadows'], isFalse);
    });
  });

  group('Phase G Security & Diagnostic Redaction', () {
    test('SyncEngine redacts JWTs, Bearer headers, and Postgres URIs', () {
      final redacted = SyncEngine.sanitizeSyncDiagnostic(
        'Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.abc.def '
        'postgres://user:secretpass@neon.tech/booklynn token=mysecret123',
      );
      expect(redacted, isNotNull);
      expect(redacted!, isNot(contains('eyJhbGciOi')));
      expect(redacted, isNot(contains('secretpass')));
      expect(redacted, isNot(contains('mysecret123')));
      expect(redacted, contains('[REDACTED]'));
    });

    test('BooklynnNotificationItem.sanitizeActionRoute blocks unsafe URLs', () {
      expect(
        BooklynnNotificationItem.sanitizeActionRoute('/book/abc-123'),
        '/book/abc-123',
      );
      expect(
        BooklynnNotificationItem.sanitizeActionRoute('/statistics/wrap-up?year=2025'),
        '/statistics/wrap-up?year=2025',
      );
      expect(
        BooklynnNotificationItem.sanitizeActionRoute('https://evil.example/phish'),
        isNull,
      );
      expect(
        BooklynnNotificationItem.sanitizeActionRoute('//evil.example/open'),
        isNull,
      );
      expect(
        BooklynnNotificationItem.sanitizeActionRoute('/book/../secret'),
        isNull,
      );
    });
  });

  group('Phase G Screens 48..52', () {
    testWidgets('Screen 48 ProfileScreen boots 3D sanctuary & handles camera preset',
        (tester) async {
      final fakeBackend = _FakeSanctuary3DBackend();
      Sanctuary3DRenderRuntime.backend = fakeBackend;

      final sampleBook = Book(
        id: 'book-48',
        title: 'The Secret Garden',
        author: 'Frances Hodgson Burnett',
        genre: 'Classics',
        description: 'A restored walled garden.',
        status: ReadingStatus.completed,
        progress: 1.0,
        pages: 288,
        formats: const [BookFormat.ebook],
        coverColors: const [Color(0xFF5D429E)],
        addedAt: DateTime(2025, 1, 10),
        completionDate: DateTime(2025, 2, 1),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            booksProvider.overrideWith(() => _StubBooksNotifier([sampleBook])),
          ],
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await _pumpBounded(tester);

      expect(find.text('Personal 3D Study'), findsOneWidget);
      expect(
        fakeBackend.handle.loads
            .any((l) => l.scene == SanctuarySceneId.profileSanctuary),
        isTrue,
      );

      await tester.tap(find.text('Featured Shelf'));
      await _pumpBounded(tester, 3);
      expect(
        fakeBackend.handle.commands.any((c) => c.method == 'setCameraPreset'),
        isTrue,
      );
    });

    testWidgets(
        'Screen 49 SettingsScreen wires live Night Mode, 3D Quality, Search & non-destructive reset',
        (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      late ProviderContainer captured;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            booksProvider.overrideWith(() => _StubBooksNotifier(const [])),
          ],
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) {
                captured = ProviderScope.containerOf(context);
                return const SettingsScreen();
              },
            ),
          ),
        ),
      );
      await _pumpBounded(tester);

      expect(find.text('3D Rendering & Performance'), findsOneWidget);
      expect(find.text('Accessibility & Motion'), findsOneWidget);

      await tester.tap(find.text('High (Maximum Detail)'));
      await _pumpBounded(tester, 2);
      expect(
        captured.read(devicePreferencesProvider).qualityMode,
        RenderQualityMode.high,
      );

      // Search filters down cleanly
      await tester.enterText(find.byType(TextField), 'shadows');
      await _pumpBounded(tester, 2);
      expect(find.text('Dynamic 3D Shadows'), findsOneWidget);
      expect(find.text('Account & Privacy'), findsNothing);

      // Clear search and test real Night Mode on Tab 1
      await tester.enterText(find.byType(TextField), '');
      await _pumpBounded(tester, 2);
      await tester.tap(find.text('Preferences & Support'));
      await _pumpBounded(tester);

      expect(captured.read(themeProvider), AppThemeChoice.parchment);
      await tester.tap(find.textContaining('Night'));
      await _pumpBounded(tester, 3);
      expect(captured.read(themeProvider), AppThemeChoice.dark);

      expect(
        captured.read(accountPreferencesStateProvider).autoSyncEnabled,
        isTrue,
      );
      await tester.tap(find.textContaining('Automatic'));
      await _pumpBounded(tester, 3);
      expect(
        captured.read(accountPreferencesStateProvider).autoSyncEnabled,
        isFalse,
      );
    });

    testWidgets('Screen 50 SyncSettingsScreen shows honest state without secrets',
        (tester) async {
      final db = LocalStorageDb(
        preferences: () => AccountPreferences.forAccount(null),
      );
      await db.init();
      final engine = SyncEngine(
        localDb: db,
        syncApi: _FakeSyncApiService(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStorageDbProvider.overrideWithValue(db),
            syncEngineProvider.overrideWith((_) => engine),
            syncApiServiceProvider.overrideWithValue(_FakeSyncApiService()),
          ],
          child: const MaterialApp(home: SyncSettingsScreen()),
        ),
      );
      await _pumpBounded(tester);

      expect(
        find.text('Flutter App -> Railway API -> Neon PostgreSQL'),
        findsOneWidget,
      );
      expect(find.text('Sign In Required for Cloud Sync'), findsOneWidget);
      expect(find.text('Never synchronized on this device'), findsOneWidget);
      expect(find.text('Copy Redacted Diagnostics'), findsOneWidget);
    });

    testWidgets('Screen 51 NotificationsScreen mounts 3D Correspondence Desk',
        (tester) async {
      final fakeBackend = _FakeSanctuary3DBackend();
      Sanctuary3DRenderRuntime.backend = fakeBackend;

      final api = _FakeNotificationsApiClient();
      final controller = BooklynnNotificationsController(
        api: api,
        userId: 'user-51',
        token: 'jwt-51',
      );
      await tester.runAsync(() => controller.refresh(evaluate: true));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            notificationsControllerProvider.overrideWith((_) => controller),
          ],
          child: const MaterialApp(home: NotificationsScreen()),
        ),
      );
      await _pumpBounded(tester);

      expect(find.text('Correspondence Desk'), findsOneWidget);
      expect(
        fakeBackend.handle.loads
            .any((l) => l.scene == SanctuarySceneId.correspondenceDesk),
        isTrue,
      );
      expect(find.text('10 Books Completed'), findsOneWidget);
    });

    testWidgets('Screen 52 HelpScreen renders accurate guides & searches topics',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: HelpScreen()),
      );
      await _pumpBounded(tester);

      expect(
        find.textContaining('Version 0.1.0 (Build 4012)'),
        findsOneWidget,
      );
      expect(find.textContaining('support@readingsanctuary.com'), findsNothing);

      await tester.enterText(find.byType(TextField), 'AltStore');
      await _pumpBounded(tester, 2);
      expect(
        find.textContaining('sideloaded builds (AltStore)'),
        findsOneWidget,
      );
      expect(find.text('What can I do inside Booklynn?'), findsNothing);
    });
  });
}

class _StubBooksNotifier extends BooksNotifier {
  _StubBooksNotifier(this._books);
  final List<Book> _books;

  @override
  Future<List<Book>> build() async => _books;
}
