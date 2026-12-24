import 'dart:typed_data';

/// Availability is specific to the current account and device, never cloud state.
enum LocalBookAvailability {
  metadataOnly,
  available,
  missing,
  permissionRequired,
  incompatible,
}

/// Stable cloud edition ID, scoped to the authenticated account.
class LocalBookKey {
  const LocalBookKey({required this.accountId, required this.editionId});
  final String accountId;
  final String editionId;

  @override
  bool operator ==(Object other) =>
      other is LocalBookKey &&
      other.accountId == accountId &&
      other.editionId == editionId;

  @override
  int get hashCode => Object.hash(accountId, editionId);
}

/// Implementations must not upload bytes or mutate cloud library records.
/// Availability must be checked against actual storage, not just a saved mapping.
abstract class LocalBookStore {
  Future<LocalBookAvailability> availability(LocalBookKey key);

  /// Import a validated file locally. Stream chunks to avoid buffering audiobooks.
  /// The caller must verify the edition before linking.
  Future<void> importFile(
    LocalBookKey key, {
    required Stream<Uint8List> chunks,
    required String fileName,
    required int byteLength,
  });

  /// Read a local byte range; end is exclusive.
  Stream<Uint8List> read(LocalBookKey key, {int start = 0, int? end});

  /// Remove local bytes only. Keep metadata, annotations and progress intact.
  Future<void> remove(LocalBookKey key);

  /// Remove only the specified account's local files on this device.
  Future<void> clearAccount(String accountId);
}
