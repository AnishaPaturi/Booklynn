import '../book_discovery/services/local_device_books_service.dart';
import '../library/data/services/local_book_import_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../core/widgets/book_cover.dart';
import '../../core/widgets/clay_components.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/book.dart';
import '../../shared/services/providers.dart';
import '../../shared/utils/book_file_navigation.dart';
import '../audiobook/presentation/providers/audiobook_library_provider.dart';
import '../audiobook/presentation/providers/audiobook_providers.dart';
import '../audiobook/presentation/widgets/clay_audio_player_view.dart';
import '../bookshelf/presentation/widgets/book_delete_dialog.dart';
import '../dnf/screens/dnf_cinematic_screen.dart';
import '../offline/presentation/widgets/offline_download_button.dart';
import 'widgets/edit_book_metadata_sheet.dart';

class BookDetailsScreen extends ConsumerStatefulWidget {
  const BookDetailsScreen({super.key, required this.bookId});
  final String bookId;
  @override
  ConsumerState<BookDetailsScreen> createState() => _BookDetailsScreenState();
}

class _BookDetailsScreenState extends ConsumerState<BookDetailsScreen> {
  // Session-only until the review/ratings model exists in a later milestone.
  final Map<String, int> _ratings = {
    'Spice': 0,
    'Fluff': 0,
    'Tear': 0,
    'Humor': 0
  };
  int? _selectedFormat;
  bool? _readAgain;
  bool? _isFavoriteOverride;

