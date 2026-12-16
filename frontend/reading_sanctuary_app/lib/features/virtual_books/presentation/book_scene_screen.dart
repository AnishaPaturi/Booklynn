import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/rendering3d/rendering3d.dart';
import '../../../shared/models/book.dart';
import '../../../shared/services/providers.dart';
import '../../../shared/utils/book_file_navigation.dart';
import '../../audiobook/presentation/providers/audiobook_library_provider.dart';
import '../../book_discovery/providers/book_discovery_providers.dart';
import '../../discover/discover_logic.dart';
import '../../library/presentation/providers/book_upload_provider.dart';
import '../../notifications/notification_service.dart';
import '../../authentication/presentation/providers/auth_provider.dart';
import '../domain/virtual_book.dart';
import 'book_front_texture.dart';

enum BookScene {
  home,
  library,
  discover,
  deviceBooks,
  favorites,
  studio,
  archive,
  audioLibrary,
  listening,
  profile,
  correspondence,
  writingStudio,
  voiceoverStudio,
}

class BookSceneScreen extends ConsumerStatefulWidget {
  const BookSceneScreen({
    super.key,
    required this.scene,
    required this.nativeScreen,
    this.startInControls = false,
    this.shelfId,
  });

  final BookScene scene;
  final Widget nativeScreen;
  final bool startInControls;
  final String? shelfId;

  @override
  ConsumerState<BookSceneScreen> createState() => _BookSceneScreenState();
}

class _BookSceneScreenState extends ConsumerState<BookSceneScreen> {
  static const _pageSize = 8;
  late bool _controls = widget.startInControls;
  bool _rendererFailed = false;
  int _page = 0;
  String? _selected;
  BookCollectionController? _controller;

  BookScene get scene => widget.scene;

  Iterable<VirtualBook>? _books() {
    final List<Book>? records;
    switch (scene) {
      case BookScene.home:
      case BookScene.profile:
        final books = ref.watch(catalogBooksProvider).valueOrNull;
        if (books == null) return null;
        records = List.of(books)
          ..sort((first, second) {
            int priority(Book book) =>
                book.status == ReadingStatus.currentlyReading ? 1 : 0;
            final byStatus = priority(second).compareTo(priority(first));
            return byStatus == 0
                ? second.addedAt.compareTo(first.addedAt)
                : byStatus;
          });
      case BookScene.library:
        records = ref.watch(catalogBooksProvider).valueOrNull;
      case BookScene.favorites:
        records = ref
            .watch(booksProvider)
            .valueOrNull
            ?.where((book) => book.isFavorite)
            .toList();
      case BookScene.archive:
        records = ref.watch(deletedBooksProvider).valueOrNull;
      case BookScene.discover:
        records = ref.watch(catalogProvider).valueOrNull;
      case BookScene.deviceBooks:
        final result = ref.watch(discoveryEngineProvider).classifiedBooks;
        return [
          for (final (index, entry) in result.indexed)
            _draftBook(
              'file-$index',
              entry.existingBookTitle ?? entry.file.name,
              '',
              0,
            ),
        ];
      case BookScene.correspondence:
        final notifications = ref.watch(notificationsControllerProvider);
        return [
          for (final item in notifications.items)
            VirtualBook(
              id: item.id,
              title: item.title,
              author: item.read ? 'Read' : 'Unread',
              description: '',
              binding: BookBinding.paperback,
              dimensions: BookDimensions.resolve(
                pages: 1,
                binding: BookBinding.paperback,
                width: 168,
                height: 98,
                thickness: 3,
              ),
              front: const VirtualBookArtwork(origin: ArtworkOrigin.generated),
              coverPalette: [item.read ? 0xff665a75 : 0xff7052a5],
            ),
        ];
      case BookScene.listening:
        return const [];
      case BookScene.audioLibrary:
        return ref.watch(filteredAudiobooksProvider).map((book) => _draftBook(
              book.id,
              book.title,
              book.author,
              0,
            ));
      case BookScene.writingStudio:
      case BookScene.voiceoverStudio:
        return [
          _draftBook(
              'studio-notebook',
              scene == BookScene.writingStudio
                  ? 'Voice writing'
                  : 'Voiceover studio',
              '',
              40),
        ];
      case BookScene.studio:
        final upload = ref.watch(bookUploadProvider);
        final draft = upload.metadata;
        return [
          _draftBook('draft', draft?.title ?? upload.selectedFile?.name ?? '',
              draft?.author ?? '', draft?.pages ?? 0),
        ];
    }
    return records?.map(VirtualBook.fromBook);
  }

