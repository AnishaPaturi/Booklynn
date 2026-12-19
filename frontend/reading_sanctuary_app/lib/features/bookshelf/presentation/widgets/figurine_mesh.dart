part of 'figurine_studio_modal.dart';

void paintShelfFigure(Canvas canvas, Size size, FigurineSpec spec) =>
    _FigureMesh(spec).paint(canvas, size);

/// Tessellated ellipsoids in a common 3D space, with painter's depth ordering.
/// No frame loop: a new pose or camera angle invalidates the mesh.
class _FigureMesh extends CustomPainter {
  _FigureMesh(this.spec);
  final FigurineSpec spec;
  @override
  bool shouldRepaint(_FigureMesh old) => old.spec != spec;

  @override
  void paint(Canvas canvas, Size size) {
    final faces = <({double z, Path path, Color color})>[];
    final angle = spec.rotationYDeg.isFinite
        ? spec.rotationYDeg * math.pi / 180
        : 0.0;
    final turn = Matrix4.rotationY(angle);
    final sitting = const {
      'DANGLING_LEGS',
      'SITTING_EDGE',
      'SITTING_BOOK_STACK'
    }.contains(spec.pose);
    final lean = spec.pose == 'LEANING' ? -.18 : 0.0;
    final holding =
        spec.pose == 'HOLDING_BOOK' || spec.heldAccessory == 'open_book';
    // Standing leg links total .365; the boot extends another .055.
    final hip =
        sitting ? (spec.pose == 'SITTING_BOOK_STACK' ? .24 : .085) : .42;
    if (size.isEmpty || !size.width.isFinite || !size.height.isFinite) return;
    // Reserve room below the seat for edge poses so dangling feet are
    // not clipped by the preview's bottom boundary.
    final edgePose = sitting && spec.pose != 'SITTING_BOOK_STACK';
    final unit = size.height * .86;
    final baseline = size.height - (edgePose ? unit * .20 : 0.0);
    Vector3 body(double x, double y, double z) =>
        Vector3(x + lean * (y - hip), y, z);
    Offset project(Vector3 v) {
      final f = unit / (1 - v.z * .24);
      return Offset(
          size.width / 2 + v.x * f, baseline - (v.y - v.z * .08) * f);
    }

    void solid(Vector3 center, double rx, double ry, double rz, Color color,
        {double pitch = 0, double roll = 0, bool box = false}) {
      final local = Matrix4.identity()
        ..rotateZ(roll)
        ..rotateX(pitch);
      Vector3 point(double x, double y, double z) => turn.transformed3(
          center + local.transformed3(Vector3(x * rx, y * ry, z * rz)));
      void face(Vector3 a, Vector3 b, Vector3 c, Vector3 d) {
        final normal = (b - a).cross(d - a)..normalize();
        final brightness = (.78 +
                .22 * normal.dot(Vector3(-.4, .7, .6)).abs() +
                .12 * normal.y)
            .clamp(.45, 1.0);
        final path = Path()
          ..addPolygon([project(a), project(b), project(c), project(d)], true);
        faces.add((
          z: (a.z + b.z + c.z + d.z) / 4,
          path: path,
          color: Color.lerp(Colors.black, color, brightness)!
        ));
      }

      if (box) {
        final p = [
          for (int i = 0; i < 8; i++)
            point(i.isOdd ? 1 : -1, i & 2 == 0 ? -1 : 1, i & 4 == 0 ? -1 : 1)
        ];
        for (final f in const [
          [0, 1, 3, 2],
          [4, 5, 7, 6],
          [0, 2, 6, 4],
          [1, 3, 7, 5],
          [0, 1, 5, 4],
          [2, 3, 7, 6]
        ]) {
          face(p[f[0]], p[f[1]], p[f[2]], p[f[3]]);
        }
        return;
      }
      final grid = [
        for (int i = 0; i <= 9; i++)
          [
            for (int j = 0; j <= 16; j++)
              point(
                  math.sin(math.pi * i / 9) * math.cos(math.pi * j / 8),
                  math.cos(math.pi * i / 9),
                  math.sin(math.pi * i / 9) * math.sin(math.pi * j / 8))
          ]
      ];
      for (int i = 0; i < 9; i++) {
        for (int j = 0; j < 16; j++) {
          face(grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]);
        }
      }
    }