  void _showEnlargedCover(BuildContext context, Book book) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              constraints: const BoxConstraints(maxWidth: 380, maxHeight: 560),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.55),
                    blurRadius: 30,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: BookCover(book: book, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  icon: const Icon(Icons.close_rounded,
                      color: Colors.white, size: 22),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openEditMetadata(BuildContext context, Book book) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EditBookMetadataSheet(book: book),
    );
  }

  Future<void> _handleDeleteBook(BuildContext context, Book book) async {
    final confirmed = await showBookDeleteDialog(context, book);
    if (!confirmed || !context.mounted) return;

    try {
      await ref.read(booksProvider.notifier).moveToDeleted(book.id);
      if (!context.mounted) return;

      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/library');
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('"${book.title}" moved to Trash'),
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          action: SnackBarAction(
            label: 'Undo',
            textColor: ClayColors.primaryPurple,
            onPressed: () {
              ref.read(booksProvider.notifier).restoreBook(book.id);
            },
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not delete book: $error'),
          backgroundColor: const Color(0xFF8B2635),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _removeBookFiles(Book book) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove book files?'),
        content: const Text(
            'Booklynn will remove its copies from this device. Your cover, shelf entry and reading history stay.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Remove files')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await LocalDeviceBooksService().removeManagedFiles(book.id);
      if (!mounted) return;
      ref.invalidate(booksProvider);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Book files removed.')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Some book files could not be removed.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ref.watch(booksProvider).when(
          loading: () => const Scaffold(
            backgroundColor: ClayColors.background,
            body: Center(
                child: CircularProgressIndicator(color: ClayColors.deepPurple)),
          ),
          error: (e, _) => Scaffold(
            backgroundColor: ClayColors.background,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_rounded,
                    color: ClayColors.textDark),
                onPressed: () =>
                    context.canPop() ? context.pop() : context.go('/library'),
              ),
            ),
            body: const EmptyState(
                icon: Icons.error_outline, message: 'Could not load book.'),
          ),
          data: (books) {
            final matches = books.where((b) => b.id == widget.bookId);
            if (matches.isEmpty) {
              return Scaffold(
                backgroundColor: ClayColors.background,
                appBar: AppBar(
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  leading: IconButton(
                    icon: const Icon(Icons.arrow_back_rounded,
                        color: ClayColors.textDark),
                    onPressed: () => context.canPop()
                        ? context.pop()
                        : context.go('/library'),
                  ),
                ),
                body: const EmptyState(
                    icon: Icons.search_off, message: 'Book not found.'),
              );
            }
            final b = matches.first;

            void setStatus(ReadingStatus s) {
              if (s == ReadingStatus.dnf) {
                DnfCinematicScreen.trigger(
                  context,
                  book: b,
                  previousStatus: b.status,
                );
                return;
              }
              ref.read(booksProvider.notifier).setStatus(b.id, s);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('"${b.title}" moved to ${s.label}'),
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
              );
            }

            Future<void> updatePage() async {
              if (b.pages <= 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text('This edition has no fixed page count.')),
                );
                return;
              }
              final page = await showDialog<int>(
                context: context,
                builder: (_) =>
                    _PageKeypad(current: b.currentPage, total: b.pages),
              );
              if (page != null && mounted) {
                ref
                    .read(booksProvider.notifier)
                    .setProgress(b.id, page / b.pages);
              }
            }

            final attachments =
                b.files.where((file) => file.id.trim().isNotEmpty);
            final localAudioMatches = ref
                .watch(visibleLocalAudiobooksProvider)
                .where((audio) => matchesAudiobookEdition(b, audio))
                .take(2)
                .toList();
            final localAudio =
                localAudioMatches.length == 1 ? localAudioMatches.single : null;
            final hasAttachedAudio =
                attachments.any((file) => file.format.isAudio);
            final formats = [
              (
                'PDF',
                Icons.menu_book_rounded,
                attachments.any((file) => file.format == BookFileFormat.pdf),
                BookFileFormat.pdf,
              ),
              (
                'EPUB',
                Icons.tablet_mac_rounded,
                attachments.any((file) => file.format == BookFileFormat.epub),
                BookFileFormat.epub,
              ),
              (
                'Audiobook',
                Icons.headphones_rounded,
                hasAttachedAudio || localAudio != null,
                null,
              ),
              for (final documentFormat in [
                BookFileFormat.docx,
                BookFileFormat.txt
              ])
                if (attachments.any((file) => file.format == documentFormat))
                  (
                    documentFormat.label,
                    Icons.description_rounded,
                    true,
                    documentFormat
                  ),
            ];

            Future<void> playAudiobook() async {
              if (hasAttachedAudio) {
                await openBookAudio(context, b);
              } else if (localAudio != null) {
                final playback = ref.read(audiobookPlaybackServiceProvider);
                try {
                  if (playback.currentBook?.id != localAudio.id) {
                    await playback.loadAudiobook(
                        book: localAudio, autoPlay: false);
                  }
                  if (context.mounted) {
                    final id = Uri.encodeComponent(localAudio.id);
                    await context.push('/audiobooks/$id/player');
                  }
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Could not open the audiobook.')),
                    );
                  }
                }
              }
            }

            final preferredFormat = formats.indexWhere((format) => format.$3);
            final selection = _selectedFormat;
            final format = selection != null &&
                    selection < formats.length &&
                    formats[selection].$3
                ? selection
                : preferredFormat;

            final isFav = _isFavoriteOverride ?? ((b.rating ?? 0) >= 4.0);

            final selectedDocument = format >= 0 ? formats[format].$4 : null;

            final readActionBtn = Container(
              height: 44,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF6B52CB),
                    Color(0xFF5337B0),
                    Color(0xFF472C9E),
                  ],
                ),
                border: Border.all(
                  color: const Color(0xFF8C76E2).withValues(alpha: 0.7),
                  width: 1,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x454B2FA8),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: ElevatedButton.icon(
                onPressed: () {
                  if (format < 0 &&
                      (b.status == ReadingStatus.completed ||
                          b.status == ReadingStatus.dnf)) {
                    context.push('/library/add');
                    return;
                  }
                  if (format == 2) {
                    playAudiobook();
                  } else if (selectedDocument != null) {
                    openBookInFormat(context, b, format: selectedDocument);
                  } else {
                    openBookDocument(context, b);
                  }
                },
                icon: Icon(
                  format == 2
                      ? Icons.headphones_rounded
                      : Icons.menu_book_rounded,
                  color: Colors.white,
                  size: 18,
                ),
                label: Text(
                  format == 2
                      ? 'Listen Now'
                      : (format < 0 &&
                              (b.status == ReadingStatus.completed ||
                                  b.status == ReadingStatus.dnf))
                          ? 'Re-upload a file'
                          : (b.progress > 0 ? 'Continue Reading' : 'Read Now'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: Colors.white,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: const StadiumBorder(),
                ),
              ),
            );

            final ttsActionBtn = _ClayWhiteActionPill(
              icon: format == 2
                  ? Icons.headphones_rounded
                  : Icons.record_voice_over_rounded,
              label: format == 2 ? 'Audiobook' : 'Text-to-Speech',
              iconColor: const Color(0xFF4B328A),
              onPressed: () {
                if (format == 2) {
                  playAudiobook();
                } else {
                  BookFile? docFile;
                  for (final file in b.files) {
                    if (file.format == selectedDocument) {
                      docFile = file;
                      break;
                    }
                  }
                  docFile ??=
                      b.files.where((f) => !f.format.isAudio).firstOrNull;
                  if (docFile == null || docFile.id.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'No readable file is attached to "${b.title}". Please upload the file again.',
                        ),
                      ),
                    );
                    return;
                  }
                  final formatName = docFile.format.label;
                  context.pushNamed(
                    'readAloud',
                    pathParameters: {'bookId': b.id},
                    queryParameters: {
                      'file': docFile.id,
                      'title': b.title,
                      'author': b.author,
                      'format': formatName,
                    },
                  );
                }
              },
            );

            final updatePageBtn = _ClayWhiteActionPill(
              icon: Icons.dialpad_rounded,
              label: 'Update page',
              iconColor: const Color(0xFF281B45),
              onPressed: updatePage,
            );

            final downloadable = attachments
                .where((file) => format == 2
                    ? file.format.isAudio
                    : file.format == selectedDocument)
                .firstOrNull;
            final downloadBtn = usesAndroidLocalLibrary ||
                    downloadable == null ||
                    b.id.startsWith('local_')
                ? const SizedBox.shrink()
                : OfflineDownloadButton(
                    bookId: b.id,
                    fileId: downloadable.id,
                    bookTitle: b.title,
                    fileName: downloadable.fileName,
                    format: downloadable.format.label,
                    isClayPill: true,
                  );
            final originalLocations = b.id.startsWith('local_')
                ? attachments
                    .map((file) => file.id)
                    .where(
                        (path) => path.isNotEmpty && !path.startsWith('web://'))
                    .toSet()
                : const <String>{};

            return Scaffold(
              backgroundColor: const Color(0xFFECE7FA),
              body: Container(
                width: double.infinity,
                height: double.infinity,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFFEEEAFD),
                      Color(0xFFF3F0FD),
                      Color(0xFFE9E3F9),
                    ],
                  ),
                ),
                child: Stack(
                  children: [
                    const Positioned.fill(
                      child: IgnorePointer(
                        child: _BookDetailsBackdropSparkles(),
                      ),
                    ),
                    SafeArea(
                      child: Column(
                        children: [
                          // Top Clay Action Bar: Back | Edit | Delete | Favorite
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
                            child: Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 760),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    _ClayTopSquareBtn(
                                      icon: Icons.arrow_back_rounded,
                                      tooltip: 'Back',
                                      colors: const [
                                        Color(0xFFEDE7FC),
                                        Color(0xFFD8CEF4),
                                      ],
                                      iconColor: const Color(0xFF2E1E52),
                                      shadowColor: const Color(0x2A533B94),
                                      isCircle: true,
                                      onTap: () => context.canPop()
                                          ? context.pop()
                                          : context.go('/library'),
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _ClayTopPillBtn(
                                          label: 'Edit',
                                          tooltip: 'Edit Details',
                                          onTap: () =>
                                              _openEditMetadata(context, b),
                                        ),
                                        const SizedBox(width: 8),
                                        _ClayTopSquareBtn(
                                          icon: Icons.delete_outline_rounded,
                                          tooltip: 'Move to Deleted',
                                          colors: const [
                                            Color(0xFFF18B76),
                                            Color(0xFFDE624B),
                                          ],
                                          iconColor: const Color(0xFF6B1D16),
                                          shadowColor: const Color(0x38A13222),
                                          onTap: () =>
                                              _handleDeleteBook(context, b),
                                        ),
                                        const SizedBox(width: 8),
                                        _ClayTopSquareBtn(
                                          icon: isFav
                                              ? Icons.favorite_rounded
                                              : Icons.favorite_border_rounded,
                                          tooltip: 'Favorite',
                                          colors: const [
                                            Color(0xFFF6F2FE),
                                            Color(0xFFE3DBF7),
                                          ],
                                          iconColor: isFav
                                              ? ClayColors.coral
                                              : const Color(0xFF2E1E52),
                                          shadowColor: const Color(0x28533B94),
                                          onTap: () => setState(() =>
                                              _isFavoriteOverride = !isFav),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          Expanded(
                            child: SingleChildScrollView(
                              physics: const AlwaysScrollableScrollPhysics(
                                parent: BouncingScrollPhysics(),
                              ),
                              child: Center(
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 760),
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                        20, 8, 20, 32),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        // Hero Book Card (Cream Clay Container)
                                        _ClayDetailsCreamCard(
                                          padding: const EdgeInsets.all(18),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              GestureDetector(
                                                onTap: () => _showEnlargedCover(
                                                    context, b),
                                                child: Container(
                                                  width: 112,
                                                  height: 158,
                                                  padding:
                                                      const EdgeInsets.fromLTRB(
                                                          5, 4, 5, 8),
                                                  decoration: BoxDecoration(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            16),
                                                    gradient:
                                                        const LinearGradient(
                                                      begin: Alignment.topLeft,
                                                      end:
                                                          Alignment.bottomRight,
                                                      colors: [
                                                        Color(0xFFF6D9BC),
                                                        Color(0xFFE8BE97),
                                                      ],
                                                    ),
                                                    boxShadow: [
                                                      BoxShadow(
                                                        color: const Color(
                                                                0xFF4A3485)
                                                            .withValues(
                                                                alpha: 0.2),
                                                        blurRadius: 14,
                                                        offset:
                                                            const Offset(0, 8),
                                                      ),
                                                    ],
                                                  ),
                                                  child: ClipRRect(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            12),
                                                    child: BookCover(
                                                      book: b,
                                                      borderRadius: 12,
                                                      fit: BoxFit.cover,
                                                      elevation: 0,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 16),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      b.title,
                                                      style: GoogleFonts.nunito(
                                                        fontSize: 21,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        height: 1.15,
                                                        color: const Color(
                                                            0xFF33205B),
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Text(
                                                      b.author,
                                                      style: GoogleFonts.inter(
                                                        fontSize: 14,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                        color: const Color(
                                                            0xFF655783),
                                                      ),
                                                    ),
                                                    const SizedBox(height: 10),
                                                    Wrap(
                                                      spacing: 8,
                                                      runSpacing: 6,
                                                      children: [
                                                        Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  horizontal:
                                                                      11,
                                                                  vertical: 4),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: const Color(
                                                                0xFFE4DAF8),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        999),
                                                          ),
                                                          child: Text(
                                                            b.genre,
                                                            style: GoogleFonts
                                                                .inter(
                                                              fontSize: 11.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              color: const Color(
                                                                  0xFF3D276E),
                                                            ),
                                                          ),
                                                        ),
                                                        Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  horizontal:
                                                                      11,
                                                                  vertical: 4),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: const Color(
                                                                0xFFBCE0FC),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        999),
                                                          ),
                                                          child: Text(
                                                            b.pages > 0
                                                                ? '${b.pages} pages'
                                                                : 'Pages unavailable',
                                                            style: GoogleFonts
                                                                .inter(
                                                              fontSize: 11.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              color: const Color(
                                                                  0xFF1A3152),
                                                            ),
                                                          ),
                                                        ),
                                                        if (b.recommendation !=
                                                                null &&
                                                            b.recommendation!
                                                                .isNotEmpty)
                                                          Container(
                                                            padding:
                                                                const EdgeInsets
                                                                    .symmetric(
                                                                    horizontal:
                                                                        10,
                                                                    vertical:
                                                                        4),
                                                            decoration:
                                                                BoxDecoration(
                                                              color: const Color(
                                                                  0xFFFBF4E2),
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          999),
                                                              border: Border.all(
                                                                  color: const Color(
                                                                      0xFFE2C26E),
                                                                  width: 1),
                                                            ),
                                                            child: Row(
                                                              mainAxisSize:
                                                                  MainAxisSize
                                                                      .min,
                                                              children: [
                                                                const Icon(
                                                                    Icons
                                                                        .thumb_up_alt_rounded,
                                                                    size: 12,
                                                                    color: Color(
                                                                        0xFF8A6D1C)),
                                                                const SizedBox(
                                                                    width: 4),
                                                                Text(
                                                                  b.recommendation!,
                                                                  style:
                                                                      GoogleFonts
                                                                          .inter(
                                                                    fontSize:
                                                                        11,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    color: const Color(
                                                                        0xFF8A6D1C),
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        if (b.mood != null &&
                                                            b.mood!.isNotEmpty)
                                                          Container(
                                                            padding:
                                                                const EdgeInsets
                                                                    .symmetric(
                                                                    horizontal:
                                                                        10,
                                                                    vertical:
                                                                        4),
                                                            decoration:
                                                                BoxDecoration(
                                                              color: const Color(
                                                                  0xFFEBF7F0),
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          999),
                                                              border: Border.all(
                                                                  color: const Color(
                                                                      0xFF8FD8A8),
                                                                  width: 1),
                                                            ),
                                                            child: Text(
                                                              b.mood!,
                                                              style: GoogleFonts
                                                                  .inter(
                                                                fontSize: 11,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                color: const Color(
                                                                    0xFF227042),
                                                              ),
                                                            ),
                                                          ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 10),
                                                    Text(
                                                      b.status ==
                                                              ReadingStatus
                                                                  .completed
                                                          ? 'Finished: ${DateFormat.yMMMd().format(b.completionDate ?? b.lastOpenedAt ?? b.addedAt)}'
                                                          : (b.startDate != null
                                                              ? 'Started: ${DateFormat.yMMMd().format(b.startDate!)}'
                                                              : 'Added: ${DateFormat.yMMMd().format(b.addedAt)}'),
                                                      style: GoogleFonts.inter(
                                                        color: const Color(
                                                            0xFF4D4068),
                                                        fontSize: 12.5,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 20),

                                        // Format Selector in Colorful 3D Clay Tiles
                                        Text(
                                          'Available Formats',
                                          style: GoogleFonts.nunito(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                            color: const Color(0xFF281B45),
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            for (var i = 0;
                                                i < formats.length;
                                                i++)
                                              Expanded(
                                                child: Padding(
                                                  padding: EdgeInsets.only(
                                                      right:
                                                          i < formats.length - 1
                                                              ? 10
                                                              : 0),
                                                  child: _ClayFormatTile(
                                                    label: formats[i].$1,
                                                    icon: formats[i].$2,
                                                    available: formats[i].$3,
                                                    selected: format == i,
                                                    index: i,
                                                    onTap: formats[i].$3
                                                        ? () => setState(() =>
                                                            _selectedFormat = i)
                                                        : null,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 18),

                                        // 2x2 Action Pill Grid
                                        LayoutBuilder(
                                          builder: (context, constraints) {
                                            if (constraints.maxWidth >= 560) {
                                              return Wrap(
                                                spacing: 12,
                                                runSpacing: 12,
                                                children: [
                                                  readActionBtn,
                                                  ttsActionBtn,
                                                  updatePageBtn,
                                                  downloadBtn,
                                                ],
                                              );
                                            }
                                            return Column(
                                              children: [
                                                Row(
                                                  children: [
                                                    Expanded(
                                                        child: readActionBtn),
                                                    const SizedBox(width: 10),
                                                    Expanded(
                                                        child: ttsActionBtn),
                                                  ],
                                                ),
                                                const SizedBox(height: 12),
                                                Row(
                                                  children: [
                                                    Expanded(
                                                        child: updatePageBtn),
                                                    const SizedBox(width: 10),
                                                    Expanded(
                                                        child: downloadBtn),
                                                  ],
                                                ),
                                              ],
                                            );
                                          },
                                        ),

                                        if (b.progress > 0 &&
                                            b.progress < 1) ...[
                                          const SizedBox(height: 18),
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            child: LinearProgressIndicator(
                                              value: b.progress,
                                              minHeight: 8,
                                              backgroundColor:
                                                  const Color(0xFFDDD2F5),
                                              valueColor:
                                                  const AlwaysStoppedAnimation(
                                                      ClayColors.coral),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            '${(b.progress * 100).round()}% completed'
                                            '${b.pages > 0 ? ' · page ${b.currentPage} of ${b.pages}' : ''}',
                                            style: GoogleFonts.inter(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: ClayColors.textMuted,
                                            ),
                                          ),
                                        ],
                                        const SizedBox(height: 22),

                                        // Rating & Moods (Cream Clay Card)
                                        _ClayDetailsCreamCard(
                                          padding: const EdgeInsets.all(20),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Overall Rating',
                                                style: GoogleFonts.nunito(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w800,
                                                  color:
                                                      const Color(0xFF281B45),
                                                ),
                                              ),
                                              const SizedBox(height: 10),
                                              Center(
                                                  child: RatingStars(b.rating,
                                                      size: 28)),
                                              if (b.ratingOutOf100 != null) ...[
                                                Container(
                                                  margin: const EdgeInsets.only(
                                                      top: 14),
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 14,
                                                      vertical: 10),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        const Color(0xFFFAF7FE),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            14),
                                                    border: Border.all(
                                                        color: ClayColors
                                                            .softLilac),
                                                  ),
                                                  child: Row(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .spaceBetween,
                                                    children: [
                                                      Row(
                                                        children: [
                                                          const Icon(
                                                              Icons
                                                                  .analytics_outlined,
                                                              size: 18,
                                                              color: ClayColors
                                                                  .deepPurple),
                                                          const SizedBox(
                                                              width: 8),
                                                          Text(
                                                            'Score out of 100',
                                                            style: GoogleFonts.inter(
                                                                fontSize: 13,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                                color: ClayColors
                                                                    .textDark),
                                                          ),
                                                        ],
                                                      ),
                                                      Text(
                                                        '${b.ratingOutOf100} / 100',
                                                        style: GoogleFonts.inter(
                                                            fontSize: 15,
                                                            fontWeight:
                                                                FontWeight.w800,
                                                            color: ClayColors
                                                                .deepPurple),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                              if (b.spiceRating != null &&
                                                  b.spiceRating! > 0) ...[
                                                Container(
                                                  margin: const EdgeInsets.only(
                                                      top: 10),
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 14,
                                                      vertical: 10),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        const Color(0xFFFFF6F4),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            14),
                                                    border: Border.all(
                                                        color: const Color(
                                                            0xFFFFDCD6)),
                                                  ),
                                                  child: Row(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .spaceBetween,
                                                    children: [
                                                      Row(
                                                        children: [
                                                          const Icon(
                                                              Icons
                                                                  .local_fire_department_rounded,
                                                              size: 18,
                                                              color: ClayColors
                                                                  .coral),
                                                          const SizedBox(
                                                              width: 8),
                                                          Text(
                                                            'Spice Rating',
                                                            style: GoogleFonts.inter(
                                                                fontSize: 13,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                                color: ClayColors
                                                                    .textDark),
                                                          ),
                                                        ],
                                                      ),
                                                      Row(
                                                        children: [
                                                          for (var i = 1;
                                                              i <= 5;
                                                              i++)
                                                            Icon(
                                                              i <= b.spiceRating!
                                                                  ? Icons
                                                                      .local_fire_department_rounded
                                                                  : Icons
                                                                      .local_fire_department_outlined,
                                                              color: i <=
                                                                      b
                                                                          .spiceRating!
                                                                  ? ClayColors
                                                                      .coral
                                                                  : const Color(
                                                                      0xFFE0C4BE),
                                                              size: 18,
                                                            ),
                                                          const SizedBox(
                                                              width: 6),
                                                          Text(
                                                            '${b.spiceRating} / 5',
                                                            style: GoogleFonts.inter(
                                                                fontSize: 13,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                color:
                                                                    ClayColors
                                                                        .coral),
                                                          ),
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                              if (b.tropes.isNotEmpty) ...[
                                                const SizedBox(height: 16),
                                                Text(
                                                  'Tropes & Themes',
                                                  style: GoogleFonts.inter(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color:
                                                          ClayColors.textDark),
                                                ),
                                                const SizedBox(height: 8),
                                                Wrap(
                                                  spacing: 8,
                                                  runSpacing: 6,
                                                  children: b.tropes.map((t) {
                                                    return Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          horizontal: 10,
                                                          vertical: 5),
                                                      decoration: BoxDecoration(
                                                        color: const Color(
                                                            0xFFF0ECFB),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(12),
                                                        border: Border.all(
                                                            color: const Color(
                                                                0xFFDCD2F5)),
                                                      ),
                                                      child: Text(
                                                        '#$t',
                                                        style: GoogleFonts.inter(
                                                            fontSize: 11.5,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            color: ClayColors
                                                                .deepPurple),
                                                      ),
                                                    );
                                                  }).toList(),
                                                ),
                                              ],
                                              if (b.files.any((f) =>
                                                  f.storageKey != null &&
                                                  f.storageKey!
                                                      .isNotEmpty)) ...[
                                                const SizedBox(height: 12),
                                                Builder(builder: (context) {
                                                  final localPath = b.files
                                                      .firstWhere((f) =>
                                                          f.storageKey !=
                                                              null &&
                                                          f.storageKey!
                                                              .isNotEmpty)
                                                      .storageKey!;
                                                  return Container(
                                                    padding:
                                                        const EdgeInsets.all(
                                                            12),
                                                    decoration: BoxDecoration(
                                                      color: const Color(
                                                          0xFFF7F4FB),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              14),
                                                      border: Border.all(
                                                          color: const Color(
                                                              0xFFDCD2F5)),
                                                    ),
                                                    child: Row(
                                                      children: [
                                                        const Icon(
                                                          Icons
                                                              .folder_open_rounded,
                                                          size: 18,
                                                          color: ClayColors
                                                              .deepPurple,
                                                        ),
                                                        const SizedBox(
                                                            width: 10),
                                                        Expanded(
                                                          child: Text(
                                                            localPath,
                                                            maxLines: 2,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: GoogleFonts
                                                                .inter(
                                                              fontSize: 11.5,
                                                              color: ClayColors
                                                                  .textMuted,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  );
                                                }),
                                              ],
                                              const SizedBox(height: 18),
                                              Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  _IconRating(
                                                    'Spice',
                                                    Icons
                                                        .local_fire_department_outlined,
                                                    Icons
                                                        .local_fire_department_rounded,
                                                    ClayColors.coral,
                                                    _ratings['Spice']!,
                                                    (v) => setState(() =>
                                                        _ratings['Spice'] = v),
                                                    emptyColor:
                                                        const Color(0xFF3E294D),
                                                  ),
                                                  const SizedBox(height: 12),
                                                  _IconRating(
                                                    'Fluff',
                                                    Icons
                                                        .favorite_border_rounded,
                                                    Icons.favorite_rounded,
                                                    const Color(0xFFF37C76),
                                                    _ratings['Fluff']!,
                                                    (v) => setState(() =>
                                                        _ratings['Fluff'] = v),
                                                  ),
                                                  const SizedBox(height: 12),
                                                  _IconRating(
                                                    'Tear',
                                                    Icons.water_drop_outlined,
                                                    Icons.water_drop_rounded,
                                                    const Color(0xFF67B5EC),
                                                    _ratings['Tear']!,
                                                    (v) => setState(() =>
                                                        _ratings['Tear'] = v),
                                                  ),
                                                  const SizedBox(height: 12),
                                                  _IconRating(
                                                    'Humor',
                                                    Icons
                                                        .sentiment_very_satisfied_outlined,
                                                    Icons
                                                        .sentiment_very_satisfied_rounded,
                                                    ClayColors.amber,
                                                    _ratings['Humor']!,
                                                    (v) => setState(() =>
                                                        _ratings['Humor'] = v),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 18),
                                              Text(
                                                'Would you read this book again?',
                                                style: GoogleFonts.inter(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w700,
                                                  color:
                                                      const Color(0xFF281B45),
                                                ),
                                              ),
                                              const SizedBox(height: 10),
                                              Row(
                                                children: [
                                                  _ClayReadAgainPill(
                                                    label: '👍 Yes',
                                                    selected:
                                                        _readAgain == true,
                                                    colors: const [
                                                      Color(0xFFF9DEC1),
                                                      Color(0xFFF0C69A),
                                                    ],
                                                    onTap: () => setState(() =>
                                                        _readAgain = true),
                                                  ),
                                                  const SizedBox(width: 12),
                                                  _ClayReadAgainPill(
                                                    label: '👎 No',
                                                    selected:
                                                        _readAgain == false,
                                                    colors: const [
                                                      Color(0xFFFFFFFF),
                                                      Color(0xFFE7E0F8),
                                                    ],
                                                    onTap: () => setState(() =>
                                                        _readAgain = false),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 20),

                                        // About the Book
                                        _ClayDetailsCreamCard(
                                          padding: const EdgeInsets.all(20),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'About the Book',
                                                style: GoogleFonts.nunito(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w800,
                                                  color:
                                                      const Color(0xFF281B45),
                                                ),
                                              ),
                                              const SizedBox(height: 8),
                                              Text(
                                                b.description.isNotEmpty
                                                    ? b.description
                                                    : 'No description provided.',
                                                style: GoogleFonts.inter(
                                                  fontSize: 13.5,
                                                  height: 1.5,
                                                  color:
                                                      const Color(0xFF392B59),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 20),

                                        if (originalLocations.isNotEmpty) ...[
                                          _ClayDetailsCreamCard(
                                            padding: const EdgeInsets.all(20),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text('Original file location',
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .titleMedium),
                                                for (final location
                                                    in originalLocations)
                                                  SelectableText(location),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 20),
                                        ],

                                        // Acquisition & Edition Details
                                        _ClayDetailsCreamCard(
                                          padding: const EdgeInsets.all(20),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      'Acquisition & Edition',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: GoogleFonts.nunito(
                                                        fontSize: 16,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color: const Color(
                                                            0xFF281B45),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  _ClaySmallEditPill(
                                                    onTap: () =>
                                                        _openEditMetadata(
                                                            context, b),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 12),
                                              _buildDetailRow(
                                                icon:
                                                    Icons.shopping_bag_outlined,
                                                label: 'Acquisition',
                                                value: b.acquisitionMethod ??
                                                    'Purchased',
                                              ),
                                              const SizedBox(height: 10),
                                              _buildDetailRow(
                                                icon: Icons.payments_outlined,
                                                label: 'Purchase Price',
                                                value: b.purchasePrice != null
                                                    ? '${b.currency ?? '₹'} ${b.purchasePrice!.toStringAsFixed(2)}'
                                                    : 'Not recorded',
                                              ),
                                              if (b.purchaseDate != null) ...[
                                                const SizedBox(height: 10),
                                                _buildDetailRow(
                                                  icon: Icons
                                                      .calendar_today_outlined,
                                                  label: 'Purchase Date',
                                                  value: DateFormat.yMMMd()
                                                      .format(b.purchaseDate!),
                                                ),
                                              ],
                                              const SizedBox(height: 10),
                                              _buildDetailRow(
                                                icon: Icons.business_outlined,
                                                label: 'Publisher',
                                                value: b.publisher ??
                                                    'Not specified',
                                              ),
                                              const SizedBox(height: 10),
                                              _buildDetailRow(
                                                icon: Icons.tag_rounded,
                                                label: 'ISBN',
                                                value:
                                                    b.isbn ?? 'Not specified',
                                              ),
                                              if (b.id.startsWith('local_') &&
                                                  b.files.any((file) =>
                                                      file.storageKey
                                                          ?.startsWith(
                                                              'sha256:') ??
                                                      false))
                                                TextButton.icon(
                                                  onPressed: () =>
                                                      _removeBookFiles(b),
                                                  icon: const Icon(Icons
                                                      .delete_sweep_outlined),
                                                  label: const Text(
                                                      'Remove book files'),
                                                ),
                                              if (b.rereadSessions
                                                  .isNotEmpty) ...[
                                                const Divider(),
                                                const Text('Rereads'),
                                                for (final date in b
                                                    .rereadSessions.reversed)
                                                  Text(DateFormat.yMMMd()
                                                      .add_jm()
                                                      .format(date.toLocal())),
                                              ],
                                              for (final date in b
                                                  .rereadCompletions.reversed)
                                                Text(
                                                    'Reread finished ${DateFormat.yMMMd().add_jm().format(date.toLocal())}'),
                                              if (b.startDate != null ||
                                                  b.completionDate != null) ...[
                                                const Divider(
                                                    height: 24,
                                                    color: Color(0xFFE5DCF4)),
                                                if (b.startDate != null) ...[
                                                  _buildDetailRow(
                                                    icon: Icons
                                                        .play_arrow_outlined,
                                                    label: 'Reading Started',
                                                    value: DateFormat.yMMMd()
                                                        .format(b.startDate!),
                                                  ),
                                                  const SizedBox(height: 10),
                                                ],
                                                if (b.completionDate !=
                                                    null) ...[
                                                  _buildDetailRow(
                                                    icon: Icons
                                                        .check_circle_outline_rounded,
                                                    label: 'Reading Completed',
                                                    value: DateFormat.yMMMd()
                                                        .format(
                                                            b.completionDate!),
                                                  ),
                                                ],
                                              ],
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 20),

                                        // Reading Status
                                        _ClayDetailsCreamCard(
                                          padding: const EdgeInsets.all(20),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              if (b.status ==
                                                  ReadingStatus.dnf) ...[
                                                Container(
                                                  margin: const EdgeInsets.only(
                                                      bottom: 16),
                                                  padding:
                                                      const EdgeInsets.all(14),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        const Color(0xFF1E1614),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            16),
                                                    border: Border.all(
                                                        color: const Color(
                                                                0xFFFFB300)
                                                            .withValues(
                                                                alpha: 0.4),
                                                        width: 1.2),
                                                  ),
                                                  child: Row(
                                                    children: [
                                                      Container(
                                                        width: 36,
                                                        height: 36,
                                                        decoration:
                                                            const BoxDecoration(
                                                          shape:
                                                              BoxShape.circle,
                                                          color:
                                                              Color(0xFF2E1912),
                                                        ),
                                                        child: const Icon(
                                                          Icons
                                                              .local_fire_department_rounded,
                                                          color:
                                                              Color(0xFFFF9800),
                                                          size: 20,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 12),
                                                      Expanded(
                                                        child: Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            Text(
                                                              'Moved to Did Not Finish',
                                                              style: GoogleFonts
                                                                  .inter(
                                                                fontSize: 16,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                color: const Color(
                                                                    0xFFFFE082),
                                                              ),
                                                            ),
                                                            Text(
                                                              b.dnfDate != null
                                                                  ? 'Parted ways on ${DateFormat.yMMMd().format(b.dnfDate!)}'
                                                                  : 'A story gracefully retired',
                                                              style: GoogleFonts
                                                                  .inter(
                                                                fontSize: 11.5,
                                                                color: const Color(
                                                                    0xFFB0A4BC),
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                      TextButton(
                                                        onPressed: () =>
                                                            DnfCinematicScreen
                                                                .trigger(
                                                                    context,
                                                                    book: b),
                                                        style: TextButton
                                                            .styleFrom(
                                                          foregroundColor:
                                                              const Color(
                                                                  0xFFFFB74D),
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  horizontal:
                                                                      10,
                                                                  vertical: 6),
                                                        ),
                                                        child: const Text(
                                                            'View Ceremony'),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                              Text(
                                                'Reading Status',
                                                style: GoogleFonts.nunito(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w800,
                                                  color:
                                                      const Color(0xFF281B45),
                                                ),
                                              ),
                                              const SizedBox(height: 12),
                                              Wrap(
                                                spacing: 10,
                                                runSpacing: 10,
                                                children: [
                                                  for (final s
                                                      in ReadingStatus.selectable)
                                                    _ClayReadingStatusPill(
                                                      label: s.label,
                                                      selected: b.status.canonical == s,
                                                      onTap: () => setStatus(s),
                                                    ),
                                                ],
                                              ),
                                              const SizedBox(height: 10),
                                              Text(
                                                'Changing status never removes notes, highlights or reading progress.',
                                                style: GoogleFonts.inter(
                                                  fontSize: 12,
                                                  color: ClayColors.textMuted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
  }

  Widget _buildDetailRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Icon(icon, size: 17, color: const Color(0xFF9C8EC4)),
        const SizedBox(width: 9),
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: const Color(0xFF473A66),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF281B45),
            ),
          ),
        ),
      ],
    );
  }
}

class _IconRating extends StatelessWidget {
  const _IconRating(
    this.label,
    this.empty,
    this.filled,
    this.color,
    this.value,
    this.onChanged, {
    this.emptyColor = const Color(0xFF9E8EC4),
  });
  final String label;
  final IconData empty;
  final IconData filled;
  final Color color;
  final int value;
  final ValueChanged<int> onChanged;
  final Color emptyColor;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label Rating',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF3A2B59),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 1; i <= 5; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: IconButton(
                    tooltip: '$label $i of 5',
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.all(6),
                    constraints:
                        const BoxConstraints(minWidth: 36, minHeight: 36),
                    onPressed: () => onChanged(value == i ? 0 : i),
                    icon: Icon(
                      i <= value ? filled : empty,
                      color: i <= value ? color : emptyColor,
                      size: 24,
                    ),
                  ),
                ),
            ],
          ),
        ],
      );
}

class _ClayReadAgainPill extends StatelessWidget {
  final String label;
  final bool selected;
  final List<Color> colors;
  final VoidCallback onTap;

  const _ClayReadAgainPill({
    required this.label,
    required this.selected,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: colors,
          ),
          border: Border.all(
            color: selected
                ? const Color(0xFF5335B2)
                : Colors.white.withValues(alpha: 0.85),
            width: selected ? 1.8 : 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color:
                  selected ? const Color(0x365335B2) : const Color(0x205B459E),
              blurRadius: selected ? 12 : 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF281B45),
          ),
        ),
      ),
    );
  }
}

class _ClaySmallEditPill extends StatelessWidget {
  final VoidCallback onTap;

  const _ClaySmallEditPill({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFFFFF), Color(0xFFE6DFF8)],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.9),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1E5B459E),
            blurRadius: 8,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.edit_outlined,
                  size: 15,
                  color: Color(0xFF755FC2),
                ),
                const SizedBox(width: 5),
                Text(
                  'Edit',
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF281B45),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ClayReadingStatusPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ClayReadingStatusPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: selected
                ? const [Color(0xFF5335B2), Color(0xFF3E217A)]
                : const [Color(0xFFFFFFFF), Color(0xFFE6DFF8)],
          ),
          border: Border.all(
            color: selected
                ? const Color(0xFF8368D8)
                : Colors.white.withValues(alpha: 0.9),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color:
                  selected ? const Color(0x403E217A) : const Color(0x1E5B459E),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              const Icon(Icons.check_rounded, size: 15, color: Colors.white),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : const Color(0xFF281B45),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PageKeypad extends StatefulWidget {
  const _PageKeypad({required this.current, required this.total});
  final int current;
  final int total;
  @override
  State<_PageKeypad> createState() => _PageKeypadState();
}

class _PageKeypadState extends State<_PageKeypad> {
  String _v = '';

  void _tap(String k) => setState(() {
        if (k == '<') {
          if (_v.isNotEmpty) _v = _v.substring(0, _v.length - 1);
        } else if (_v.length < 5) {
          _v += k;
        }
      });

  @override
  Widget build(BuildContext context) {
    final n = int.tryParse(_v);
    final valid = n != null && n >= 0 && n <= widget.total;
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      backgroundColor: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Set Current Page',
              style: GoogleFonts.inter(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: ClayColors.textDark,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Saved page is ${widget.current} of ${widget.total}',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: ClayColors.textMuted,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFFAF7FE),
                border: Border.all(
                  color: valid || _v.isEmpty
                      ? ClayColors.primaryPurple
                      : Colors.redAccent,
                  width: 1.5,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                _v.isEmpty ? '—' : _v,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: ClayColors.textDark,
                ),
              ),
            ),
            if (_v.isNotEmpty && !valid)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Enter a page from 0 to ${widget.total}',
                  style:
                      GoogleFonts.inter(color: Colors.redAccent, fontSize: 12),
                ),
              ),
            const SizedBox(height: 16),
            for (final row in const [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
              ['', '0', '<']
            ])
              Row(
                children: [
                  for (final k in row)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: k.isEmpty
                            ? const SizedBox(height: 48)
                            : OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14)),
                                  side: const BorderSide(
                                      color: Color(0xFFE5DCF4)),
                                  backgroundColor: const Color(0xFFFAF7FE),
                                ),
                                onPressed: () => _tap(k),
                                child: k == '<'
                                    ? const Icon(Icons.backspace_outlined,
                                        size: 18, color: ClayColors.textDark)
                                    : Text(
                                        k,
                                        style: GoogleFonts.inter(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: ClayColors.textDark,
                                        ),
                                      ),
                              ),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(
                      'Cancel',
                      style: GoogleFonts.inter(
                          fontWeight: FontWeight.w600,
                          color: ClayColors.textMuted),
                    ),
                  ),
                ),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ClayColors.deepPurple,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: valid ? () => Navigator.pop(context, n) : null,
                    child: Text(
                      'Save',
                      style: GoogleFonts.inter(
                          fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ClayDetailsCreamCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const _ClayDetailsCreamCard({
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: const Color(0xFFFCF8E6),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.92),
          width: 1.4,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x225B459E),
            blurRadius: 20,
            offset: Offset(0, 10),
          ),
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 5,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _ClayTopSquareBtn extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final List<Color> colors;
  final Color iconColor;
  final Color shadowColor;
  final bool isCircle;
  final VoidCallback onTap;

  const _ClayTopSquareBtn({
    required this.icon,
    required this.tooltip,
    required this.colors,
    required this.iconColor,
    required this.shadowColor,
    this.isCircle = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = isCircle ? 999.0 : 12.0;
    return Tooltip(
      message: tooltip,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.6),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: shadowColor,
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.55),
              blurRadius: 2,
              offset: const Offset(-1, -1),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(radius),
            onTap: onTap,
            child: Center(
              child: Icon(icon, size: 20, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClayTopPillBtn extends StatelessWidget {
  final String label;
  final String tooltip;
  final VoidCallback onTap;

  const _ClayTopPillBtn({
    required this.label,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Container(
        height: 40,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(13),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFEDE6FC), Color(0xFFD8CEF4)],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.65),
            width: 1.1,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x28533B94),
              blurRadius: 8,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15),
              child: Center(
                child: Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF2B1E48),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClayFormatTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool available;
  final bool selected;
  final int index;
  final VoidCallback? onTap;

  const _ClayFormatTile({
    required this.label,
    required this.icon,
    required this.available,
    required this.selected,
    required this.index,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final List<Color> gradientColors;
    if (selected) {
      gradientColors = const [Color(0xFF47277E), Color(0xFF2E1659)];
    } else if (index == 1) {
      gradientColors = const [Color(0xFFFCF6E0), Color(0xFFF6EBC7)];
    } else if (index == 2) {
      gradientColors = const [Color(0xFFF9DEC1), Color(0xFFF1C69B)];
    } else {
      gradientColors = const [Color(0xFFEDE6FC), Color(0xFFD9CEF5)];
    }

    final fgColor = selected ? Colors.white : const Color(0xFF281B45);

    return Opacity(
      opacity: available ? 1 : 0.45,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradientColors,
          ),
          border: Border.all(
            color: selected
                ? const Color(0xFF7B57B8)
                : Colors.white.withValues(alpha: 0.8),
            width: 1.3,
          ),
          boxShadow: [
            BoxShadow(
              color: selected
                  ? const Color(0xFF31185E).withValues(alpha: 0.28)
                  : const Color(0xFF5B459E).withValues(alpha: 0.14),
              blurRadius: 12,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: fgColor, size: 25),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: fgColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClayWhiteActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color iconColor;
  final VoidCallback onPressed;

  const _ClayWhiteActionPill({
    required this.icon,
    required this.label,
    required this.iconColor,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFFFFF), Color(0xFFECE6FB)],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.9),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x205B459E),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, color: iconColor, size: 18),
        label: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.inter(
            fontWeight: FontWeight.w700,
            fontSize: 12.5,
            color: const Color(0xFF281B45),
          ),
        ),
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.transparent,
          foregroundColor: const Color(0xFF281B45),
          side: BorderSide.none,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: const StadiumBorder(),
        ),
      ),
    );
  }
}

class _BookDetailsBackdropSparkles extends StatelessWidget {
  const _BookDetailsBackdropSparkles();

  @override
  Widget build(BuildContext context) {
    return const Stack(
      children: [
        Positioned(
          top: 66,
          left: 184,
          child: _DetailsConfettiDash(
            color: Color(0xFFB5A4E6),
            angle: 0.15,
            length: 10,
          ),
        ),
        Positioned(
          top: 90,
          right: 12,
          child: ClaySparkle(size: 13, color: Color(0xFFF6C65B)),
        ),
        Positioned(
          top: 162,
          right: 14,
          child: ClaySparkle(size: 12, color: Color(0xFFB5A4E6)),
        ),
        Positioned(
          top: 298,
          left: 8,
          child: ClaySparkle(size: 11, color: Color(0xFFB5A4E6)),
        ),
        Positioned(
          top: 290,
          right: 8,
          child: ClaySparkle(size: 15, color: Color(0xFFF6C65B)),
        ),
        Positioned(
          bottom: 184,
          left: 8,
          child: ClaySparkle(size: 10, color: Color(0xFFDF7E6D)),
        ),
        Positioned(
          bottom: 184,
          right: 10,
          child: ClaySparkle(size: 14, color: Color(0xFFF6C65B)),
        ),
      ],
    );
  }
}

class _DetailsConfettiDash extends StatelessWidget {
  final Color color;
  final double angle;
  final double length;

  const _DetailsConfettiDash({
    required this.color,
    required this.angle,
    required this.length,
  });

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: angle,
      child: Container(
        width: 3.5,
        height: length,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}