  VirtualBook _draftBook(String id, String title, String author, int pages) {
    return VirtualBook(
      id: id,
      title: title,
      author: author,
      description: '',
      binding: BookBinding.paperback,
      dimensions:
          BookDimensions.resolve(pages: pages, binding: BookBinding.paperback),
      front: const VirtualBookArtwork(origin: ArtworkOrigin.generated),
    );
  }

  void _showControls(bool show) {
    setState(() {
      _controls = show;
      _selected = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final mobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    if (!mobile || MediaQuery.accessibleNavigationOf(context)) {
      return widget.nativeScreen;
    }
    final books = _books();
    final count = books?.length ?? 0;
    final active = !_controls && !_rendererFailed && books != null;
    final page = count == 0 ? 0 : _page.clamp(0, (count - 1) ~/ _pageSize);
    final visible = books?.skip(page * _pageSize).take(_pageSize).toList() ??
        <VirtualBook>[];
    final controller = BookCollectionController(scene, visible, (id) {
      if (mounted) setState(() => _selected = id);
    });
    final activeController = _controller;
    if (activeController == null ||
        activeController.signature != controller.signature) {
      _controller = controller;
    }
    final selected = visible.where((book) => book.id == _selected).firstOrNull;
    if (active) {
      final textures = <String, String>{};
      for (final book in visible) {
        final reference = book.front.reference;
        if (reference == null) continue;
        final texture =
            ref.watch(bookFrontTextureProvider(reference)).valueOrNull;
        if (texture != null) textures[book.id] = texture;
      }
      final viewport = _controller!;
      WidgetsBinding.instance
          .addPostFrameCallback((_) => viewport.setTextures(textures));
    }

    return IndexedStack(
      index: active ? 1 : 0,
      sizing: StackFit.expand,
      children: [
        Stack(
          fit: StackFit.expand,
          children: [
            widget.nativeScreen,
            if (_controls && !_rendererFailed && books != null)
              PositionedDirectional(
                top: 1,
                end: 8,
                child: SafeArea(
                  bottom: false,
                  child: ActionChip(
                    avatar: const Icon(Icons.view_in_ar_outlined, size: 17),
                    label: const Text('3D view'),
                    onPressed: () => _showControls(false),
                  ),
                ),
              ),
          ],
        ),
        if (active)
          _immersive(context, _controller!, visible, selected, page, count)
        else
          const SizedBox.expand(),
      ],
    );
  }

  Widget _immersive(
    BuildContext context,
    BookCollectionController controller,
    List<VirtualBook> visible,
    VirtualBook? selected,
    int page,
    int count,
  ) {
    final colors = Theme.of(context).colorScheme;
    final hasBookAction = selected != null &&
        scene != BookScene.correspondence &&
        scene != BookScene.writingStudio &&
        scene != BookScene.voiceoverStudio &&
        scene != BookScene.archive &&
        scene != BookScene.deviceBooks &&
        scene != BookScene.studio;
    final canPop = context.canPop();
    final isCurrent = ModalRoute.of(context)?.isCurrent ?? true;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: canPop,
        title: Text(scene == BookScene.profile
            ? ref.watch(authNotifierProvider).user?.displayName ?? _title
            : _title),
        actions: [
          TextButton.icon(
            onPressed: () => _showControls(true),
            icon: const Icon(Icons.view_list_outlined),
            label: Text(_controlsLabel),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SanctuaryViewport(
              key: ValueKey(controller.signature),
              controller: controller,
              active: isCurrent,
              enablePicking: true,
              enableInspectionGestures: true,
              fallbackBuilder: (_, status) =>
                  status == SanctuaryRenderStatus.initializing
                      ? const Center(child: CircularProgressIndicator())
                      : const SizedBox.expand(),
              onStatusChanged: (status) {
                if (status == SanctuaryRenderStatus.ready) {
                  controller.ready();
                }
                if (status == SanctuaryRenderStatus.fallback) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) setState(() => _rendererFailed = true);
                  });
                }
              },
            ),
          ),
          Material(
            color: colors.surfaceContainer,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selected != null || scene == BookScene.studio)
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (selected != null && selected.title.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.all(6),
                              child: Text(selected.title,
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                          IconButton(
                            onPressed: () => controller.inspect('roll'),
                            tooltip: 'Turn book sideways',
                            icon: const Icon(
                                Icons.rotate_90_degrees_ccw_outlined),
                          ),
                          IconButton(
                            onPressed: () => controller.inspect('zoomIn'),
                            tooltip: 'Zoom in',
                            icon: const Icon(Icons.zoom_in),
                          ),
                          IconButton(
                            onPressed: () => controller.inspect('zoomOut'),
                            tooltip: 'Zoom out',
                            icon: const Icon(Icons.zoom_out),
                          ),
                          IconButton(
                            onPressed: () => controller.inspect('reset'),
                            tooltip: 'Reset book position',
                            icon: const Icon(Icons.restart_alt),
                          ),
                        ],
                      ),
                    if (scene == BookScene.writingStudio ||
                        scene == BookScene.voiceoverStudio)
                      FilledButton(
                        onPressed: () => _showControls(true),
                        child: Text(scene == BookScene.writingStudio
                            ? 'Open editor'
                            : 'Open voiceover controls'),
                      ),
                    if (scene == BookScene.audioLibrary)
                      TextButton(
                        onPressed: () => context.push('/audiobooks/import'),
                        child: const Text('Import audiobooks'),
                      ),
                    if (scene == BookScene.correspondence && selected != null)
                      FilledButton(
                        onPressed: () => _openLetter(selected.id),
                        child: const Text('Read notification'),
                      ),
                    if (scene == BookScene.correspondence)
                      TextButton(
                        onPressed: () => _showControls(true),
                        child: const Text('Open inbox'),
                      ),
                    if (scene == BookScene.profile)
                      TextButton(
                        onPressed: () => context.push('/settings'),
                        child: const Text('Settings'),
                      ),
                    if (hasBookAction)
                      FilledButton(
                        onPressed: () => _openDetails(context, selected),
                        child: const Text('Book details'),
                      ),
                    if (scene == BookScene.home)
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        children: [
                          TextButton(
                              onPressed: () => context.go('/library'),
                              child: const Text('Library')),
                          TextButton(
                              onPressed: () => context.go('/audiobooks'),
                              child: const Text('Listen')),
                          TextButton(
                              onPressed: () => context.go('/journal'),
                              child: const Text('Journal')),
                        ],
                      ),
                    if (scene == BookScene.studio)
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 12,
                        children: [
                          FilledButton(
                              onPressed: () => _showControls(true),
                              child: const Text('Import a file')),
                          TextButton(
                            onPressed: () => context.push(Uri(
                                    path: '/library/add-manual',
                                    queryParameters: widget.shelfId == null
                                        ? null
                                        : {'shelfId': widget.shelfId!})
                                .toString()),
                            child: const Text('Enter title and author'),
                          ),
                        ],
                      ),
                    if (scene == BookScene.library && visible.isEmpty)
                      FilledButton(
                        onPressed: () => context.push('/library/add'),
                        child: const Text('Add a book'),
                      ),
                    if (scene != BookScene.home && count > _pageSize)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            tooltip: 'Previous shelf',
                            onPressed: page == 0
                                ? null
                                : () => setState(() {
                                      _page = page - 1;
                                      _selected = null;
                                    }),
                            icon: const Icon(Icons.chevron_left),
                          ),
                          Text(
                              'Shelf ${page + 1} of ${(count + _pageSize - 1) ~/ _pageSize}'),
                          IconButton(
                            tooltip: 'Next shelf',
                            onPressed: (page + 1) * _pageSize >= count
                                ? null
                                : () => setState(() {
                                      _page = page + 1;
                                      _selected = null;
                                    }),
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openLetter(String id) async {
    final item = ref
        .read(notificationsControllerProvider)
        .items
        .where((item) => item.id == id)
        .firstOrNull;
    if (item == null) return;
    final owner = ref.read(authNotifierProvider).user?.id;
    if (!item.read) {
      try {
        await ref.read(notificationsControllerProvider.notifier).markRead(id);
      } catch (_) {
        if (!mounted || owner != ref.read(authNotifierProvider).user?.id)
          return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Could not mark the notification as read.')),
        );
      }
    }
    if (!mounted || owner != ref.read(authNotifierProvider).user?.id) return;
    final showInbox = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(item.title),
        content: SingleChildScrollView(child: Text(item.body)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Open inbox')),
        ],
      ),
    );
    if (mounted && showInbox == true) _showControls(true);
  }

  void _openDetails(BuildContext context, VirtualBook book) {
    if (scene == BookScene.audioLibrary) {
      final attached = ref.read(attachedLibraryAudioProvider)[book.id];
      if (attached != null) {
        unawaited(openBookAudio(context, attached));
        return;
      }
      context.push('/audiobooks/${Uri.encodeComponent(book.id)}');
      return;
    }
    final audiobook = ref.read(standaloneLibraryAudiobooksProvider)[book.id];
    final path = audiobook == null
        ? '/book/${Uri.encodeComponent(book.id)}'
        : '/audiobooks/${Uri.encodeComponent(audiobook.id)}';
    context.push(path);
  }

  String get _title => switch (scene) {
        BookScene.audioLibrary => 'Audiobook library',
        BookScene.listening => 'Listening room',
        BookScene.writingStudio => 'Voice writing',
        BookScene.voiceoverStudio => 'Voiceover studio',
        BookScene.profile => 'Profile',
        BookScene.correspondence => 'Correspondence desk',
        BookScene.home => 'Reading sanctuary',
        BookScene.library => 'Library',
        BookScene.discover => 'Discover',
        BookScene.deviceBooks => 'Discover books',
        BookScene.favorites => 'Favorites',
        BookScene.studio => 'Add a book',
        BookScene.archive => 'Deleted books',
      };

  String get _controlsLabel => switch (scene) {
        BookScene.audioLibrary => 'Browse and import',
        BookScene.profile => 'Profile controls',
        BookScene.correspondence => 'Inbox',
        BookScene.home => 'Dashboard',
        BookScene.studio => 'Import options',
        BookScene.deviceBooks => 'Scan and import',
        BookScene.archive => 'Manage deleted',
        _ => 'List view',
      };
}

