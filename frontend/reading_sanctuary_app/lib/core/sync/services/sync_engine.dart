import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import '../models/sync_models.dart';
import 'local_storage_db.dart';
import 'sync_api_service.dart';

class SyncEngine extends ChangeNotifier {
  final LocalStorageDb localDb;
  final SyncApiService syncApi;
  final String devicePlatform;
  final Future<void> Function()? onSyncProgress;

  SyncStatus _status = SyncStatus.synced;
  String? _lastErrorMessage;
  bool _isSyncing = false;
  bool _isDisposed = false;
  bool _autoSyncEnabled = true;
  DateTime? _lastAttemptAt;
  int _consecutiveFailures = 0;
  int _libraryRevision = 0;
  int _progressRevision = 0;

  int get libraryRevision => _libraryRevision;
  int get progressRevision => _progressRevision;
  Future<bool>? _activeSyncFuture;
  Timer? _autoSyncTimer;

  SyncStatus get status => _status;
  String? get lastErrorMessage => _lastErrorMessage;
  String? get sanitizedLastError => sanitizeSyncDiagnostic(_lastErrorMessage);
  bool get isSyncing => _isSyncing;
  bool get autoSyncEnabled => _autoSyncEnabled;
  DateTime? get lastAttemptAt => _lastAttemptAt;
  int get consecutiveFailures => _consecutiveFailures;
  Future<bool>? get activeSyncFuture => _activeSyncFuture;
  int get pendingCount => localDb.outboxCount;
  List<SyncConflictItem> get activeConflicts =>
      localDb.getConflicts().where((c) => !c.isResolved).toList();

  /// Redacts tokens, credentials, and connection strings from diagnostic strings.
  static String? sanitizeSyncDiagnostic(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    return trimmed
        .replaceAll(
          RegExp(r'Bearer\s+[A-Za-z0-9\-_\.=]+', caseSensitive: false),
          'Bearer [REDACTED]',
        )
        .replaceAll(
          RegExp(r'\beyJ[A-Za-z0-9\-_]+\.[A-Za-z0-9\-_]+\.[A-Za-z0-9\-_]*'),
          '[JWT_REDACTED]',
        )
        .replaceAll(
          RegExp(r'(postgres(?:ql)?:\/\/)[^\s]+', caseSensitive: false),
          r'$1[REDACTED]',
        )
        .replaceAll(
          RegExp(
            r'((?:password|secret|token|authorization|apikey|api_key)\s*[=:]\s*)[^\s,;]+',
            caseSensitive: false,
          ),
          r'$1[REDACTED]',
        );
  }

  void _safeNotifyListeners() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  SyncEngine({
    required this.localDb,
    required this.syncApi,
    String? platform,
    this.onSyncProgress,
  }) : devicePlatform = platform ?? _resolvePlatform();

  static String _resolvePlatform() {
    if (kIsWeb) return 'WEB';
    if (defaultTargetPlatform == TargetPlatform.android) return 'ANDROID';
    if (defaultTargetPlatform == TargetPlatform.iOS) return 'IOS';
    if (defaultTargetPlatform == TargetPlatform.windows) return 'WINDOWS';
    if (defaultTargetPlatform == TargetPlatform.macOS) return 'MACOS';
    return 'UNKNOWN';
  }

  Future<void> init() async {
    await localDb.init();
    if (localDb.outboxCount > 0) {
      _status = SyncStatus.pendingChanges;
    } else {
      _status = SyncStatus.synced;
    }
    _safeNotifyListeners();
  }

  String generateChangeId() {
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final rand = Random().nextInt(999999);
    return 'c_${timestamp}_$rand';
  }

  Future<String> ensureDeviceId() async {
    final cached = localDb.getDeviceId();
    if (cached != null && cached.isNotEmpty && !cached.startsWith('dev_')) {
      return cached;
    }
    final deviceName = localDb.getDeviceName() ??
        '$devicePlatform Device ${Random().nextInt(9000) + 1000}';
    final registered = await syncApi.registerDevice(
      deviceName: deviceName,
      platform: devicePlatform,
    );
    await localDb.setDeviceId(registered.id);
    await localDb.setDeviceName(registered.deviceName);
    return registered.id;
  }

