import 'dart:async';

import '../../features/notifications/notification_models.dart';
import '../bookshelf3d/virtual_book_spec.dart';
import '../preferences/booklynn_preferences.dart';
import '../rendering3d/sanctuary_backend.dart';
import '../rendering3d/sanctuary_viewport.dart';

typedef Profile3DPickCallback = void Function(Map<String, dynamic> payload);

/// Shared Three.js controller for Screen 48 (`/profile` — Personal Study).
class ProfileSanctuarySceneController extends SanctuarySceneController {
  ProfileSanctuarySceneController({
    required this.displayName,
    required this.rankLabel,
    this.avatarBase64,
    this.books = const <VirtualBookSpec>[],
    this.completedBooks = 0,
    this.currentStreakDays = 0,
    this.lightingPreset = ProfileLightingPreset.warmLamp,
    this.studyTheme = ProfileStudyTheme.oakStudy,
    this.cameraPreset = ProfileCameraPreset.overview,
    this.onPick,
  });

  String displayName;
  String rankLabel;
  String? avatarBase64;
  List<VirtualBookSpec> books;
  int completedBooks;
  int currentStreakDays;
  ProfileLightingPreset lightingPreset;
  ProfileStudyTheme studyTheme;
  ProfileCameraPreset cameraPreset;
  final Profile3DPickCallback? onPick;

  SanctuarySceneContext? _context;

  @override
  SanctuarySceneId get sceneId => SanctuarySceneId.profileSanctuary;

  Map<String, dynamic> _serializePayload({required bool isDark}) =>
      <String, dynamic>{
        'isDark': isDark,
        'displayName': displayName,
        'rankLabel': rankLabel,
        'avatarBase64': avatarBase64,
        'completedBooks': completedBooks,
        'currentStreakDays': currentStreakDays,
        'lightingPreset': lightingPreset.name,
        'studyTheme': studyTheme.name,
        'cameraPreset': cameraPreset.name,
        'books': books
            .take(6)
            .map((b) => <String, dynamic>{
                  'bookId': b.bookId,
                  'title': b.title,
                  'author': b.author,
                  'frontColorHex': b.frontColorHex,
                  'spineColorHex': b.spineColorHex,
                  'foilColorHex': b.foilColorHex,
                  'spineDarkText': b.spineDarkText,
                  'widthM': b.widthM,
                  'heightM': b.heightM,
                  'thicknessM': b.thicknessM,
                })
            .toList(growable: false),
      };

  @override
  Map<String, dynamic>? buildScenePayload(SanctuarySceneContext context) =>
      _serializePayload(isDark: context.isDark);

  @override
  Future<void> onBuildScene(SanctuarySceneContext context) async {
    _context = context;
  }

  Future<void> updateScene({
    required String displayName,
    required String rankLabel,
    String? avatarBase64,
    required List<VirtualBookSpec> books,
    required int completedBooks,
    required int currentStreakDays,
    required ProfileLightingPreset lightingPreset,
    required ProfileStudyTheme studyTheme,
    required ProfileCameraPreset cameraPreset,
  }) async {
    this.displayName = displayName;
    this.rankLabel = rankLabel;
    this.avatarBase64 = avatarBase64;
    this.books = books;
    this.completedBooks = completedBooks;
    this.currentStreakDays = currentStreakDays;
    this.lightingPreset = lightingPreset;
    this.studyTheme = studyTheme;
    this.cameraPreset = cameraPreset;
    final ctx = _context;
    if (ctx == null) return;
    await ctx.engine.sendCommand(
      'setSceneData',
      _serializePayload(isDark: ctx.isDark),
    );
  }

  Future<void> setCameraPreset(ProfileCameraPreset preset) async {
    cameraPreset = preset;
    final ctx = _context;
    if (ctx == null) return;
    await ctx.engine.sendCommand('setCameraPreset', {'preset': preset.name});
  }

  Future<void> toggleLamp() async {
    final ctx = _context;
    if (ctx == null) return;
    await ctx.engine.sendCommand('toggleLamp');
  }

  Future<void> resetCamera() async {
    cameraPreset = ProfileCameraPreset.overview;
    final ctx = _context;
    if (ctx == null) return;
    await ctx.engine.sendCommand('resetCamera');
  }

  @override
  void onPickEvent(
    SanctuarySceneContext context,
    Map<String, dynamic> payload,
  ) {
    onPick?.call(payload);
  }

  @override
  void onDispose() {
    _context = null;
  }
}

/// Shared Three.js controller for Screen 51 (`/notifications` — Correspondence Desk).
class CorrespondenceDeskSceneController extends SanctuarySceneController {
  CorrespondenceDeskSceneController({
    this.items = const <BooklynnNotificationItem>[],
    this.selectedNotificationId,
    this.onPick,
  });

  List<BooklynnNotificationItem> items;
  String? selectedNotificationId;
  final Profile3DPickCallback? onPick;

  SanctuarySceneContext? _context;

  @override
  SanctuarySceneId get sceneId => SanctuarySceneId.correspondenceDesk;

  Map<String, dynamic> _serializePayload({required bool isDark}) =>
      <String, dynamic>{
        'isDark': isDark,
        'selectedId': selectedNotificationId,
        'items': items
            .take(7)
            .map((item) => <String, dynamic>{
                  'id': item.id,
                  'category': item.category.localKey,
                  'kind': item.kind,
                  'title': item.title,
                  'read': item.read,
                })
            .toList(growable: false),
      };

  @override
  Map<String, dynamic>? buildScenePayload(SanctuarySceneContext context) =>
      _serializePayload(isDark: context.isDark);

  @override
  Future<void> onBuildScene(SanctuarySceneContext context) async {
    _context = context;
  }

  Future<void> updateNotifications(
    List<BooklynnNotificationItem> items, {
    String? selectedId,
  }) async {
    this.items = items;
    selectedNotificationId = selectedId;
    final ctx = _context;
    if (ctx == null) return;
    await ctx.engine.sendCommand(
      'setSceneData',
      _serializePayload(isDark: ctx.isDark),
    );
  }

  Future<void> openEnvelope(String notificationId) async {
    selectedNotificationId = notificationId;
    final ctx = _context;
    if (ctx == null) return;
    await ctx.engine.sendCommand(
      'openEnvelope',
      {'notificationId': notificationId},
    );
  }

  Future<void> closeEnvelope() async {
    selectedNotificationId = null;
    final ctx = _context;
    if (ctx == null) return;
    await ctx.engine.sendCommand('closeEnvelope');
  }

  Future<void> resetCamera() async {
    final ctx = _context;
    if (ctx == null) return;
    await ctx.engine.sendCommand('resetCamera');
  }

  @override
  void onPickEvent(
    SanctuarySceneContext context,
    Map<String, dynamic> payload,
  ) {
    onPick?.call(payload);
  }

  @override
  void onDispose() {
    _context = null;
  }
}
