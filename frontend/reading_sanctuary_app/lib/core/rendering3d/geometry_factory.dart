import 'dart:math' as math;
import 'dart:typed_data';

import 'package:vector_math/vector_math_64.dart';

enum SanctuaryIndexType { uint32 }

/// Reusable procedural 3D triangle mesh container holding indexed vertices,
/// vertex normals, and UV coordinates.
class ProceduralMeshData {
  const ProceduralMeshData({
    required this.vertices,
    required this.normals,
    required this.uvs,
    required this.indices,
    this.indexType = SanctuaryIndexType.uint32,
  });

  final Float32List vertices;
  final Float32List normals;
  final Float32List uvs;
  final Uint32List indices;
  final SanctuaryIndexType indexType;

  int get vertexCount => vertices.length ~/ 3;
  int get triangleCount => indices.length ~/ 3;
}

/// Pure-Dart procedural 3D mesh generators matching Booklynn's architectural
/// primitives (hardcover book boards, curved spines, arched pages, cylinders,
/// spheres, cones, and studio planes).
abstract final class SanctuaryGeometryFactory {
  static ProceduralMeshData box({
    required double width,
    required double height,
    required double depth,
  }) {
    final hx = width * 0.5;
    final hy = height * 0.5;
    final hz = depth * 0.5;

    final vertices = Float32List.fromList([
      // Front (+Z)
      -hx, -hy, hz, hx, -hy, hz, hx, hy, hz, -hx, hy, hz,
      // Back (-Z)
      hx, -hy, -hz, -hx, -hy, -hz, -hx, hy, -hz, hx, hy, -hz,
      // Top (+Y)
      -hx, hy, hz, hx, hy, hz, hx, hy, -hz, -hx, hy, -hz,
      // Bottom (-Y)
      -hx, -hy, -hz, hx, -hy, -hz, hx, -hy, hz, -hx, -hy, hz,
      // Right (+X)
      hx, -hy, hz, hx, -hy, -hz, hx, hy, -hz, hx, hy, hz,
      // Left (-X)
      -hx, -hy, -hz, -hx, -hy, hz, -hx, hy, hz, -hx, hy, -hz,
    ]);

    final normals = Float32List.fromList([
      0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1,
      0, 0, -1, 0, 0, -1, 0, 0, -1, 0, 0, -1,
      0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1, 0,
      0, -1, 0, 0, -1, 0, 0, -1, 0, 0, -1, 0,
      1, 0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0,
      -1, 0, 0, -1, 0, 0, -1, 0, 0, -1, 0, 0,
    ]);

    final uvs = Float32List.fromList([
      for (var face = 0; face < 6; face++) ...[0, 0, 1, 0, 1, 1, 0, 1],
    ]);

    final indices = Uint32List.fromList([
      for (var face = 0; face < 6; face++) ...[
        face * 4,
        face * 4 + 1,
        face * 4 + 2,
        face * 4,
        face * 4 + 2,
        face * 4 + 3,
      ],
    ]);

    return ProceduralMeshData(
      vertices: vertices,
      normals: normals,
      uvs: uvs,
      indices: indices,
    );
  }

  /// Builds a curved double-walled vertical book spine spanning PI radians.
  static ProceduralMeshData curvedSpine({
    required double radius,
    required double height,
    double thickness = 0.014,
    int segments = 12,
  }) {
    final positions = <double>[];
    final normals = <double>[];
    final uvs = <double>[];
    final indices = <int>[];

    final hy = height * 0.5;
    final outerR = radius + thickness * 0.5;
    final innerR = math.max(0.005, radius - thickness * 0.5);

    for (var i = 0; i <= segments; i++) {
      final t = i / segments;
      final angle = (math.pi * 0.5) + t * math.pi;
      final nx = math.cos(angle);
      final nz = math.sin(angle);
      positions.addAll([nx * outerR, -hy, nz * outerR]);
      normals.addAll([nx, 0, nz]);
      uvs.addAll([t, 0]);
      positions.addAll([nx * outerR, hy, nz * outerR]);
      normals.addAll([nx, 0, nz]);
      uvs.addAll([t, 1]);
    }
    for (var i = 0; i < segments; i++) {
      final b0 = i * 2;
      final t0 = b0 + 1;
      final b1 = b0 + 2;
      final t1 = b0 + 3;
      indices.addAll([b0, b1, t1, b0, t1, t0]);
    }

    final innerBase = positions.length ~/ 3;
    for (var i = 0; i <= segments; i++) {
      final t = i / segments;
      final angle = (math.pi * 0.5) + t * math.pi;
      final nx = math.cos(angle);
      final nz = math.sin(angle);
      positions.addAll([nx * innerR, -hy, nz * innerR]);
      normals.addAll([-nx, 0, -nz]);
      uvs.addAll([t, 0]);
      positions.addAll([nx * innerR, hy, nz * innerR]);
      normals.addAll([-nx, 0, -nz]);
      uvs.addAll([t, 1]);
    }
    for (var i = 0; i < segments; i++) {
      final b0 = innerBase + i * 2;
      final t0 = b0 + 1;
      final b1 = b0 + 2;
      final t1 = b0 + 3;
      indices.addAll([b0, t1, b1, b0, t0, t1]);
    }

    return ProceduralMeshData(
      vertices: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      uvs: Float32List.fromList(uvs),
      indices: Uint32List.fromList(indices),
    );
  }

