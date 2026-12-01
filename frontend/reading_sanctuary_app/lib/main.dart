import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'app/app.dart';
import 'features/audiobook/services/launcher_playback.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load environment variables before starting the application.
  await dotenv.load(fileName: '.env');

  final container = ProviderContainer();
  installLauncherPlayback(container);
  runApp(UncontrolledProviderScope(
    container: container,
    child: const ReadingSanctuaryApp(),
  ));
}
