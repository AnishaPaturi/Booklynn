import 'dart:math' as math;

import 'shelf_customization.dart';
import 'virtual_book_spec.dart';

class PlacedBookTransform {
  const PlacedBookTransform({
    required this.spec,
    required this.bayIndex,
    required this.compartmentIndex,
    required this.orderIndex,
    required this.x,
    required this.y,
    required this.z,
    required this.rotX,
    required this.rotY,
    required this.rotZ,
    required this.footprintWidth,
    required this.occupiedHeight,
    required this.occupiedDepth,
    required this.orientation,
  });

  final VirtualBookSpec spec;
  final int bayIndex;
  final int compartmentIndex;
  final int orderIndex;
  final double x;
  final double y;
  final double z;
  final double rotX;
  final double rotY;
  final double rotZ;
  final double footprintWidth;
  final double occupiedHeight;
  final double occupiedDepth;
  final BookDisplayOrientation orientation;

  Map<String, dynamic> toSceneJson() => {
        ...spec.toSceneJson(),
        'bayIndex': bayIndex,
        'compartmentIndex': compartmentIndex,
        'orderIndex': orderIndex,
        'x': x,
        'y': y,
        'z': z,
        'rotX': rotX,
        'rotY': rotY,
        'rotZ': rotZ,
        'orientation': orientation.key,
      };
}

class ShelfCompartmentSpec {
  const ShelfCompartmentSpec({
    required this.bayIndex,
    required this.compartmentIndex,
    required this.floorY,
    required this.innerWidth,
    required this.innerHeight,
    required this.innerDepth,
  });

  final int bayIndex;
  final int compartmentIndex;
  final double floorY;
  final double innerWidth;
  final double innerHeight;
  final double innerDepth;
}

class ShelfLayoutResult {
  const ShelfLayoutResult({
    required this.placements,
    required this.compartments,
    required this.totalBays,
    required this.compartmentsPerBay,
    required this.bayWidthM,
    required this.compartmentHeightM,
    required this.compartmentDepthM,
    required this.boardThicknessM,
  });

  final List<PlacedBookTransform> placements;
  final List<ShelfCompartmentSpec> compartments;
  final int totalBays;
  final int compartmentsPerBay;
  final double bayWidthM;
  final double compartmentHeightM;
  final double compartmentDepthM;
  final double boardThicknessM;

  List<PlacedBookTransform> placementsForBay(int bayIndex) =>
      placements.where((p) => p.bayIndex == bayIndex).toList();

  /// Validates that zero books overlap along X/Y within the same bay &
  /// compartment, and that every book sits strictly inside compartment walls.
  bool hasCollisions() {
    final grouped = <String, List<PlacedBookTransform>>{};
    for (final p in placements) {
      grouped.putIfAbsent('${p.bayIndex}:${p.compartmentIndex}', () => []).add(p);
    }

    final halfInnerW = (bayWidthM - boardThicknessM * 2) * 0.5 + 1e-4;
    for (final entry in grouped.entries) {
      final list = entry.value;
      for (var i = 0; i < list.length; i++) {
        final a = list[i];
        if (a.x - a.footprintWidth * 0.5 < -halfInnerW ||
            a.x + a.footprintWidth * 0.5 > halfInnerW) {
          return true;
        }
        for (var j = i + 1; j < list.length; j++) {
          final b = list[j];
          final overlapX =
              (a.x - b.x).abs() < (a.footprintWidth + b.footprintWidth) * 0.5 - 1e-4;
          final overlapY =
              (a.y - b.y).abs() < (a.occupiedHeight + b.occupiedHeight) * 0.5 - 1e-4;
          if (overlapX && overlapY) {
            return true;
          }
        }
      }
    }
    return false;
  }
}