  /// Builds an arched page leaf extending from the spine hinge at `x = 0`.
  static ProceduralMeshData archedPageSheet({
    required double width,
    required double height,
    double archHeight = 0.032,
    int columns = 10,
  }) {
    final positions = <double>[];
    final normals = <double>[];
    final uvs = <double>[];
    final indices = <int>[];

    final hy = height * 0.5;
    for (var i = 0; i <= columns; i++) {
      final u = i / columns;
      final x = u * width;
      final z = math.sin(u * math.pi) * archHeight;
      final dzdx = (math.pi / width) * math.cos(u * math.pi) * archHeight;
      final normal = Vector3(-dzdx, 0, 1).normalized();

      positions.addAll([x, -hy, z]);
      normals.addAll([normal.x, normal.y, normal.z]);
      uvs.addAll([u, 0]);

      positions.addAll([x, hy, z]);
      normals.addAll([normal.x, normal.y, normal.z]);
      uvs.addAll([u, 1]);
    }

    for (var i = 0; i < columns; i++) {
      final b0 = i * 2;
      final t0 = b0 + 1;
      final b1 = b0 + 2;
      final t1 = b0 + 3;
      indices.addAll([b0, b1, t1, b0, t1, t0]);
    }

    return ProceduralMeshData(
      vertices: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      uvs: Float32List.fromList(uvs),
      indices: Uint32List.fromList(indices),
    );
  }

  static ProceduralMeshData cylinder({
    required double radius,
    required double length,
    int radialSegments = 18,
  }) {
    final positions = <double>[];
    final normals = <double>[];
    final uvs = <double>[];
    final indices = <int>[];
    final hy = length * 0.5;

    for (var i = 0; i <= radialSegments; i++) {
      final u = i / radialSegments;
      final angle = u * math.pi * 2.0;
      final cosA = math.cos(angle);
      final sinA = math.sin(angle);
      positions.addAll([cosA * radius, -hy, sinA * radius]);
      normals.addAll([cosA, 0, sinA]);
      uvs.addAll([u, 0]);
      positions.addAll([cosA * radius, hy, sinA * radius]);
      normals.addAll([cosA, 0, sinA]);
      uvs.addAll([u, 1]);
    }
    for (var i = 0; i < radialSegments; i++) {
      final b0 = i * 2;
      final t0 = b0 + 1;
      final b1 = b0 + 2;
      final t1 = b0 + 3;
      indices.addAll([b0, t0, b1, b1, t0, t1]);
    }

    return ProceduralMeshData(
      vertices: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      uvs: Float32List.fromList(uvs),
      indices: Uint32List.fromList(indices),
    );
  }

  static ProceduralMeshData sphere({
    required double radius,
    int bands = 16,
  }) {
    final positions = <double>[];
    final normals = <double>[];
    final uvs = <double>[];
    final indices = <int>[];

    for (var lat = 0; lat <= bands; lat++) {
      final v = lat / bands;
      final theta = v * math.pi;
      final sinT = math.sin(theta);
      final cosT = math.cos(theta);
      for (var lon = 0; lon <= bands; lon++) {
        final u = lon / bands;
        final phi = u * math.pi * 2.0;
        final nx = math.cos(phi) * sinT;
        final ny = cosT;
        final nz = math.sin(phi) * sinT;
        positions.addAll([nx * radius, ny * radius, nz * radius]);
        normals.addAll([nx, ny, nz]);
        uvs.addAll([u, v]);
      }
    }

    final stride = bands + 1;
    for (var lat = 0; lat < bands; lat++) {
      for (var lon = 0; lon < bands; lon++) {
        final a = lat * stride + lon;
        final b = a + stride;
        indices.addAll([a, b, a + 1, b, b + 1, a + 1]);
      }
    }

    return ProceduralMeshData(
      vertices: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      uvs: Float32List.fromList(uvs),
      indices: Uint32List.fromList(indices),
    );
  }

  static ProceduralMeshData cone({
    required double radius,
    required double height,
    int radialSegments = 18,
  }) {
    final positions = <double>[];
    final normals = <double>[];
    final uvs = <double>[];
    final indices = <int>[];
    final hy = height * 0.5;
    final slope = radius / math.max(height, 0.001);

    for (var i = 0; i <= radialSegments; i++) {
      final u = i / radialSegments;
      final angle = u * math.pi * 2.0;
      final cosA = math.cos(angle);
      final sinA = math.sin(angle);
      final n = Vector3(cosA, slope, sinA).normalized();
      positions.addAll([cosA * radius, -hy, sinA * radius]);
      normals.addAll([n.x, n.y, n.z]);
      uvs.addAll([u, 0]);

      positions.addAll([0, hy, 0]);
      normals.addAll([n.x, n.y, n.z]);
      uvs.addAll([u, 1]);
    }
    for (var i = 0; i < radialSegments; i++) {
      final base0 = i * 2;
      final tip0 = base0 + 1;
      final base1 = base0 + 2;
      indices.addAll([base0, tip0, base1]);
    }

    return ProceduralMeshData(
      vertices: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      uvs: Float32List.fromList(uvs),
      indices: Uint32List.fromList(indices),
    );
  }

  static ProceduralMeshData plane({
    required double width,
    required double depth,
  }) {
    final hx = width * 0.5;
    final hz = depth * 0.5;
    return ProceduralMeshData(
      vertices: Float32List.fromList([
        -hx, 0, hz,
        hx, 0, hz,
        hx, 0, -hz,
        -hx, 0, -hz,
      ]),
      normals: Float32List.fromList([
        0, 1, 0,
        0, 1, 0,
        0, 1, 0,
        0, 1, 0,
      ]),
      uvs: Float32List.fromList([
        0, 0,
        1, 0,
        1, 1,
        0, 1,
      ]),
      indices: Uint32List.fromList([0, 1, 2, 0, 2, 3]),
    );
  }
}