class BookCollectionController extends SanctuarySceneController {
  BookCollectionController(this.scene, this.books, this.onSelection);

  final BookScene scene;
  final List<VirtualBook> books;
  final ValueChanged<String?> onSelection;
  SanctuaryCollectionHandle? _handle;
  bool _ready = false;
  bool _playing = false;
  Map<String, String> _textures = const {};
  final Map<String, String> _sentTextures = {};

  int get signature => Object.hash(
        scene,
        Object.hashAll(books.map((book) => Object.hash(
              book.id,
              book.title,
              book.author,
              book.description,
              book.front.reference,
              book.dimensions.height,
              book.dimensions.thickness,
              Object.hashAll(book.coverPalette),
            ))),
      );

  @override
  SanctuarySceneId get sceneId => SanctuarySceneId.collection;

  @override
  Future<void> onBuildScene(SanctuarySceneContext context) async {
    final engine = context.engine;
    if (engine is! SanctuaryCollectionHandle) {
      throw StateError('Book collection rendering is unavailable');
    }
    final handle = engine as SanctuaryCollectionHandle;
    _handle = handle;
    handle.configureCollection({
      'mode': scene.name,
      'books': [
        for (final book in books)
          {
            'id': book.id,
            'title': String.fromCharCodes(book.title.runes.take(160)),
            'author': String.fromCharCodes(book.author.runes.take(100)),
            'description':
                String.fromCharCodes(book.description.runes.take(360)),
            'height': book.dimensions.height,
            'color': book.coverPalette.isEmpty
                ? '#4a356d'
                : '#${(book.coverPalette.first & 0xffffff).toRadixString(16).padLeft(6, '0')}',
            'parts': [
              for (final part in book.buildGeometry())
                {
                  'part': part.part.name,
                  'min': [part.min.$1, part.min.$2, part.min.$3],
                  'max': [part.max.$1, part.max.$2, part.max.$3],
                },
            ],
          },
      ],
    });
  }