  Future<void> enqueueChange({
    required String entityType,
    required String entityId,
    required String operation,
    int version = 1,
    int baseVersion = 0,
    required dynamic payload,
  }) async {
    final clientChangeId = generateChangeId();
    final payloadStr = payload is String ? payload : jsonEncode(payload);

    final item = SyncChangeItem(
      clientChangeId: clientChangeId,
      entityType: entityType,
      entityId: entityId,
      operation: operation,
      version: version,
      baseVersion: baseVersion,
      payload: payloadStr,
      changedAt: DateTime.now(),
    );

    await localDb.enqueueOutboxChange(item);

    if (_status != SyncStatus.syncing) {
      _status = SyncStatus.pendingChanges;
      _safeNotifyListeners();
    }
  }

  Future<bool> syncNow() {
    if (_isDisposed) return Future.value(false);
    if (_activeSyncFuture != null) return _activeSyncFuture!;
    final future = _runSyncNow();
    _activeSyncFuture = future;
    future.whenComplete(() {
      if (identical(_activeSyncFuture, future)) {
        _activeSyncFuture = null;
      }
    });
    return future;
  }

  Future<bool> _runSyncNow({bool repairDevice = true}) async {
    if (_isSyncing || _isDisposed) return false;
    _isSyncing = true;
    _lastAttemptAt = DateTime.now();
    _status = SyncStatus.syncing;
    _lastErrorMessage = null;
    _safeNotifyListeners();

    try {
      await localDb.init();
      if (_isDisposed) return false;
      final token = syncApi.tokenProvider();
      if (token == null || token.isEmpty) {
        // In offline or guest state
        _status = localDb.outboxCount > 0
            ? SyncStatus.pendingChanges
            : SyncStatus.offline;
        _isSyncing = false;
        _safeNotifyListeners();
        return false;
      }

      final deviceId = await ensureDeviceId();
      if (_isDisposed) {
        _isSyncing = false;
        return false;
      }

      // 1. Push pending changes
      if (onSyncProgress != null) {
        try {
          await onSyncProgress!();
        } catch (e) {
          debugPrint('SyncEngine reading-progress flush warning: $e');
        }
      }
      final outbox = localDb.getOutboxItems();
      if (outbox.isNotEmpty) {
        final pushResult = await syncApi.push(
          deviceId: deviceId,
          changes: outbox,
        );

        if (pushResult.accepted.isNotEmpty) {
          await localDb.removeOutboxItems(pushResult.accepted);
        }

        for (final conflict in pushResult.conflicts) {
          final original = outbox.firstWhere(
            (o) => o.clientChangeId == conflict.clientChangeId,
            orElse: () => outbox.first,
          );
          final fullConflict = SyncConflictItem(
            clientChangeId: conflict.clientChangeId,
            entityType: conflict.entityType,
            entityId: conflict.entityId,
            reason: conflict.reason,
            serverVersion: conflict.serverVersion,
            serverPayload: conflict.serverPayload,
            localPayload: original.payload,
            message: conflict.message,
          );
          await localDb.addConflict(fullConflict);
          await localDb.removeOutboxItems([conflict.clientChangeId]);
        }
      }

      // 2. Pull remote changes
      int cursor = localDb.getLastSyncCursor();
      bool hasMore = true;
      var libraryChanged = false;
      var progressChanged = false;

      while (hasMore) {
        final pullResult = await syncApi.pull(
          deviceId: deviceId,
          cursor: cursor,
          limit: 100,
        );

        for (final change in pullResult.changes) {
          if (change.entityType == 'BOOK') {
            libraryChanged = true;
          } else if (change.entityType == 'READING_PROGRESS' ||
              change.entityType == 'READING_POSITION') {
            progressChanged = true;
          }
          // Apply change to local entity cache
          localDb.saveOfflineEntity('${change.entityType}:${change.entityId}', {
            'operation': change.operation,
            'version': change.version,
            'payload': change.payload,
            'changedAt': change.changedAt.toIso8601String(),
          });
        }

        cursor = pullResult.nextCursor;
        hasMore = pullResult.hasMore;
      }

      // 3. Acknowledge server cursor
      if (cursor > localDb.getLastSyncCursor()) {
        try {
          await syncApi.acknowledge(deviceId: deviceId, cursor: cursor);
        } catch (e) {
          debugPrint('Cursor acknowledgment warning: $e');
        }
        await localDb.setLastSyncCursor(cursor);
      }

      await localDb.setLastSyncTime(DateTime.now());
      _consecutiveFailures = 0;
      if (libraryChanged) _libraryRevision++;
      if (progressChanged) _progressRevision++;

      if (_isDisposed) {
        _isSyncing = false;
        return false;
      }

      if (localDb.outboxCount > 0) {
        _status = SyncStatus.pendingChanges;
      } else {
        _status = SyncStatus.synced;
      }
      _isSyncing = false;
      _safeNotifyListeners();
      return true;
    } catch (e) {
      var failure = e;
      if (e is SyncDeviceNotFound && repairDevice && !_isDisposed) {
        try {
          await localDb.setDeviceId('');
          await localDb.setLastSyncCursor(0);
          _isSyncing = false;
          return await _runSyncNow(repairDevice: false);
        } catch (repairError) {
          failure = repairError;
        }
      }
      _consecutiveFailures++;
      debugPrint('SyncEngine syncNow error: ${sanitizeSyncDiagnostic(failure.toString())}');
      _lastErrorMessage = sanitizeSyncDiagnostic(failure.toString());
      if (!_isDisposed) {
        _status = localDb.outboxCount > 0
            ? SyncStatus.pendingChanges
            : SyncStatus.error;
      }
      _isSyncing = false;
      _safeNotifyListeners();
      return false;
    }
  }

