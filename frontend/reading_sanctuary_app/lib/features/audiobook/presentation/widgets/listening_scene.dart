import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/rendering3d/rendering3d.dart';
import '../../../virtual_books/domain/virtual_book.dart';
import '../../../virtual_books/presentation/book_scene_screen.dart';
import '../../../virtual_books/presentation/book_front_texture.dart';

/// The player owns audio and supplies a playback snapshot to this viewport.
class ListeningScene extends StatefulWidget {
  const ListeningScene({
    super.key,
    required this.title,
    required this.author,
    this.coverReference,
    required this.playing,
    required this.fallback,
  });

  final String title;
  final String? author;
  final String? coverReference;
  final bool playing;
  final Widget fallback;

  @override
  State<ListeningScene> createState() => _ListeningSceneState();
}

class _ListeningSceneState extends State<ListeningScene> {
  late final BookCollectionController _controller = BookCollectionController(
    BookScene.listening,
    [
      VirtualBook(
        id: 'now-playing',
        title: widget.title,
        author: widget.author ?? '',
        description: '',
        binding: BookBinding.paperback,
        dimensions:
            BookDimensions.resolve(pages: 0, binding: BookBinding.paperback),
        front: const VirtualBookArtwork(origin: ArtworkOrigin.generated),
      ),
    ],
    (_) {},
  )..setPlaying(widget.playing);

  @override
  void didUpdateWidget(covariant ListeningScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing) {
      _controller.setPlaying(widget.playing);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    if (!mobile || MediaQuery.accessibleNavigationOf(context)) {
      return widget.fallback;
    }
    final viewport = ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SanctuaryViewport(
        controller: _controller,
        active: ModalRoute.of(context)?.isCurrent ?? true,
        enablePicking: true,
        enableInspectionGestures: true,
        onStatusChanged: (status) {
          if (status == SanctuaryRenderStatus.ready) _controller.ready();
        },
        fallbackBuilder: (_, status) => status == SanctuaryRenderStatus.ready
            ? const SizedBox.expand()
            : widget.fallback,
      ),
    );
    final reference = widget.coverReference;
    if (reference == null || reference.isEmpty) return viewport;
    return Consumer(
      child: viewport,
      builder: (context, ref, child) {
        final cover =
            ref.watch(bookFrontTextureProvider(reference)).valueOrNull;
        if (cover != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _controller.setTextures({'now-playing': cover});
          });
        }
        return child!;
      },
    );
  }
}
