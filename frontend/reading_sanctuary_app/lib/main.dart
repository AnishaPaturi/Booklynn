import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'app/app.dart';
import 'core/rendering3d/render_preference.dart';
import 'features/audiobook/services/launcher_playback.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  ErrorWidget.builder = (details) {
    return const Material(
      color: Colors.white,
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Booklynn could not display this screen. Please restart the app.',
            textDirection: TextDirection.ltr,
          ),
        ),
      ),
    );
  };

  var stage = 'environment';
  try {
    try {
      await dotenv.load(fileName: '.env').timeout(const Duration(seconds: 10));
    } catch (error) {
      debugPrint('Booklynn environment initialization: ${error.runtimeType}');
      dotenv.testLoad(fileInput: '');
    }

    try {
      await RenderPreference.load().timeout(const Duration(seconds: 2));
    } catch (_) {
      // Default rendering works without device preferences.
    }

    stage = 'providers';
    final container = ProviderContainer();
    stage = 'launcher playback';
    try {
      installLauncherPlayback(container);
    } catch (error) {
      debugPrint('Booklynn launcher initialization: ${error.runtimeType}');
    }
    stage = 'application';
    runApp(UncontrolledProviderScope(
      container: container,
      child: const ReadingSanctuaryApp(),
    ));
  } catch (error, stack) {
    FlutterError.reportError(FlutterErrorDetails(
      exception: error,
      stack: stack,
      library: 'Booklynn startup',
    ));
    runApp(MaterialApp(
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Booklynn could not start.\\nStage: $stage\\n'
                'Error: ${error.runtimeType}\\nPlease restart the app.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    ));
  }
}
