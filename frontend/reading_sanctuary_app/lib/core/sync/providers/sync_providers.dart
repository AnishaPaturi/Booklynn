import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../account_preferences.dart';
import '../models/sync_models.dart';
import '../services/local_storage_db.dart';
import '../services/sync_api_service.dart';
import '../services/sync_engine.dart';
import '../../../features/cloud_storage/data/services/cloud_storage_api_service.dart';
import '../../../features/offline/services/download_manager.dart';
import '../../../features/offline/services/offline_tts_cache_service.dart';
import '../../../features/reader/presentation/providers/reader_provider.dart';
import '../../../features/reader/presentation/providers/reading_progress_provider.dart';

final localStorageDbProvider = Provider<LocalStorageDb>((ref) {
  final owner = ref.watch(authNotifierProvider.select((state) => state.user?.id));
  final db = LocalStorageDb(preferences: () => AccountPreferences.forAccount(owner));
  db.init();
  return db;
});

final cloudStorageApiServiceProvider = Provider<CloudStorageApiService>((ref) {
  final token = ref.watch(authTokenProvider);
  return CloudStorageApiService(
    tokenProvider: () => token,
  );
});

final downloadManagerProvider = ChangeNotifierProvider<DownloadManager>((ref) {
  final db = ref.watch(localStorageDbProvider);
  final api = ref.watch(cloudStorageApiServiceProvider);
  final manager = DownloadManager(localDb: db, storageApi: api);
  manager.init();
  return manager;
});

final offlineTtsCacheServiceProvider = Provider<OfflineTtsCacheService>((ref) {
  return OfflineTtsCacheService();
});

final syncApiServiceProvider = Provider<SyncApiService>((ref) {
  final token = ref.watch(authTokenProvider);
  return SyncApiService(
    tokenProvider: () => token,
  );
});

final syncEngineProvider = ChangeNotifierProvider<SyncEngine>((ref) {
  final db = ref.watch(localStorageDbProvider);
  final api = ref.watch(syncApiServiceProvider);
  final progressRepo = ref.watch(readingProgressRepositoryProvider);
  final engine = SyncEngine(
    localDb: db,
    syncApi: api,
    onSyncProgress: progressRepo.syncPendingRecords,
  );
  engine.init().then((_) => engine.syncNow());
  engine.startAutoSync();
  return engine;
});

final syncStatusProvider = Provider<SyncStatus>((ref) {
  final engine = ref.watch(syncEngineProvider);
  return engine.status;
});

final pendingSyncCountProvider = Provider<int>((ref) {
  final engine = ref.watch(syncEngineProvider);
  return engine.pendingCount;
});

final syncConflictsProvider = Provider<List<SyncConflictItem>>((ref) {
  final engine = ref.watch(syncEngineProvider);
  return engine.activeConflicts;
});