  void ready() {
    _ready = true;
    _sentTextures.clear();
    setTextures(_textures);
    setPlaying(_playing);
  }

  void setPlaying(bool playing) {
    _playing = playing;
    final handle = _handle;
    if (_ready && handle != null)
      unawaited(handle.setCollectionPlaying(playing));
  }

  void setTextures(Map<String, String> textures) {
    _textures = textures;
    final handle = _handle;
    if (!_ready || handle == null) return;
    for (final entry in textures.entries) {
      if (_sentTextures[entry.key] == entry.value) continue;
      _sentTextures[entry.key] = entry.value;
      unawaited(handle.setBookFrontTexture(entry.key, entry.value));
    }
  }

  void inspect(String action) {
    final pending = _handle?.configureInspection(action);
    if (pending != null) unawaited(pending);
  }

  @override
  void onScale(SanctuarySceneContext context, double factor) {
    final pending = _handle?.scaleInspection(factor);
    if (pending != null) unawaited(pending);
  }

  @override
  void onReset(SanctuarySceneContext context) => inspect('reset');

  @override
  void onPickEvent(
      SanctuarySceneContext context, Map<String, dynamic> payload) {
    if (payload['type'] == 'collectionBook') {
      onSelection(payload['id'] as String?);
    }
  }

  @override
  void onDispose() {
    _ready = false;
    _sentTextures.clear();
    _handle = null;
  }
}