  Future<void> resolveConflict(
      String clientChangeId, ConflictResolution resolution) async {
    final conflict = localDb
        .getConflicts()
        .firstWhere((c) => c.clientChangeId == clientChangeId);

    switch (resolution) {
      case ConflictResolution.keepLocal:
        // Re-enqueue local payload with baseVersion set to server's version
        if (conflict.localPayload != null) {
          await enqueueChange(
            entityType: conflict.entityType,
            entityId: conflict.entityId,
            operation: 'UPDATE',
            version: conflict.serverVersion + 1,
            baseVersion: conflict.serverVersion,
            payload: conflict.localPayload!,
          );
        }
        await localDb.markConflictResolved(clientChangeId);
        break;

      case ConflictResolution.keepServer:
        // Discard local edits
        await localDb.markConflictResolved(clientChangeId);
        break;

      case ConflictResolution.keepBoth:
        // Create duplicate with note
        if (conflict.localPayload != null) {
          final map =
              jsonDecode(conflict.localPayload!) as Map<String, dynamic>;
          final currentTitle = map['title']?.toString() ?? 'Note';
          map['title'] = '$currentTitle (Conflicting copy)';
          await enqueueChange(
            entityType: conflict.entityType,
            entityId: '${conflict.entityId}_copy',
            operation: 'CREATE',
            version: 1,
            baseVersion: 0,
            payload: map,
          );
        }
        await localDb.markConflictResolved(clientChangeId);
        break;
    }

    _safeNotifyListeners();
    // Trigger sync to upload resolution
    unawaited(syncNow());
  }

  void setAutoSyncEnabled(bool enabled) {
    _autoSyncEnabled = enabled;
    if (enabled) {
      startAutoSync();
    } else {
      stopAutoSync();
    }
    _safeNotifyListeners();
  }

  Map<String, dynamic> buildDiagnostics({required bool isAuthenticated}) {
    final lastSuccess = localDb.getLastSyncTime();
    return <String, dynamic>{
      'architecture': 'Flutter -> Railway API -> Neon PostgreSQL',
      'platform': devicePlatform,
      'authenticated': isAuthenticated,
      'status': _status.name,
      'autoSyncEnabled': _autoSyncEnabled,
      'pendingOutbox': pendingCount,
      'unresolvedConflicts': activeConflicts.length,
      'cursor': localDb.getLastSyncCursor(),
      'lastSuccessAt': lastSuccess?.toIso8601String(),
      'lastAttemptAt': _lastAttemptAt?.toIso8601String(),
      'consecutiveFailures': _consecutiveFailures,
      'lastError': sanitizedLastError,
    };
  }

  void startAutoSync({Duration interval = const Duration(minutes: 5)}) {
    _autoSyncEnabled = true;
    _autoSyncTimer?.cancel();
    _autoSyncTimer = Timer.periodic(interval, (_) => syncNow());
  }

  void stopAutoSync() {
    _autoSyncEnabled = false;
    _autoSyncTimer?.cancel();
    _autoSyncTimer = null;
  }

  @override
  void dispose() {
    _isDisposed = true;
    stopAutoSync();
    super.dispose();
  }
}