/// Deterministic, collision-aware 3D shelf layout engine placing books across
/// compartments and expanding virtual shelving bays when collections grow.
abstract final class ShelfLayoutEngine {
  static ShelfLayoutResult compute({
    required List<VirtualBookSpec> books,
    required ShelfArrangementConfig config,
    double bayWidthM = 1.48,
    double compartmentHeightM = 0.34,
    double compartmentDepthM = 0.28,
    double boardThicknessM = 0.026,
    int compartmentsPerBay = 3,
    double minGapM = 0.008,
  }) {
    final innerWidth =
        config.structure.hasSidePanels ? bayWidthM - boardThicknessM * 2 : bayWidthM;
    final usableHalfW = innerWidth * 0.5 - 0.025;
    final usableSpan = usableHalfW * 2;
    final totalHeight =
        compartmentsPerBay * compartmentHeightM + (compartmentsPerBay + 1) * boardThicknessM;

    final ordered = _orderBooks(books, config);
    final placements = <PlacedBookTransform>[];

    double floorYFor(int compartment) {
      final topIndex = (compartmentsPerBay - 1) - compartment;
      return -totalHeight * 0.5 +
          boardThicknessM +
          topIndex * (compartmentHeightM + boardThicknessM);
    }

    int bayIndex = 0;
    int compartmentIndex = 0;
    double cursorX = -usableHalfW;
    double stackHeightAccum = 0.0;
    double stackColumnWidth = 0.0;
    int orderInCompartment = 0;

    void advanceCompartment() {
      compartmentIndex++;
      if (compartmentIndex >= compartmentsPerBay) {
        compartmentIndex = 0;
        bayIndex++;
      }
      cursorX = -usableHalfW;
      stackHeightAccum = 0.0;
      stackColumnWidth = 0.0;
      orderInCompartment = 0;
    }

    for (var i = 0; i < ordered.length; i++) {
      final entry = ordered[i];
      final spec = entry.spec;
      var orientation = entry.orientation;

      // In manual mode, advance compartment only forward if user assigned a higher shelf
      if (config.arrangementMode == BookArrangementMode.manual &&
          entry.requestedCompartment != null) {
        final targetBay = entry.requestedCompartment! ~/ compartmentsPerBay;
        final targetComp = entry.requestedCompartment! % compartmentsPerBay;
        if (targetBay > bayIndex ||
            (targetBay == bayIndex && targetComp > compartmentIndex)) {
          bayIndex = targetBay;
          compartmentIndex = targetComp;
          cursorX = -usableHalfW;
          stackHeightAccum = 0.0;
          stackColumnWidth = 0.0;
          orderInCompartment = 0;
        }
      }

      if (orientation == BookDisplayOrientation.stacked) {
        final colW = math.min(spec.heightM, usableSpan * 0.45);
        final bookStackThickness = spec.thicknessM;
        final canJoinCurrentStack = stackHeightAccum > 0 &&
            stackHeightAccum + bookStackThickness <= compartmentHeightM - 0.03 &&
            cursorX + math.max(stackColumnWidth, colW) <= usableHalfW;

        if (!canJoinCurrentStack) {
          if (stackHeightAccum > 0) {
            cursorX += stackColumnWidth + minGapM * 2.2;
            stackHeightAccum = 0.0;
            stackColumnWidth = 0.0;
          }
          if (cursorX + colW > usableHalfW) {
            advanceCompartment();
          }
        }

        final colWidthActual = math.max(stackColumnWidth, colW);
        final floorY = floorYFor(compartmentIndex);
        final centerX = cursorX + colWidthActual * 0.5;
        final centerY = floorY + stackHeightAccum + bookStackThickness * 0.5;
        placements.add(
          PlacedBookTransform(
            spec: spec,
            bayIndex: bayIndex,
            compartmentIndex: compartmentIndex,
            orderIndex: orderInCompartment++,
            x: centerX,
            y: centerY,
            z: 0.02,
            rotX: math.pi * 0.5,
            rotY: (orderInCompartment.isEven ? 0.04 : -0.04),
            rotZ: math.pi * 0.5,
            footprintWidth: colWidthActual,
            occupiedHeight: bookStackThickness,
            occupiedDepth: spec.widthM,
            orientation: BookDisplayOrientation.stacked,
          ),
        );
        stackHeightAccum += bookStackThickness + 0.002;
        stackColumnWidth = colWidthActual;
        continue;
      }

      // Close any preceding stack column before upright/cover book
      if (stackHeightAccum > 0) {
        cursorX += stackColumnWidth + minGapM * 2.2;
        stackHeightAccum = 0.0;
        stackColumnWidth = 0.0;
      }

      // Cover-facing vs upright vs subtle lean footprint calculation
      final double leanAngle = orientation == BookDisplayOrientation.leaning ? 0.19 : 0.0;
      final double uprightW = orientation == BookDisplayOrientation.coverFacing
          ? spec.widthM
          : (spec.thicknessM * math.cos(leanAngle) + spec.heightM * math.sin(leanAngle));
      final double footprintW = uprightW.clamp(0.02, usableSpan);

      if (cursorX + footprintW > usableHalfW) {
        advanceCompartment();
      }

      final floorY = floorYFor(compartmentIndex);
      final centerX = cursorX + footprintW * 0.5;
      final centerY = floorY + spec.heightM * 0.5;
      final rotY = orientation == BookDisplayOrientation.coverFacing
          ? 0.0
          : -math.pi * 0.5;

      placements.add(
        PlacedBookTransform(
          spec: spec,
          bayIndex: bayIndex,
          compartmentIndex: compartmentIndex,
          orderIndex: orderInCompartment++,
          x: centerX,
          y: centerY,
          z: orientation == BookDisplayOrientation.coverFacing ? 0.025 : 0.01,
          rotX: leanAngle,
          rotY: rotY,
          rotZ: 0.0,
          footprintWidth: footprintW,
          occupiedHeight: spec.heightM,
          occupiedDepth:
              orientation == BookDisplayOrientation.coverFacing ? spec.thicknessM : spec.widthM,
          orientation: orientation,
        ),
      );
      cursorX += footprintW + minGapM;
    }

    final totalBays = math.max(1, bayIndex + 1);
    final compartments = <ShelfCompartmentSpec>[];
    for (var b = 0; b < totalBays; b++) {
      for (var c = 0; c < compartmentsPerBay; c++) {
        compartments.add(
          ShelfCompartmentSpec(
            bayIndex: b,
            compartmentIndex: c,
            floorY: floorYFor(c),
            innerWidth: innerWidth,
            innerHeight: compartmentHeightM,
            innerDepth: compartmentDepthM,
          ),
        );
      }
    }

    return ShelfLayoutResult(
      placements: placements,
      compartments: compartments,
      totalBays: totalBays,
      compartmentsPerBay: compartmentsPerBay,
      bayWidthM: bayWidthM,
      compartmentHeightM: compartmentHeightM,
      compartmentDepthM: compartmentDepthM,
      boardThicknessM: boardThicknessM,
    );
  }

