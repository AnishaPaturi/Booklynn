import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'app/app.dart';
import 'features/audiobook/services/launcher_playback.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.iOS &&
          defaultTargetPlatform != TargetPlatform.android)) {
    runApp(const MaterialApp(
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Open Booklynn on your iPhone or Android device to access your library.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    ));
    return;
  }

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

    stage = 'providers';
    final container = ProviderContainer();
    stage = 'application';
    runApp(UncontrolledProviderScope(
      container: container,
      child: const ReadingSanctuaryApp(),
    ));
    // Render the first frame before initializing the audio/widget bridge.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        installLauncherPlayback(container);
      } catch (error) {
        debugPrint('Booklynn launcher initialization: ${error.runtimeType}');
      }
    });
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
