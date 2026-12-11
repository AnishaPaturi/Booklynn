import '../../../shared/models/book.dart';

enum BookBinding { paperback, hardcover }

enum BookMeshPart { frontCover, backCover, spine, pages }

enum BookFace { front, back, spine, foreEdge, top, bottom }

/// Dimensions in millimetres, with width measured from spine to fore edge.
final class BookDimensions {
  const BookDimensions._(
      this.width, this.height, this.thickness, this.estimated);

  factory BookDimensions.resolve({
    required int pages,
    required BookBinding binding,
    double? width,
    double? height,
    double? thickness,
  }) {
    double? valid(double? value, double min, double max) =>
        value != null && value.isFinite && value >= min && value <= max
            ? value
            : null;
    final officialWidth = valid(width, 40, 450);
    final officialHeight = valid(height, 65, 550);
    final officialThickness = valid(thickness, 2, 160);
    final hardback = binding == BookBinding.hardcover;
    final pageCount = pages > 0 ? pages : 240;
    final estimatedThickness =
        ((pageCount / 2) * 0.105 + (hardback ? 5.0 : 1.6)).clamp(3.0, 160.0);
    return BookDimensions._(
      officialWidth ?? (hardback ? 153 : 129),
      officialHeight ?? (hardback ? 229 : 198),
      officialThickness ?? estimatedThickness,
      officialWidth == null ||
          officialHeight == null ||
          officialThickness == null,
    );
  }

  final double width;
  final double height;
  final double thickness;
  final bool estimated;
}

enum ArtworkOrigin { catalogueProvided, existingCover, generated }

/// Existing database covers have no guaranteed association with an edition.
final class VirtualBookArtwork {
  const VirtualBookArtwork({required this.origin, this.reference});

  final ArtworkOrigin origin;
  final String? reference;
}

final class VirtualBook {
  const VirtualBook({
    required this.id,
    required this.title,
    required this.author,
    required this.description,
    required this.binding,
    required this.dimensions,
    required this.front,
    this.back = const VirtualBookArtwork(origin: ArtworkOrigin.generated),
    this.spine = const VirtualBookArtwork(origin: ArtworkOrigin.generated),
    this.coverPalette = const [],
  });

  factory VirtualBook.fromBook(Book book) {
    final ownCover = book.effectiveCoverUrl;
    final catalogueCover =
        book.catalogueEditionId == null ? null : book.originalCoverReferenceUrl;
    final cover = ownCover ?? catalogueCover;
    return VirtualBook(
      id: book.id,
      title: book.title,
      author: book.author,
      description: book.description,
      binding: BookBinding.paperback,
      dimensions: BookDimensions.resolve(
          pages: book.pages, binding: BookBinding.paperback),
      front: VirtualBookArtwork(
        origin: cover == null
            ? ArtworkOrigin.generated
            : ownCover == null
                ? ArtworkOrigin.catalogueProvided
                : ArtworkOrigin.existingCover,
        reference: cover,
      ),
      coverPalette:
          List.unmodifiable(book.coverColors.map((color) => color.toARGB32())),
    );
  }

  final String id;
  final String title;
  final String author;
  final String description;
  final BookBinding binding;
  final BookDimensions dimensions;
  final VirtualBookArtwork front;
  final VirtualBookArtwork back;
  final VirtualBookArtwork spine;
  final List<int> coverPalette;

  /// A closed book assembled from independently addressable meshes.
  /// Coordinates are right-handed, with +Y up and +Z toward the front cover.
  List<BookMeshBox> buildGeometry() {
    final hardcover = binding == BookBinding.hardcover;
    final cover =
        (hardcover ? 2.4 : 0.55).clamp(0.35, dimensions.thickness / 3);
    final inset = hardcover ? 2.3 : 0.5;
    final halfWidth = dimensions.width / 2;
    final halfHeight = dimensions.height / 2;
    final halfDepth = dimensions.thickness / 2;
    final spineWidth = hardcover ? 3.1 : 0.85;
    return [
      BookMeshBox(
          BookMeshPart.frontCover,
          (-halfWidth, -halfHeight, halfDepth - cover),
          (halfWidth, halfHeight, halfDepth)),
      BookMeshBox(BookMeshPart.backCover, (-halfWidth, -halfHeight, -halfDepth),
          (halfWidth, halfHeight, -halfDepth + cover)),
      BookMeshBox(
          BookMeshPart.spine,
          (-halfWidth, -halfHeight, -halfDepth + cover),
          (-halfWidth + spineWidth, halfHeight, halfDepth - cover)),
      BookMeshBox(
          BookMeshPart.pages,
          (-halfWidth + spineWidth, -halfHeight + inset, -halfDepth + cover),
          (halfWidth - inset, halfHeight - inset, halfDepth - cover)),
    ];
  }
}

typedef BookVector = (double x, double y, double z);

/// A quad with counterclockwise winding when viewed from outside the object.
typedef BookQuad = (
  BookVector bottomLeft,
  BookVector bottomRight,
  BookVector topRight,
  BookVector topLeft
);

final class BookMeshBox {
  const BookMeshBox(this.part, this.min, this.max);

  final BookMeshPart part;
  final BookVector min;
  final BookVector max;

  static const indices = [0, 1, 2, 0, 2, 3];
  static const textureCoordinates = [
    (0.0, 1.0),
    (1.0, 1.0),
    (1.0, 0.0),
    (0.0, 0.0)
  ];

  BookQuad vertices(BookFace face) {
    final (left, bottom, back) = min;
    final (right, top, front) = max;
    return switch (face) {
      BookFace.front => (
          (left, bottom, front),
          (right, bottom, front),
          (right, top, front),
          (left, top, front)
        ),
      BookFace.back => (
          (right, bottom, back),
          (left, bottom, back),
          (left, top, back),
          (right, top, back)
        ),
      BookFace.spine => (
          (left, bottom, back),
          (left, bottom, front),
          (left, top, front),
          (left, top, back)
        ),
      BookFace.foreEdge => (
          (right, bottom, front),
          (right, bottom, back),
          (right, top, back),
          (right, top, front)
        ),
      BookFace.top => (
          (left, top, front),
          (right, top, front),
          (right, top, back),
          (left, top, back)
        ),
      BookFace.bottom => (
          (left, bottom, back),
          (right, bottom, back),
          (right, bottom, front),
          (left, bottom, front)
        ),
    };
  }

  BookVector normal(BookFace face) => switch (face) {
        BookFace.front => (0, 0, 1),
        BookFace.back => (0, 0, -1),
        BookFace.spine => (-1, 0, 0),
        BookFace.foreEdge => (1, 0, 0),
        BookFace.top => (0, 1, 0),
        BookFace.bottom => (0, -1, 0),
      };
}
