import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class SpineCropDialog extends StatefulWidget {
  const SpineCropDialog({super.key, required this.image});

  final ui.Image image;

  @override
  State<SpineCropDialog> createState() => _SpineCropDialogState();
}

class _SpineCropDialogState extends State<SpineCropDialog> {
  Rect _crop = const Rect.fromLTRB(.05, .05, .95, .95);
  int _turns = 0;
  bool _saving = false;
  String? _error;

  Size get _imageSize => Size(
        (_turns.isEven ? widget.image.width : widget.image.height).toDouble(),
        (_turns.isEven ? widget.image.height : widget.image.width).toDouble(),
      );

  void _resize(Alignment handle, Offset delta, Size size) {
    final dx = delta.dx / size.width;
    final dy = delta.dy / size.height;
    setState(() {
      _error = null;
      _crop = Rect.fromLTRB(
        handle.x < 0
            ? (_crop.left + dx).clamp(0, _crop.right - .02)
            : _crop.left,
        handle.y < 0
            ? (_crop.top + dy).clamp(0, _crop.bottom - .02)
            : _crop.top,
        handle.x > 0
            ? (_crop.right + dx).clamp(_crop.left + .02, 1)
            : _crop.right,
        handle.y > 0
            ? (_crop.bottom + dy).clamp(_crop.top + .02, 1)
            : _crop.bottom,
      );
    });
  }

  Future<void> _save() async {
    final size = _imageSize;
    final width = size.width * _crop.width;
    final height = size.height * _crop.height;
    if (width < 24 || height < 64) {
      setState(() => _error = 'This crop is too small. Select a larger area.');
      return;
    }
    setState(() => _saving = true);
    try {
      final scale = math.min(1.0, 900 / math.max(width, height));
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..scale(scale)
        ..translate(-size.width * _crop.left, -size.height * _crop.top)
        ..translate(size.width / 2, size.height / 2)
        ..rotate(_turns * math.pi / 2);
      canvas.drawImage(
        widget.image,
        Offset(-widget.image.width / 2, -widget.image.height / 2),
        Paint()..filterQuality = FilterQuality.high,
      );
      final picture = recorder.endRecording();
      try {
        final image = await picture.toImage(
          (width * scale).round(),
          (height * scale).round(),
        );
        try {
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          if (png == null) throw StateError('Could not encode crop');
          if (mounted)
            Navigator.pop(
                context,
                png.buffer.asUint8List(
                  png.offsetInBytes,
                  png.lengthInBytes,
                ));
        } finally {
          image.dispose();
        }
      } finally {
        picture.dispose();
      }
    } catch (_) {
      if (mounted)
        setState(() {
          _saving = false;
          _error = 'Could not save the crop. Try again.';
        });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Crop spine photo'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Drag the sides or corners around the spine.'),
              const SizedBox(height: 12),
              Flexible(
                child: LayoutBuilder(builder: (context, constraints) {
                  final frame = applyBoxFit(
                    BoxFit.contain,
                    _imageSize,
                    Size(constraints.maxWidth - 28,
                        math.min(360.0, constraints.maxHeight) - 28),
                  ).destination;
                  if (frame.isEmpty) return const SizedBox.shrink();
                  final crop = Rect.fromLTRB(
                    _crop.left * frame.width,
                    _crop.top * frame.height,
                    _crop.right * frame.width,
                    _crop.bottom * frame.height,
                  );
                  return Center(
                    heightFactor: 1,
                    child: SizedBox(
                      width: frame.width + 28,
                      height: frame.height + 28,
                      child: Stack(
                        children: [
                          Positioned(
                            left: 14,
                            top: 14,
                            width: frame.width,
                            height: frame.height,
                            child: RotatedBox(
                                quarterTurns: _turns,
                                child: RawImage(
                                    image: widget.image, fit: BoxFit.fill)),
                          ),
                          Positioned.fromRect(
                            rect: crop.shift(const Offset(14, 14)),
                            child: IgnorePointer(
                              child: DecoratedBox(
                                  decoration: BoxDecoration(
                                border:
                                    Border.all(color: Colors.white, width: 2),
                              )),
                            ),
                          ),
                          for (final alignment in [
                            Alignment.topLeft,
                            Alignment.topCenter,
                            Alignment.topRight,
                            Alignment.centerLeft,
                            Alignment.centerRight,
                            Alignment.bottomLeft,
                            Alignment.bottomCenter,
                            Alignment.bottomRight,
                          ])
                            Positioned(
                              left: crop.left +
                                  (alignment.x + 1) * crop.width / 2,
                              top: crop.top +
                                  (alignment.y + 1) * crop.height / 2,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onPanUpdate: _saving
                                    ? null
                                    : (event) =>
                                        _resize(alignment, event.delta, frame),
                                child: SizedBox(
                                    width: 28,
                                    height: 28,
                                    child: Center(
                                        child: Container(
                                      width: 12,
                                      height: 12,
                                      decoration: BoxDecoration(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                        border: Border.all(color: Colors.white),
                                        shape: BoxShape.circle,
                                      ),
                                    ))),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                }),
              ),
              if (_error != null) Text(_error!),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Rotate photo',
            onPressed: _saving
                ? null
                : () => setState(() {
                      _turns = (_turns + 1) % 4;
                      _crop = const Rect.fromLTRB(.05, .05, .95, .95);
                      _error = null;
                    }),
            icon: const Icon(Icons.rotate_right),
          ),
          TextButton(
              onPressed: _saving ? null : () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: _saving ? null : _save, child: const Text('Crop')),
        ],
      );
}
