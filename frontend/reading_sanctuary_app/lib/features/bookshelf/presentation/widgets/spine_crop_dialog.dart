import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Pure-Dart planar homography & mesh-warp helpers for 4-corner spine extraction.
class SpinePerspectiveMath {
  SpinePerspectiveMath._();

  /// Solves the 3x3 projective homography mapping normalized destination
  /// square `(0,0), (1,0), (1,1), (0,1)` onto the 4 normalized source quad
  /// points `[tl, tr, br, bl]`. Returns 9 row-major coefficients `[h0..h8]`
  /// with `h8 == 1.0`, or `null` if degenerate.
  static List<double>? solveHomography(List<Offset> dstQuad) {
    if (!isConvexSpine(dstQuad)) return null;
    const src = [
      Offset(0, 0),
      Offset(1, 0),
      Offset(1, 1),
      Offset(0, 1),
    ];

    final a = List.generate(8, (_) => List<double>.filled(9, 0.0));
    for (var i = 0; i < 4; i++) {
      final sx = src[i].dx;
      final sy = src[i].dy;
      final dx = dstQuad[i].dx;
      final dy = dstQuad[i].dy;

      final r0 = i * 2;
      a[r0][0] = sx;
      a[r0][1] = sy;
      a[r0][2] = 1;
      a[r0][6] = -dx * sx;
      a[r0][7] = -dx * sy;
      a[r0][8] = dx;

      final r1 = r0 + 1;
      a[r1][3] = sx;
      a[r1][4] = sy;
      a[r1][5] = 1;
      a[r1][6] = -dy * sx;
      a[r1][7] = -dy * sy;
      a[r1][8] = dy;
    }

    // Gaussian elimination with partial pivoting
    for (var col = 0; col < 8; col++) {
      var pivot = col;
      for (var r = col + 1; r < 8; r++) {
        if (a[r][col].abs() > a[pivot][col].abs()) pivot = r;
      }
      if (a[pivot][col].abs() < 1e-10) return null;
      if (pivot != col) {
        final tmp = a[col];
        a[col] = a[pivot];
        a[pivot] = tmp;
      }
      final div = a[col][col];
      for (var j = col; j <= 8; j++) {
        a[col][j] /= div;
      }
      for (var r = 0; r < 8; r++) {
        if (r == col) continue;
        final factor = a[r][col];
        if (factor.abs() < 1e-12) continue;
        for (var j = col; j <= 8; j++) {
          a[r][j] -= factor * a[col][j];
        }
      }
    }

    return [
      a[0][8],
      a[1][8],
      a[2][8],
      a[3][8],
      a[4][8],
      a[5][8],
      a[6][8],
      a[7][8],
      1.0,
    ];
  }

  static Offset project(List<double> h, double u, double v) {
    final w = h[6] * u + h[7] * v + h[8];
    if (w.abs() < 1e-9) return Offset(u, v);
    return Offset(
      (h[0] * u + h[1] * v + h[2]) / w,
      (h[3] * u + h[4] * v + h[5]) / w,
    );
  }

  /// Maps normalized coordinates `(rx, ry)` in the rotated display image
  /// back to pixel coordinates `(px, py)` in the underlying `ui.Image`.
  static Offset rotatedNormalizedToImagePixel(
    double rx,
    double ry,
    int quarterTurns,
    double imgWidth,
    double imgHeight,
  ) {
    return switch (quarterTurns % 4) {
      1 => Offset(ry * imgWidth, (1.0 - rx) * imgHeight),
      2 => Offset((1.0 - rx) * imgWidth, (1.0 - ry) * imgHeight),
      3 => Offset((1.0 - ry) * imgWidth, rx * imgHeight),
      _ => Offset(rx * imgWidth, ry * imgHeight),
    };
  }
}

