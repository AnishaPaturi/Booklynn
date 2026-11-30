import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/sync/providers/sync_providers.dart';
import '../../shared/services/providers.dart';
import '../audiobook/presentation/widgets/mini_audio_player.dart';
import '../home/presentation/providers/home_reading_progress_provider.dart';
import '../reader/data/reading_progress_sync_service.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(readingProgressSyncServiceProvider).syncPending());
      unawaited(ref.read(syncEngineProvider.notifier).syncNow());
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(readingProgressSyncServiceProvider);
    ref.listen(syncEngineProvider.select((e) => e.libraryRevision),
        (prev, next) {
      if (prev != null && next > prev) {
        ref.invalidate(booksProvider);
      }
    });
    ref.listen(syncEngineProvider.select((e) => e.progressRevision),
        (prev, next) {
      if (prev != null && next > prev) {
        ref.invalidate(homeReadingProgressProvider);
        ref.invalidate(booksProvider);
      }
    });
    return Scaffold(
      backgroundColor: const Color(0xFFF4F0FB),
      body: Column(
        children: [
          Expanded(child: widget.child),
          const MiniAudioPlayer(),
        ],
      ),
    );
  }
}