    // Rigid links use local pitch about their proximal joint. The distal
    // endpoint becomes the next pivot so hands and props follow the wrist.
    Vector3 link(Vector3 start, double length, double angle, double radius,
        Color color) {
      final delta =
          Vector3(0, -length * math.cos(angle), length * math.sin(angle));
      solid(start + delta * .5, radius, length * .62, radius, color,
          pitch: -angle);
      return start + delta;
    }

    const boots = Color(0xff31283c);
    if (spec.pose == 'SITTING_BOOK_STACK') {
      for (int i = 0; i < 3; i++) {
        solid(Vector3(0, .04 + i * .08, 0), .23, .04, .14,
            i.isEven ? spec.outfitColor : const Color(0xffbb8751),
            box: true);
      }
    }
    solid(body(0, hip + .125, 0), .145, .205, .092, spec.outfitColor);
    solid(body(0, hip + .46, 0), .196, .205, .18, spec.skinColor);
    solid(body(0, hip + .565, -.068), .21, .14, .175, spec.hairColor);
    solid(body(0, hip + .40, .178), .034, .008, .008, const Color(0xff8c4b49),
        roll: spec.expression == 'SMIRK' ? 0.22 : 0);
    for (final side in [-1.0, 1.0]) {
      solid(body(side * .18, hip + .475, -.014), .042, .101, .104,
          spec.hairColor);
      solid(body(side * .078, hip + .46, .175), .024,
          spec.expression == 'SERENE' ? .006 : .032, .015, spec.eyeColor);
      solid(body(side * .078, hip + .46, .19), .012,
          spec.expression == 'SERENE' ? .004 : .021, .01, boots);
      solid(body(side * .078, hip + .515, .18), .04, .009, .01, spec.hairColor,
          roll: spec.expression == 'FIERCE'
              ? side * .32
              : spec.expression == 'BROODING'
                  ? side * .16
                  : 0);
      final x = side * .068;
      final sideName = side < 0 ? 'Left' : 'Right';
      final knee = link(Vector3(x, hip, 0), .185, sitting ? math.pi / 2 : 0,
          .06, spec.outfitColor);
      final ankle = link(
          knee,
          .18,
          spec.angle('$sideName knee') +
              (spec.pose == 'DANGLING_LEGS' ? side * .26 : 0),
          .046,
          boots);
      solid(ankle + Vector3(0, 0, .03), .054, .055, .084, boots);
      final shoulder = spec.angle('$sideName shoulder') + (holding ? .35 : 0);
      final elbow = link(body(side * .157, hip + .255, 0), .155, shoulder, .05,
          spec.outfitColor);
      final hand = link(
          elbow,
          .145,
          shoulder + spec.angle('$sideName elbow') + (holding ? 1.28 : .20),
          .045,
          spec.outfitColor);
      solid(hand, .046, .05, .046, spec.skinColor);
      if (side > 0) {
        if (spec.heldAccessory == 'sword') {
          solid(hand + Vector3(0, .145, .055), .014, .204, .012,
              const Color(0xffdce5f8),
              box: true);
          solid(hand + Vector3(0, .048, .055), .068, .012, .018,
              const Color(0xffefbd66),
              box: true);
        } else if (spec.heldAccessory == 'lantern') {
          final base = hand + Vector3(0, -.115, .035);
          solid(base, .065, .085, .055, const Color(0xffffca58), box: true);
          for (final y in [-.08, .08]) {
            solid(base + Vector3(0, y, 0), .072, .014, .061, boots, box: true);
          }
        } else if (holding) {
          final center = hand + Vector3(-.15, .02, .025);
          solid(center, .15, .09, .023, const Color(0xffebbe62),
              box: true, pitch: -.22);
          solid(center + Vector3(0, .005, .026), .135, .08, .009,
              const Color(0xfffff3d5),
              box: true, pitch: -.22);
        }
      }
    }
    faces.sort((a, b) => a.z.compareTo(b.z));
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(size.width / 2, baseline - 1),
            width: unit * .41,
            height: unit * .075),
        Paint()..color = const Color(0x3327143b));
    final paint = Paint()..isAntiAlias = true;
    for (final f in faces) {
      canvas.drawPath(f.path, paint..color = f.color);
    }
  }
}