/// Suggest two continuous vertical seams, leaving the crop editable.
List<Offset>? detectSpineEdges(
    ByteData rgba, int width, int height, int turns) {
  if (width <= 0 || height <= 0 || rgba.lengthInBytes < width * height * 4) {
    return null;
  }
  final cols = math.min(360, turns.isEven ? width : height);
  if (cols < 24) return null;
  int pixel(int x, int y) {
    final pt = SpinePerspectiveMath.rotatedNormalizedToImagePixel(
        x / cols, (y + .5) / 72, turns, width.toDouble(), height.toDouble());
    return 4 *
        (pt.dy.floor().clamp(0, height - 1) * width +
            pt.dx.floor().clamp(0, width - 1));
  }

  final scores = List.filled(cols, 0);
  for (var y = 0; y < 72; y++) {
    for (var x = 2; x < cols - 2; x++) {
      final a = pixel(x - 1, y), b = pixel(x + 1, y);
      var contrast = 0;
      for (var k = 0; k < 3; k++) {
        contrast += (rgba.getUint8(a + k) - rgba.getUint8(b + k)).abs();
      }
      if (contrast >= 96) scores[x]++;
    }
  }
  var best = 0.0;
  List<Offset>? result;
  final aspect = turns.isEven ? width / height : height / width;
  for (var l = 2; l < cols - 2; l++) {
    if (scores[l] < 42) continue;
    for (var r = l + 5; r < cols - 2; r++) {
      final ratio = (r - l) * aspect / cols;
      if (scores[r] < 42 || ratio < .025 || ratio > .40) continue;
      final score = scores[l] + scores[r] - 35 * ((l + r) / cols - 1).abs();
      if (score > best) {
        best = score;
        result = [
          Offset(l / cols, 0),
          Offset(r / cols, 0),
          Offset(r / cols, 1),
          Offset(l / cols, 1)
        ];
      }
    }
  }
  return result;
}

ColorFilter spineLighting(double amount) {
  final gain = 1 + amount.clamp(-.2, .2);
  return ColorFilter.matrix(<double>[
    gain,
    0,
    0,
    0,
    0,
    0,
    gain,
    0,
    0,
    0,
    0,
    0,
    gain,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ]);
}

bool isConvexSpine(List<Offset> points) {
  if (points.length != 4 || points.any((p) =>
      !p.dx.isFinite || !p.dy.isFinite ||
      p.dx < 0 || p.dx > 1 || p.dy < 0 || p.dy > 1)) return false;
  for (var i = 0; i < 4; i++) {
    final a = points[(i + 1) % 4] - points[i],
        b = points[(i + 2) % 4] - points[(i + 1) % 4];
    if (a.dx * b.dy - a.dy * b.dx <= .00001) return false;
  }
  return true;
}

class SpineCropDialog extends StatefulWidget {
  const SpineCropDialog({super.key, required this.image, this.autoDetect = false});

  final bool autoDetect;

  final ui.Image image;

  @override
  State<SpineCropDialog> createState() => _SpineCropDialogState();
}

