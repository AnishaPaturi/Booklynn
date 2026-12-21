import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/presentation/screens/voice_recorder_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory docs;
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  setUp(() async {
    docs = await Directory.systemTemp.createTemp('voice_fixture');
    await File('${docs.path}/recording.wav').writeAsBytes([1, 2, 3]);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(paths, (_) async => docs.path);
  });
  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(paths, null);
    await docs.delete(recursive: true);
  });
  testWidgets('saved timestamps use the device time zone and clock format',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(500, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const widgets = MethodChannel('booklynn/launcher_widgets');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        widgets,
        (call) async => jsonEncode([
              {
                'accountId': 'signed-out',
                'path': '/tmp/timestamp.wav',
                'text': 'Saved transcript',
                'date': '2026-12-02T11:15:00+05:30',
              },
            ]));
    addTearDown(() => messenger.setMockMethodCallHandler(widgets, null));
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
      home: const VoiceRecorderScreen(),
    ));
    await tester.pumpAndSettle();

    final local = DateTime.utc(2026, 12, 2, 5, 45).toLocal();
    final context = tester.element(find.byType(VoiceRecorderScreen));
    final l10n = MaterialLocalizations.of(context);
    final time = l10n.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: true,
    );
    expect(
        find.text('${l10n.formatMediumDate(local)} · $time'), findsOneWidget);
  });

  testWidgets('recorder opens the sidebar and system Back goes Home',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final router = GoRouter(
      initialLocation: '/library',
      routes: [
        ShellRoute(
          builder: (context, state, child) => Scaffold(
            drawer: const Drawer(child: Text('Sidebar destinations')),
            body: child,
          ),
          routes: [
            GoRoute(
                path: '/home',
                builder: (_, __) => const Scaffold(body: Text('Home page'))),
            GoRoute(
                path: '/library',
                builder: (_, __) => const Scaffold(body: Text('Library page'))),
            GoRoute(
                path: '/voice-recorder',
                builder: (_, __) => const VoiceRecorderScreen()),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/voice-recorder');
    await tester.pumpAndSettle();

    expect(find.byType(BackButton), findsNothing);
    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    expect(find.text('Sidebar destinations'), findsOneWidget);
    tester.state<ScaffoldState>(find.byType(Scaffold).first).closeDrawer();
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Home page'), findsOneWidget);
    expect(find.text('Library page'), findsNothing);
  });

  testWidgets('top-right controls pause and resume the same recording',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.platformDispatcher.nativeSpellCheckServiceDefinedTestValue = true;
    addTearDown(() => tester
        .platformDispatcher.nativeSpellCheckServiceDefinedTestValue = false);
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <String>[];
    String? sharedText;
    String? copiedText;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copiedText = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    const recorder = MethodChannel('booklynn/voice_recorder');
    const permissions =
        MethodChannel('flutter.baseflow.com/permissions/methods');
    messenger.setMockMethodCallHandler(permissions, (call) async => {7: 1});
    messenger.setMockMethodCallHandler(recorder, (call) async {
      calls.add(call.method);
      if (call.method == 'shareTranscript') {
        sharedText = (call.arguments as Map)['text'] as String;
      }
      return call.method == 'stop'
          ? {'path': '${docs.path}/recording.wav', 'text': 'i definately cant'}
          : null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(permissions, null);
      messenger.setMockMethodCallHandler(recorder, null);
    });

    await tester.pumpWidget(const MaterialApp(home: VoiceRecorderScreen()));
    await tester.pumpAndSettle();
    final recordButton = find.text('Record');
    expect(recordButton, findsOneWidget);
    expect(tester.getCenter(recordButton).dx,
        greaterThan(tester.getCenter(find.text('Voice Recorder')).dx));
    expect(tester.getCenter(recordButton).dy,
        lessThan(tester.getCenter(find.text('Saved recordings')).dy));
    await tester.tap(find.text('Record'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Pause recording'));
    await tester.pumpAndSettle();
    expect(find.text('Recording paused'), findsOneWidget);
    await tester.tap(find.byTooltip('Resume recording'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Stop and save'));
    await tester.pump();
    for (var attempt = 0;
        attempt < 100 &&
            find.byType(LinearProgressIndicator).evaluate().isNotEmpty;
        attempt++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(calls, ['start', 'pause', 'resume', 'stop']);
    final rows = (await SharedPreferences.getInstance())
        .getStringList('booklynn_voice_recordings_v1')!;
    expect(jsonDecode(rows.single)['text'], "I definitely can't.");
    expect(int.parse(jsonDecode(rows.single)['durationMs'] as String),
        isNonNegative);
    await tester.tap(find.byTooltip('Edit transcript'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.spellCheckConfiguration?.spellCheckEnabled, isTrue);
    await tester.enterText(find.byType(TextField), 'Edited transcript.');
    await tester.tap(find.text('Save edits'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Edited transcript.'), findsWidgets);
    await tester.tap(find.byTooltip('Copy transcript'));
    await tester.pumpAndSettle();
    expect(copiedText, 'Edited transcript.');
    await tester.tap(find.byTooltip('Share transcript'));
    await tester.pumpAndSettle();
    expect(sharedText, 'Edited transcript.');
  });

  testWidgets(
      'autoStartDictation from widget starts dictation, saves in app, and syncs widget transcript',
      variant: TargetPlatformVariant.only(TargetPlatform.iOS), (tester) async {
    SharedPreferences.setMockInitialValues({});
    final messenger = tester.binding.defaultBinaryMessenger;
    final recorderCalls = <String>[];
    String? syncedWidgetTranscript;

    const recorder = MethodChannel('booklynn/voice_recorder');
    const widgets = MethodChannel('booklynn/launcher_widgets');
    const permissions =
        MethodChannel('flutter.baseflow.com/permissions/methods');

    messenger.setMockMethodCallHandler(permissions, (call) async => {7: 1});
    messenger.setMockMethodCallHandler(widgets, (call) async {
      if (call.method == 'widgetRecordings') return '[]';
      if (call.method == 'latestTranscript') {
        syncedWidgetTranscript = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(recorder, (call) async {
      recorderCalls.add(call.method);
      if (call.method == 'stop') {
        return {'path': '${docs.path}/recording.wav', 'text': 'hello booklynn'};
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(permissions, null);
      messenger.setMockMethodCallHandler(widgets, null);
      messenger.setMockMethodCallHandler(recorder, null);
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: VoiceRecorderScreen(
          autoStartDictation: true,
          dictateKey: '1',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(recorderCalls, ['start']);
    expect(find.text('Live transcript'), findsOneWidget);

    await tester.tap(find.byTooltip('Stop and save'));
    await tester.pump();
    for (var attempt = 0;
        attempt < 100 &&
            find.byType(LinearProgressIndicator).evaluate().isNotEmpty;
        attempt++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(recorderCalls, ['start', 'stop']);
    expect(find.text('Hello booklynn.'), findsOneWidget);
    expect(syncedWidgetTranscript, 'Hello booklynn.');
    final rows = (await SharedPreferences.getInstance())
        .getStringList('booklynn_voice_recordings_v1')!;
    final saved = File(jsonDecode(rows.single)['path'] as String);
    expect(
        saved.path, contains('booklynn-accounts/signed-out/voice-recordings'));
    expect(saved.readAsBytesSync(), [1, 2, 3]);
    expect(jsonDecode(rows.single)['text'], 'Hello booklynn.');
  });
}
