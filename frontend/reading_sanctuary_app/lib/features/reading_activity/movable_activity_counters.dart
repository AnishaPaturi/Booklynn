import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'reading_activity_screen.dart';

class MovableActivityCounters extends StatefulWidget {
  const MovableActivityCounters({super.key});

  @override
  State<MovableActivityCounters> createState() =>
      _MovableActivityCountersState();
}

class _MovableActivityCountersState extends State<MovableActivityCounters> {
  static const _positionKey = 'booklynn.activityCounters.position';
  static const _width = 122.0;
  static const _height = 66.0;
  Offset _position = const Offset(0.5, 0);
  bool _hasDragged = false;

  @override
  void initState() {
    super.initState();
    unawaited(_restore());
  }

  Future<void> _restore() async {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getStringList(_positionKey);
    if (!mounted || _hasDragged || saved == null || saved.length != 2) return;
    final x = double.tryParse(saved[0]);
    final y = double.tryParse(saved[1]);
    if (x == null || y == null || !x.isFinite || !y.isFinite) return;
    setState(() => _position = Offset(
          x.clamp(0.0, 1.0).toDouble(),
          y.clamp(0.0, 1.0).toDouble(),
        ));
  }

  Future<void> _save() async {
    final position = _position;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(
      _positionKey,
      [position.dx.toString(), position.dy.toString()],
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: LayoutBuilder(
          builder: (context, bounds) {
            final travelX =
                (bounds.maxWidth - _width).clamp(0.0, double.infinity);
            final travelY =
                (bounds.maxHeight - _height).clamp(0.0, double.infinity);
            if (bounds.maxWidth < _width || bounds.maxHeight < _height) {
              return const SizedBox.shrink();
            }
            return Stack(
              children: [
                Positioned(
                  left: _position.dx * travelX,
                  top: _position.dy * travelY,
                  child: GestureDetector(
                    onPanStart: (_) => _hasDragged = true,
                    onPanUpdate: (details) {
                      setState(() {
                        _position = Offset(
                          travelX == 0
                              ? _position.dx
                              : (_position.dx + details.delta.dx / travelX)
                                  .clamp(0.0, 1.0)
                                  .toDouble(),
                          travelY == 0
                              ? _position.dy
                              : (_position.dy + details.delta.dy / travelY)
                                  .clamp(0.0, 1.0)
                                  .toDouble(),
                        );
                      });
                    },
                    onPanEnd: (_) => unawaited(_save()),
                    onPanCancel: () {
                      if (_hasDragged) unawaited(_save());
                    },
                    child: const FloatingActivityCounters(),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