class _SpineCropDialogState extends State<SpineCropDialog> {
  // Normalized 4-corner quad in [0..1]x[0..1] of rotated frame: TL, TR, BR, BL.
  List<Offset> _corners = const [
    Offset(0.32, 0.06),
    Offset(0.68, 0.06),
    Offset(0.68, 0.94),
    Offset(0.32, 0.94),
  ];
  Rect _rectCrop = const Rect.fromLTRB(.15, .05, .85, .95);
  bool _perspectiveMode = true;
  double _light = 0;
  int _turns = 0;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (!widget.autoDetect) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_saving) _detect();
    });
  }

  Future<void> _detect() async {
    setState(() => _saving = true);
    try {
      final image = widget.image;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (!mounted) return;
      final edges = data == null
          ? null
          : detectSpineEdges(data, image.width, image.height, _turns);
      setState(() {
        _error = edges == null
            ? 'No clear vertical seams. Rotate or adjust manually.'
            : null;
        if (edges != null) {
          _perspectiveMode = true;
          _corners = edges;
        }
      });
    } catch (_) {
      if (mounted) {
        setState(
            () => _error = 'Could not inspect this image. Adjust manually.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Size get _imageSize => Size(
        (_turns.isEven ? widget.image.width : widget.image.height).toDouble(),
        (_turns.isEven ? widget.image.height : widget.image.width).toDouble(),
      );

  void _dragCorner(int idx, Offset delta, Size size) {
    final dx = delta.dx / size.width;
    final dy = delta.dy / size.height;
    setState(() {
      _error = null;
      final next = List<Offset>.from(_corners);
      next[idx] = Offset(
        (next[idx].dx + dx).clamp(0.0, 1.0),
        (next[idx].dy + dy).clamp(0.0, 1.0),
      );
      if (isConvexSpine(next)) _corners = next;
    });
  }

  void _resizeRect(Alignment handle, Offset delta, Size size) {
    final dx = delta.dx / size.width;
    final dy = delta.dy / size.height;
    setState(() {
      _error = null;
      _rectCrop = Rect.fromLTRB(
        handle.x < 0
            ? (_rectCrop.left + dx).clamp(0, _rectCrop.right - .02)
            : _rectCrop.left,
        handle.y < 0
            ? (_rectCrop.top + dy).clamp(0, _rectCrop.bottom - .02)
            : _rectCrop.top,
        handle.x > 0
            ? (_rectCrop.right + dx).clamp(_rectCrop.left + .02, 1)
            : _rectCrop.right,
        handle.y > 0
            ? (_rectCrop.bottom + dy).clamp(_rectCrop.top + .02, 1)
            : _rectCrop.bottom,
      );
    });
  }

  Future<void> _save() async {
    final size = _imageSize;
    if (_perspectiveMode) {
      await _savePerspective(size);
    } else {
      await _saveRect(size);
    }
  }

  Future<void> _savePerspective(Size rotatedSize) async {
    final topW = (_corners[1] - _corners[0]).dx * rotatedSize.width;
    final topDy = (_corners[1] - _corners[0]).dy * rotatedSize.height;
    final botW = (_corners[2] - _corners[3]).dx * rotatedSize.width;
    final botDy = (_corners[2] - _corners[3]).dy * rotatedSize.height;
    final leftDx = (_corners[3] - _corners[0]).dx * rotatedSize.width;
    final leftH = (_corners[3] - _corners[0]).dy * rotatedSize.height;
    final rightDx = (_corners[2] - _corners[1]).dx * rotatedSize.width;
    final rightH = (_corners[2] - _corners[1]).dy * rotatedSize.height;

    final avgW = (math.sqrt(topW * topW + topDy * topDy) +
            math.sqrt(botW * botW + botDy * botDy)) /
        2;
    final avgH = (math.sqrt(leftDx * leftDx + leftH * leftH) +
            math.sqrt(rightDx * rightDx + rightH * rightH)) /
        2;

    if (avgW < 18 || avgH < 64) {
      setState(() =>
          _error = 'This quad is too small. Drag the 4 corners further apart.');
      return;
    }

    final homography = SpinePerspectiveMath.solveHomography(_corners);
    if (homography == null || !isConvexSpine(_corners)) {
      setState(() =>
          _error = 'Invalid corner layout. Avoid crossing the quad edges.');
      return;
    }

    setState(() => _saving = true);
    try {
      final scale = math.min(1.0, 900.0 / math.max(avgW, avgH));
      // Preserve the measured aspect ratio instead of independently stretching axes.
      final outW = math.max(1, (avgW * scale).round());
      final outH = math.max(1, (avgH * scale).round());
      if (outW < 12 || outH < 48) {
        throw StateError('Insufficient spine texture resolution');
      }

      const cols = 18;
      const rows = 28;
      final positions = <Offset>[];
      final texCoords = <Offset>[];
      final indices = <int>[];

      final rawW = widget.image.width.toDouble();
      final rawH = widget.image.height.toDouble();

      for (var r = 0; r <= rows; r++) {
        final v = r / rows;
        for (var c = 0; c <= cols; c++) {
          final u = c / cols;
          positions.add(Offset(u * outW, v * outH));
          final srcNorm = SpinePerspectiveMath.project(homography, u, v);
          texCoords.add(
            SpinePerspectiveMath.rotatedNormalizedToImagePixel(
              srcNorm.dx.clamp(0.0, 1.0),
              srcNorm.dy.clamp(0.0, 1.0),
              _turns,
              rawW,
              rawH,
            ),
          );
        }
      }

      for (var r = 0; r < rows; r++) {
        for (var c = 0; c < cols; c++) {
          final tl = r * (cols + 1) + c;
          final tr = tl + 1;
          final bl = tl + (cols + 1);
          final br = bl + 1;
          indices
            ..add(tl)
            ..add(tr)
            ..add(bl)
            ..add(tr)
            ..add(br)
            ..add(bl);
        }
      }

      final vertices = ui.Vertices(
        ui.VertexMode.triangles,
        positions,
        textureCoordinates: texCoords,
        indices: indices,
      );
      final shader = ui.ImageShader(
        widget.image,
        ui.TileMode.clamp,
        ui.TileMode.clamp,
        Float64List.fromList(Matrix4.identity().storage),
        filterQuality: FilterQuality.high,
      );
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawVertices(
        vertices,
        BlendMode.srcOver,
        Paint()
          ..shader = shader
          ..colorFilter = spineLighting(_light)
          ..filterQuality = FilterQuality.high,
      );
      final picture = recorder.endRecording();
      try {
        final outImg = await picture.toImage(outW, outH);
        try {
          final png = await outImg.toByteData(format: ui.ImageByteFormat.png);
          if (png == null) throw StateError('Could not encode warp');
          if (mounted) {
            Navigator.pop(
              context,
              png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
            );
          }
        } finally {
          outImg.dispose();
        }
      } finally {
        picture.dispose();
        shader.dispose();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not warp spine corners. Try adjusting handles.';
        });
      }
    }
  }

  Future<void> _saveRect(Size size) async {
    final width = size.width * _rectCrop.width;
    final height = size.height * _rectCrop.height;
    if (width < 20 || height < 64) {
      setState(() => _error = 'This crop is too small. Select a larger area.');
      return;
    }
    setState(() => _saving = true);
    try {
      final scale = math.min(1.0, 900 / math.max(width, height));
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..scale(scale)
        ..translate(-size.width * _rectCrop.left, -size.height * _rectCrop.top)
        ..translate(size.width / 2, size.height / 2)
        ..rotate(_turns * math.pi / 2);
      canvas.drawImage(
        widget.image,
        Offset(-widget.image.width / 2, -widget.image.height / 2),
        Paint()
          ..colorFilter = spineLighting(_light)
          ..filterQuality = FilterQuality.high,
      );
      final picture = recorder.endRecording();
      try {
        final image = await picture.toImage(
          math.max(1, (width * scale).round()),
          math.max(1, (height * scale).round()),
        );
        try {
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          if (png == null) throw StateError('Could not encode crop');
          if (mounted) {
            Navigator.pop(
              context,
              png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
            );
          }
        } finally {
          image.dispose();
        }
      } finally {
        picture.dispose();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save the crop. Try again.';
        });
      }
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
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _perspectiveMode
                          ? 'Drag the 4 corner handles onto the angled spine edges.'
                          : 'Drag the sides or corners around the spine.',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: true, label: Text('4-Corner')),
                      ButtonSegment(value: false, label: Text('Rect')),
                    ],
                    selected: {_perspectiveMode},
                    onSelectionChanged: _saving
                        ? null
                        : (v) => setState(() {
                              _perspectiveMode = v.first;
                              _error = null;
                            }),
                  ),
                ],
              ),
              Row(children: [
                const Icon(Icons.brightness_medium_outlined,
                    semanticLabel: 'Lighting'),
                Expanded(
                    child: Slider(
                        min: -.2,
                        max: .2,
                        divisions: 40,
                        value: _light,
                        label: '${(_light * 100).round()}%',
                        onChanged: _saving
                            ? null
                            : (v) => setState(() => _light = v))),
                IconButton(
                    tooltip: 'Reset lighting',
                    onPressed:
                        _saving ? null : () => setState(() => _light = 0),
                    icon: const Icon(Icons.restore)),
              ]),
              Flexible(
                child: LayoutBuilder(builder: (context, constraints) {
                  final frame = applyBoxFit(
                    BoxFit.contain,
                    _imageSize,
                    Size(constraints.maxWidth - 48,
                        math.min(360.0, constraints.maxHeight) - 48),
                  ).destination;
                  if (frame.isEmpty) return const SizedBox.shrink();

                  final quadPx = _corners
                      .map((p) => Offset(
                            24 + p.dx * frame.width,
                            24 + p.dy * frame.height,
                          ))
                      .toList();

                  final crop = Rect.fromLTRB(
                    _rectCrop.left * frame.width,
                    _rectCrop.top * frame.height,
                    _rectCrop.right * frame.width,
                    _rectCrop.bottom * frame.height,
                  );

                  return Center(
                    heightFactor: 1,
                    child: SizedBox(
                      width: frame.width + 48,
                      height: frame.height + 48,
                      child: Stack(
                        children: [
                          Positioned(
                            left: 24,
                            top: 24,
                            width: frame.width,
                            height: frame.height,
                            child: RotatedBox(
                              quarterTurns: _turns,
                              child: ColorFiltered(
                                  colorFilter: spineLighting(_light),
                                  child: RawImage(
                                      image: widget.image, fit: BoxFit.fill)),
                            ),
                          ),
                          if (_perspectiveMode) ...[
                            Positioned.fill(
                              child: IgnorePointer(
                                child: CustomPaint(
                                  painter: _QuadOverlayPainter(quadPx),
                                ),
                              ),
                            ),
                            for (var i = 0; i < 4; i++)
                              Positioned(
                                left: quadPx[i].dx - 24,
                                top: quadPx[i].dy - 24,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onPanUpdate: _saving
                                      ? null
                                      : (e) => _dragCorner(i, e.delta, frame),
                                  child: SizedBox(
                                    width: 48,
                                    height: 48,
                                    child: Center(
                                      child: Container(
                                        width: 15,
                                        height: 15,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF7B57E4),
                                          border: Border.all(
                                              color: Colors.white, width: 2),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ] else ...[
                            Positioned.fromRect(
                              rect: crop.shift(const Offset(24, 24)),
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                        color: Colors.white, width: 2),
                                  ),
                                ),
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
                                      : (event) => _resizeRect(
                                          alignment, event.delta, frame),
                                  child: SizedBox(
                                    width: 48,
                                    height: 48,
                                    child: Center(
                                      child: Container(
                                        width: 12,
                                        height: 12,
                                        decoration: BoxDecoration(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                          border:
                                              Border.all(color: Colors.white),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  );
                }),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _error!,
                    style:
                        const TextStyle(color: Colors.redAccent, fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: _saving ? null : _detect,
            icon: const Icon(Icons.auto_fix_high),
            label: const Text('Auto detect'),
          ),
          IconButton(
            tooltip: 'Rotate photo',
            onPressed: _saving
                ? null
                : () => setState(() {
                      _turns = (_turns + 1) % 4;
                      _rectCrop = const Rect.fromLTRB(.15, .05, .85, .95);
                      _corners = const [
                        Offset(0.32, 0.06),
                        Offset(0.68, 0.06),
                        Offset(0.68, 0.94),
                        Offset(0.32, 0.94),
                      ];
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

class _QuadOverlayPainter extends CustomPainter {
  final List<Offset> points;
  const _QuadOverlayPainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length != 4) return;
    final path = Path()..addPolygon(points, true);
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF7B57E4).withValues(alpha: 0.16)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _QuadOverlayPainter oldDelegate) =>
      oldDelegate.points != points;
}
