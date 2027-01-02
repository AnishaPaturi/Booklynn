import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/widgets/book_cover.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../../../shared/models/book.dart';
import 'spine_artwork.dart';

/// Genuine interactive 360-degree 3D book viewer opened when tapping a book
/// directly on a bookshelf. Supports 1-finger 3D rotation (X/Y), pinch zoom,
/// double-tap reset, realistic hardcover/paperback depth + page edges, and a
/// compact "Details" button at the bottom that opens Shared Book Details.
class Book3dViewerModal extends ConsumerStatefulWidget {
  final Book book;
  final Uint8List? backCoverBytes;
  final bool isHardcover;
  final VoidCallback? onRemoveFromShelf;
  final Future<void> Function()? onEditSpine;
  final Future<void> Function()? onMoveToShelf;

  const Book3dViewerModal({
    super.key,
    required this.book,
    this.backCoverBytes,
    this.isHardcover = true,
    this.onRemoveFromShelf,
    this.onEditSpine,
    this.onMoveToShelf,
  });

  static Future<void> show(
    BuildContext context, {
    required Book book,
    Uint8List? backCoverBytes,
    bool isHardcover = true,
    VoidCallback? onRemoveFromShelf,
    Future<void> Function()? onEditSpine,
    Future<void> Function()? onMoveToShelf,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: const Color(0xCC1E1535),
      builder: (_) => Book3dViewerModal(
        book: book,
        backCoverBytes: backCoverBytes,
        isHardcover: isHardcover,
        onRemoveFromShelf: onRemoveFromShelf,
        onEditSpine: onEditSpine,
        onMoveToShelf: onMoveToShelf,
      ),
    );
  }

  @override
  ConsumerState<Book3dViewerModal> createState() => _Book3dViewerModalState();
}

class _Book3dViewerModalState extends ConsumerState<Book3dViewerModal> {
  double _rotY = -0.45;
  double _rotX = 0.08;
  double _zoom = 1.0;
  double _baseZoom = 1.0;
  bool _isHardcover = true;

  @override
  void initState() {
    super.initState();
    _isHardcover = widget.isHardcover;
  }