  static List<_OrderedEntry> _orderBooks(
    List<VirtualBookSpec> books,
    ShelfArrangementConfig config,
  ) {
    if (config.arrangementMode == BookArrangementMode.manual &&
        config.manualPlacements.isNotEmpty) {
      final manualMap = <String, BookPlacementSpec>{
        for (final p in config.manualPlacements) p.bookId: p,
      };
      final withManual = <_OrderedEntry>[];
      final unassigned = <_OrderedEntry>[];

      for (final spec in books) {
        final manual = manualMap[spec.bookId];
        if (manual != null) {
          withManual.add(
            _OrderedEntry(
              spec: spec,
              orientation: manual.orientation,
              requestedCompartment: manual.compartmentIndex,
              manualOrder: manual.orderIndex,
            ),
          );
        } else {
          unassigned.add(
            _OrderedEntry(
              spec: spec,
              orientation: BookDisplayOrientation.upright,
            ),
          );
        }
      }

      withManual.sort((a, b) {
        final compCmp =
            (a.requestedCompartment ?? 0).compareTo(b.requestedCompartment ?? 0);
        if (compCmp != 0) return compCmp;
        return a.manualOrder.compareTo(b.manualOrder);
      });
      return [...withManual, ...unassigned];
    }

    final sorted = List<VirtualBookSpec>.from(books);
    switch (config.sortBy) {
      case ShelfSortCriterion.title:
        sorted.sort(
            (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      case ShelfSortCriterion.author:
        sorted.sort(
            (a, b) => a.author.toLowerCase().compareTo(b.author.toLowerCase()));
      case ShelfSortCriterion.readingStatus:
        sorted.sort((a, b) => a.status.index.compareTo(b.status.index));
      case ShelfSortCriterion.completionDate:
        sorted.sort((a, b) {
          final da = a.completionDate ?? DateTime.fromMillisecondsSinceEpoch(0);
          final db = b.completionDate ?? DateTime.fromMillisecondsSinceEpoch(0);
          return db.compareTo(da);
        });
      case ShelfSortCriterion.height:
        sorted.sort((a, b) => b.heightM.compareTo(a.heightM));
      case ShelfSortCriterion.thickness:
        sorted.sort((a, b) => b.thicknessM.compareTo(a.thicknessM));
      case ShelfSortCriterion.coverColor:
        sorted.sort((a, b) => a.spineColorHex.compareTo(b.spineColorHex));
      case ShelfSortCriterion.recent:
        break;
    }

    final result = <_OrderedEntry>[];
    for (var i = 0; i < sorted.length; i++) {
      final spec = sorted[i];
      final orientation = switch (config.arrangementMode) {
        BookArrangementMode.frontCoverFacing => BookDisplayOrientation.coverFacing,
        BookArrangementMode.horizontalStacks => BookDisplayOrientation.stacked,
        BookArrangementMode.spineFacing => BookDisplayOrientation.upright,
        BookArrangementMode.manual => BookDisplayOrientation.upright,
        BookArrangementMode.automatic =>
          (i > 2 && i % 7 == 6)
              ? BookDisplayOrientation.leaning
              : (i % 5 == 0 && sorted.length <= 12)
                  ? BookDisplayOrientation.coverFacing
                  : BookDisplayOrientation.upright,
      };
      result.add(_OrderedEntry(spec: spec, orientation: orientation));
    }
    return result;
  }
}

class _OrderedEntry {
  const _OrderedEntry({
    required this.spec,
    required this.orientation,
    this.requestedCompartment,
    this.manualOrder = 0,
  });

  final VirtualBookSpec spec;
  final BookDisplayOrientation orientation;
  final int? requestedCompartment;
  final int manualOrder;
}