  void _resetView() {
    setState(() {
      _rotY = -0.45;
      _rotX = 0.08;
      _zoom = 1.0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final spineAsync = ref.watch(spineArtworkProvider(widget.book.id));
    final pages = widget.book.pages > 0 ? widget.book.pages : 320;
    // Approximate a page block from leaf count (two pages per leaf).
    // Display units are roughly 1.4 per millimetre; binding adds cover depth.
    // Actual edition measurements are not available in this viewer.
    final bindingDepth = _isHardcover ? 8.0 : 2.0;
    final thickness = (pages * 0.07 + bindingDepth).clamp(10.0, 100.0);
    const width = 196.0;
    const height = 296.0;
    final primaryColor = widget.book.coverColors.isNotEmpty
        ? widget.book.coverColors.first
        : const Color(0xFF5337B0);
    final secondaryColor = widget.book.coverColors.length > 1
        ? widget.book.coverColors[1]
        : const Color(0xFF281B45);

    // Normalize rotY into [-pi, pi] for deterministic 3D face visibility sorting.
    // In Flutter's screen coordinate space (+Z into screen), smaller z is closer to camera.
    final ny = ((_rotY + math.pi) % (2 * math.pi)) - math.pi;
    final cosY = math.cos(ny);
    final sinY = math.sin(ny);

    final faces = <({double z, Widget widget})>[
      // Front Cover (z = -thickness/2)
      if (cosY >= -0.08)
        (
          z: -(thickness / 2) * cosY,
          widget: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()..translate(0.0, 0.0, -thickness / 2),
            child: _buildCoverFace(width, height, primaryColor),
          ),
        ),
      // Back Cover (z = +thickness/2)
      if (cosY <= 0.08)
        (
          z: (thickness / 2) * cosY,
          widget: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..translate(0.0, 0.0, thickness / 2)
              ..rotateY(math.pi),
            child: _buildBackFace(
                width, height, primaryColor, secondaryColor, widget.backCoverBytes),
          ),
        ),
      // Spine (x = -width/2)
      if (sinY <= 0.08)
        (
          z: (width / 2) * sinY,
          widget: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..translate(-width / 2, 0.0, 0.0)
              ..rotateY(math.pi / 2),
            child: _buildSpineFace(
              thickness,
              height,
              primaryColor,
              secondaryColor,
              spineAsync.valueOrNull,
            ),
          ),
        ),
      // Fore-edge Page Block (x = +width/2)
      if (sinY >= -0.08)
        (
          z: -(width / 2) * sinY,
          widget: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..translate(width / 2, 0.0, 0.0)
              ..rotateY(-math.pi / 2),
            child: _buildPageBlockEdge(
              thickness - (_isHardcover ? 6.0 : 1.0),
              height - (_isHardcover ? 6.0 : 0.0),
              horizontal: false,
            ),
          ),
        ),
      // Top Page Edge (y = -height/2)
      if (_rotX > 0)
        (
          z: -(height / 2) * math.sin(_rotX),
          widget: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..translate(0.0, -height / 2 + (_isHardcover ? 3.0 : 0.0), 0.0)
              ..rotateX(-math.pi / 2),
            child: _buildPageBlockEdge(
              width - (_isHardcover ? 4.0 : 0.0),
              thickness - (_isHardcover ? 6.0 : 1.0),
              horizontal: true,
            ),
          ),
        ),
      // Bottom Page Edge (y = +height/2)
      if (_rotX < 0)
        (
          z: (height / 2) * math.sin(_rotX),
          widget: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..translate(0.0, height / 2 - (_isHardcover ? 3.0 : 0.0), 0.0)
              ..rotateX(math.pi / 2),
            child: _buildPageBlockEdge(
              width - (_isHardcover ? 4.0 : 0.0),
              thickness - (_isHardcover ? 6.0 : 1.0),
              horizontal: true,
            ),
          ),
        ),
    ];

    // Sort furthest (+z) first, closest (-z) last.
    faces.sort((a, b) => b.z.compareTo(a.z));

    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: Column(
          children: [
            // Top bar: Back + Binding toggle + Reset
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back to Shelf',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back_rounded,
                        color: Colors.white),
                  ),
                  const Spacer(),
                  ChoiceChip(
                    label: Text(_isHardcover ? 'Hardcover' : 'Paperback'),
                    selected: _isHardcover,
                    onSelected: (v) => setState(() => _isHardcover = v),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Reset View',
                    onPressed: _resetView,
                    icon: const Icon(Icons.center_focus_strong_rounded,
                        color: Colors.white),
                  ),
                  if (widget.onEditSpine != null) ...[
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'R02 Spine Artwork',
                      onPressed: () async {
                        await widget.onEditSpine?.call();
                      },
                      icon: const Icon(Icons.auto_awesome_mosaic_rounded,
                          color: Colors.white),
                    ),
                  ],
                  if (widget.onMoveToShelf != null) ...[
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Move to Shelf',
                      onPressed: () async {
                        await widget.onMoveToShelf?.call();
                      },
                      icon: const Icon(Icons.drive_file_move_rounded,
                          color: Colors.white),
                    ),
                  ],
                  if (widget.onRemoveFromShelf != null) ...[
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Remove from Shelf',
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onRemoveFromShelf?.call();
                      },
                      icon: const Icon(Icons.bookmark_remove_outlined,
                          color: Colors.white),
                    ),
                  ],
                ],
              ),
            ),

            // 360-degree Interactive Book Viewport
            Expanded(
              child: GestureDetector(
                onDoubleTap: _resetView,
                onScaleStart: (_) => _baseZoom = _zoom,
                onScaleUpdate: (details) {
                  setState(() {
                    if (details.scale != 1.0) {
                      _zoom = (_baseZoom * details.scale).clamp(0.7, 2.2);
                    }
                    _rotY += details.focalPointDelta.dx * 0.011;
                    _rotX = (_rotX - details.focalPointDelta.dy * 0.009)
                        .clamp(-0.75, 0.75);
                  });
                },
                child: Center(
                  child: Transform.scale(
                    scale: _zoom,
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.0014)
                        ..rotateX(_rotX)
                        ..rotateY(_rotY),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          for (final f in faces) f.widget,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Drag to rotate · Pinch to zoom · Double-tap to reset',
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      color: Colors.white.withValues(alpha: 0.78),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: () {
                      final router = GoRouter.of(context);
                      Navigator.of(context).pop();
                      final id = widget.book.id;
                      router.push(id.startsWith('local-audio:')
                          ? '/audiobooks/${Uri.encodeComponent(id.substring('local-audio:'.length))}'
                          : '/book/${Uri.encodeComponent(id)}');
                    },
                    icon: const Icon(Icons.info_outline_rounded, size: 17),
                    label: const Text('Details'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ClayColors.deepPurple,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 22, vertical: 10),
                      shape: const StadiumBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCoverFace(double width, double height, Color baseColor) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: baseColor,
        borderRadius: _isHardcover
            ? const BorderRadius.only(
                topRight: Radius.circular(6),
                bottomRight: Radius.circular(6),
                topLeft: Radius.circular(2),
                bottomLeft: Radius.circular(2),
              )
            : BorderRadius.circular(2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x55000000),
            blurRadius: 18,
            offset: Offset(4, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_isHardcover ? 5 : 2),
        child: Stack(
          fit: StackFit.expand,
          children: [
            BookCover(book: widget.book, fit: BoxFit.cover, borderRadius: 4),
            if (_isHardcover)
              Positioned(
                left: 5,
                top: 0,
                bottom: 0,
                child: Container(
                  width: 3,
                  color: Colors.black.withValues(alpha: 0.18),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBackFace(
    double width,
    double height,
    Color primary,
    Color secondary,
    Uint8List? backBytes,
  ) {
    if (backBytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(_isHardcover ? 5 : 2),
        child: Image.memory(backBytes, width: width, height: height, fit: BoxFit.cover),
      );
    }
    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [primary, secondary],
        ),
        borderRadius: BorderRadius.circular(_isHardcover ? 5 : 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.book.title.toUpperCase(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            widget.book.description.isNotEmpty
                ? widget.book.description
                : 'Published by ${widget.book.publisher ?? widget.book.author}',
            maxLines: 9,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 10.5,
              height: 1.45,
            ),
          ),
          const Spacer(),
          if (widget.book.isbn != null && widget.book.isbn!.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                'ISBN ${widget.book.isbn}',
                style: GoogleFonts.ibmPlexMono(
                  fontSize: 9,
                  color: Colors.black87,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSpineFace(
    double thickness,
    double height,
    Color primary,
    Color secondary,
    Uint8List? genuineSpineBytes,
  ) {
    if (genuineSpineBytes != null) {
      return SizedBox(
        width: thickness,
        height: height,
        child: Image.memory(genuineSpineBytes, fit: BoxFit.fill),
      );
    }
    return Container(
      width: thickness,
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [secondary, primary, secondary],
        ),
        border: Border.symmetric(
          vertical: BorderSide(
              color: Colors.white.withValues(alpha: 0.16), width: 0.7),
        ),
      ),
      child: RotatedBox(
        quarterTurns: 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: (thickness * 0.34).clamp(9.0, 14.0),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                widget.book.author.split(' ').last,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  color: const Color(0xFFFFE4A8),
                  fontSize: (thickness * 0.28).clamp(8.0, 11.5),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPageBlockEdge(double w, double h, {required bool horizontal}) {
    return Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: horizontal ? Alignment.topCenter : Alignment.centerLeft,
          end: horizontal ? Alignment.bottomCenter : Alignment.centerRight,
          colors: const [
            Color(0xFFE7DEC9),
            Color(0xFFF6EFE0),
            Color(0xFFE1D6BE),
            Color(0xFFF3EBD9),
          ],
        ),
        border: Border.all(color: const Color(0xFFCBBFA5), width: 0.6),
      ),
    );
  }
}
