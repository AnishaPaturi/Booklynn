import '../../core/account_preferences.dart';
import '../../core/storage/local_book_store.dart';
import '../../core/storage/local_book_store_factory.dart';
import '../audiobook/services/browser_audiobook_files.dart';
import '../book_discovery/services/local_device_books_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../audiobook/services/browser_audio_relink_service.dart';
import '../../core/storage/browser_book_link_action.dart';
import '../../core/storage/local_book_linker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../core/widgets/book_cover.dart';
import '../../core/widgets/clay_components.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/book.dart';
import '../../shared/services/providers.dart';
import '../../shared/services/http_book_repository.dart';
import '../../shared/utils/book_file_navigation.dart';
import '../audiobook/presentation/providers/audiobook_library_provider.dart';
import '../audiobook/presentation/providers/audiobook_providers.dart';
import '../bookshelf/presentation/widgets/book_delete_dialog.dart';
import '../dnf/screens/dnf_cinematic_screen.dart';
import 'widgets/edit_book_metadata_sheet.dart';

class BookDetailsScreen extends ConsumerStatefulWidget {
  const BookDetailsScreen({super.key, required this.bookId});
  final String bookId;
  @override
  ConsumerState<BookDetailsScreen> createState() => _BookDetailsScreenState();
}

class _BookDetailsScreenState extends ConsumerState<BookDetailsScreen> {
  int? _selectedFormat;
  bool _savingFavorite = false;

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

  Future<void> _setFavorite(Book book) async {
    if (_savingFavorite) return;
    setState(() => _savingFavorite = true);
    try {
      await ref
          .read(booksProvider.notifier)
          .setFavorite(book, !book.isFavorite);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Couldn’t update favorites. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingFavorite = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ref.watch(catalogBooksProvider).when(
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
            final matches = books.where((b) => b.hasRecord(widget.bookId));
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
            final hasReadableDoc =
                attachments.any((file) => !file.format.isAudio);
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
              (
                'Standard TTS',
                Icons.record_voice_over_rounded,
                hasReadableDoc,
                null,
              ),
              (
                'AI Multi-Voice',
                Icons.spatial_audio_rounded,
                hasReadableDoc,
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

            final isFav = b.isFavorite;

            final selectedDocument = format >= 0 ? formats[format].$4 : null;

            final webDocument = kIsWeb && selectedDocument != null
                ? attachments.where((f) => f.format == selectedDocument).firstOrNull
                : null;

            Future<void> linkSelectedDocument() async {
              if (webDocument == null) return;
              try {
                final result = await linkBrowserDocument(webDocument);
                if (!context.mounted || result == null) return;
                if (mounted) setState(() {});
                final message = switch (result) {
                  LocalBookLinkResult.linked => 'Local file linked. You can now read this edition.',
                  LocalBookLinkResult.incompatible => 'This file does not match the saved edition.',
                  LocalBookLinkResult.verificationUnavailable => 'This edition has no verified fingerprint.',
                };
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(message)),
                );
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Could not link the local file.')),
                  );
                }
              }
            }

            final webAudio = kIsWeb && format == 2
                ? attachments.where((f) => f.format.isAudio).firstOrNull
                : null;

            Future<void> linkSelectedAudio() async {
              if (webAudio == null) return;
              try {
                final result = await pickAndLinkBrowserAudio(webAudio);
                if (!context.mounted || result == BrowserAudioLinkResult.cancelled) return;
                if (mounted) setState(() {});
                final message = switch (result) {
                  BrowserAudioLinkResult.linked => 'Audiobook saved on this browser.',
                  BrowserAudioLinkResult.incompatible => 'This audio does not match the saved edition.',
                  BrowserAudioLinkResult.verificationUnavailable => 'This edition has no verified fingerprint.',
                  BrowserAudioLinkResult.cancelled => '',
                };
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Could not link the local audiobook.')),
                  );
                }
              }
            }

            Future<void> removeLinkedBrowserFile(BookFile file) async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Remove local file?'),
                  content: const Text('Your book, metadata and saved progress will remain in your library. You can link the file again later.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                    TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
                  ],
                ),
              );
              if (confirmed != true || !context.mounted) return;
              try {
                if (!AccountPreferences.isScoped) throw StateError('Sign in required.');
                final account = (await AccountPreferences.getInstance()).accountId;
                if (account == null || account.isEmpty) throw StateError('Account unavailable.');
                if (file.format.isAudio) {
                  await deleteBrowserAudio([browserLinkedAudioPath(account, file.id)]);
                } else {
                  final store = createBrowserBookStore();
                  if (store == null) throw StateError('Browser storage unavailable.');
                  await store.remove(LocalBookKey(accountId: account, editionId: file.id));
                }
                if (context.mounted) {
                  if (mounted) setState(() {});
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Linked local copy removed. Library record retained.')),
                  );
                }
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Could not remove the local copy.')),
                  );
                }
              }
            }

            final linkedEdition = webAudio ?? webDocument;
            Future<bool> linkedFileAvailable(BookFile file) async {
              try {
                if (!AccountPreferences.isScoped) return false;
                final account = (await AccountPreferences.getInstance()).accountId;
                if (account == null || account.isEmpty) throw StateError('Account unavailable.');
                if (file.format.isAudio) {
                  final url = await openBrowserAudio(
                    browserLinkedAudioPath(account, file.id), filename: file.fileName);
                  releaseBrowserAudio(url);
                  return true;
                }
                final store = createBrowserBookStore();
                return store != null && await store.availability(
                  LocalBookKey(accountId: account, editionId: file.id),
                ) == LocalBookAvailability.available;
              } catch (_) {
                return false;
              }
            }

            final readActionBtn = Column(
              mainAxisSize: MainAxisSize.min,
              children: [
              if (linkedEdition != null)
                FutureBuilder<bool>(
                  future: linkedFileAvailable(linkedEdition),
                  builder: (context, snapshot) => Text(
                    snapshot.connectionState != ConnectionState.done
                        ? 'Checking local file…'
                        : snapshot.data == true
                            ? 'Available on this browser'
                            : 'Local file required — link matching edition',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              Container(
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
                onPressed: () async {
                  if (linkedEdition != null && !await linkedFileAvailable(linkedEdition)) {
                    if (!context.mounted) return;
                    if (webAudio != null) {
                      await linkSelectedAudio();
                    } else {
                      await linkSelectedDocument();
                    }
                    return;
                  }
                  if (!context.mounted) return;
                  if (format < 0 &&
                      (b.status == ReadingStatus.completed ||
                          b.status == ReadingStatus.dnf)) {
                    context.push('/library/add');
                    return;
                  }
                  if (format == 2) {
                    playAudiobook();
                  } else if (format == 4) {
                    context.push(
                      '/multi-voice/${Uri.encodeComponent(b.id)}?title=${Uri.encodeQueryComponent(b.title)}&author=${Uri.encodeQueryComponent(b.author)}',
                    );
                  } else if (format == 3) {
                    final docFile =
                        b.files.where((f) => !f.format.isAudio).firstOrNull;
                    if (docFile != null) {
                      context.pushNamed(
                        'readAloud',
                        pathParameters: {'bookId': docFile.ownerBookId ?? b.id},
                        queryParameters: {
                          'file': docFile.id,
                          'title': b.title,
                          'author': b.author,
                          'format': docFile.format.label,
                        },
                      );
                    }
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
              ),
              if (webAudio != null || webDocument != null)
                TextButton.icon(
                  onPressed: () => removeLinkedBrowserFile((webAudio ?? webDocument)!),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Remove linked local copy'),
                ),
              if (webAudio != null)
                TextButton.icon(
                  onPressed: linkSelectedAudio,
                  icon: const Icon(Icons.link),
                  label: const Text('Link local audiobook'),
                ),
              if (webDocument != null)
                TextButton.icon(
                  onPressed: linkSelectedDocument,
                  icon: const Icon(Icons.link),
                  label: const Text('Link local file'),
                ),
              ],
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
                    pathParameters: {'bookId': docFile.ownerBookId ?? b.id},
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

            final originalLocations = b.id.startsWith('local_')
                ? attachments
                    .map((file) => file.id)
                    .where(
                        (path) => path.isNotEmpty && !path.startsWith('web://'))
                    .toSet()
                : const <String>{};

            final detailsTheme = Theme.of(context);
            final colors = detailsTheme.colorScheme;
            return Scaffold(
              backgroundColor: colors.surface,
              body: SizedBox.expand(
                child: Stack(
                  children: [
                    SafeArea(
                      top: false,
                      bottom: false,
                      child: Column(
                        children: [
                          // Top Clay Action Bar: Back | Edit | Delete | Favorite
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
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
                                        PopupMenuButton<String>(
                                          tooltip: 'More actions',
                                          onSelected: (_) => _handleDeleteBook(context, b),
                                          itemBuilder: (_) => const [
                                            PopupMenuItem(value: 'delete', child: Text('Move to Deleted')),
                                          ],
                                        ),
                                        const SizedBox(width: 8),
                                        _ClayTopSquareBtn(
                                          icon: isFav
                                              ? Icons.favorite_rounded
                                              : Icons.favorite_border_rounded,
                                          tooltip: isFav
                                              ? 'Remove favorite'
                                              : 'Add favorite',
                                          colors: const [
                                            Color(0xFFF6F2FE),
                                            Color(0xFFE3DBF7),
                                          ],
                                          iconColor: isFav
                                              ? ClayColors.coral
                                              : const Color(0xFF2E1E52),
                                          shadowColor: const Color(0x28533B94),
                                          onTap: () => _setFavorite(b),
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
                                        12, 4, 12, 32),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        // Hero Book Card (Cream Clay Container)
                                        _ClayDetailsCreamCard(
                                          padding: const EdgeInsets.all(12),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              GestureDetector(
                                                onTap: () => _showEnlargedCover(
                                                    context, b),
                                                child: Container(
                                                  width: 88,
                                                  height: 132,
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
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      b.title,
                                                      style: detailsTheme
                                                          .textTheme
                                                          .titleLarge
                                                          ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w800,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 6),
                                                    Text(
                                                      b.author,
                                                      style: detailsTheme
                                                          .textTheme.bodyLarge
                                                          ?.copyWith(
                                                        color: colors
                                                            .onSurfaceVariant,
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
                                                        if (b.pages > 0 || hasReadableDoc)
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
                                                        InkWell(
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(
                                                                      999),
                                                          onTap: () =>
                                                              context.push(
                                                            '/series-details?title=${Uri.encodeQueryComponent(b.series ?? b.title)}&author=${Uri.encodeQueryComponent(b.author)}&isbn=${Uri.encodeQueryComponent(b.isbn ?? '')}',
                                                          ),
                                                          child: Container(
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
                                                                  0xFFEDE7FB),
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          999),
                                                              border: Border.all(
                                                                  color: const Color(
                                                                      0xFFCBBEF0)),
                                                            ),
                                                            child: Text(
                                                              (b.series !=
                                                                          null &&
                                                                      b.series!
                                                                          .trim()
                                                                          .isNotEmpty)
                                                                  ? 'Series: ${b.series}'
                                                                  : 'Check Series',
                                                              style: GoogleFonts
                                                                  .inter(
                                                                fontSize: 11,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                color: const Color(
                                                                    0xFF472C9E),
                                                              ),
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
                                        LayoutBuilder(
                                          builder: (context, constraints) {
                                            final width = (constraints.maxWidth - 16) / 3;
                                            Widget tile(int i, double tileWidth) => SizedBox(
                                              width: tileWidth,
                                              child: _ClayFormatTile(
                                                label: formats[i].$1,
                                                icon: formats[i].$2,
                                                available: formats[i].$3,
                                                selected: format == i,
                                                index: i,
                                                onTap: formats[i].$3
                                                    ? () => setState(() => _selectedFormat = i)
                                                    : null,
                                              ),
                                            );
                                            return Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Wrap(spacing: 8, runSpacing: 8, children: [
                                                  for (var i = 0; i < formats.length; i++)
                                                    if (i != 3 && i != 4) tile(i, width),
                                                ]),
                                                if (hasReadableDoc) ...[
                                                  const SizedBox(height: 12),
                                                  Text('Narration', style: detailsTheme.textTheme.titleSmall),
                                                  const SizedBox(height: 6),
                                                  Wrap(spacing: 8, children: [
                                                    tile(3, (constraints.maxWidth - 8) / 2),
                                                    tile(4, (constraints.maxWidth - 8) / 2),
                                                  ]),
                                                ],
                                              ],
                                            );
                                          },
                                        ),
                                        const SizedBox(height: 12),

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
                                              _BookReviewEditor(
                                                  key: ValueKey(b.id), book: b),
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

                                        if (b.isbn?.trim().isNotEmpty == true ||
                                            (b.publisher?.trim().isNotEmpty ==
                                                    true &&
                                                b.publisher?.trim() !=
                                                    b.author.trim())) ...[
                                          Card.filled(
                                            margin: EdgeInsets.zero,
                                            child: Padding(
                                              padding: const EdgeInsets.all(20),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text('Edition information',
                                                      style: detailsTheme
                                                          .textTheme
                                                          .titleMedium),
                                                  if (b.isbn
                                                          ?.trim()
                                                          .isNotEmpty ==
                                                      true) ...[
                                                    const SizedBox(height: 8),
                                                    SelectableText(
                                                        'ISBN ${b.isbn}'),
                                                  ],
                                                  if (b.publisher
                                                              ?.trim()
                                                              .isNotEmpty ==
                                                          true &&
                                                      b.publisher?.trim() !=
                                                          b.author.trim()) ...[
                                                    const SizedBox(height: 8),
                                                    Text(b.publisher!),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 16),
                                        ],
                                        _ClayDetailsCreamCard(
                                          padding: const EdgeInsets.all(20),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Text('Reading Timeline'),
                                              if ((b.audioDurationSeconds ??
                                                      0) >
                                                  0)
                                                _buildDetailRow(
                                                  icon:
                                                      Icons.headphones_rounded,
                                                  label: 'Audiobook length',
                                                  value:
                                                      '${(b.audioDurationSeconds! / 3600).toStringAsFixed(1)} hours',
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
                                                  for (final s in ReadingStatus
                                                      .selectable)
                                                    _ClayReadingStatusPill(
                                                      label: s.label,
                                                      selected:
                                                          b.status.canonical ==
                                                              s,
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
    this.onChanged,
  );
  final String label;
  final IconData empty;
  final IconData filled;
  final Color color;
  final int value;
  final ValueChanged<int> onChanged;
  static const emptyColor = Color(0xFF9E8EC4);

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
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: fgColor, size: 25),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 12,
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

class _BookReviewEditor extends ConsumerStatefulWidget {
  const _BookReviewEditor({super.key, required this.book});
  final Book book;

  @override
  ConsumerState<_BookReviewEditor> createState() => _BookReviewEditorState();
}

class _BookReviewEditorState extends ConsumerState<_BookReviewEditor> {
  final _review = TextEditingController();
  final _ratings = {'spice': 0, 'fluff': 0, 'tear': 0, 'humor': 0};
  int? _overall;
  bool? _readAgain;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  HttpBookRepository get _repository =>
      ref.read(bookRepositoryProvider) as HttpBookRepository;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await _repository.getBookReview(widget.book.id);
      if (!mounted) return;
      _overall = data?['rating'] as int? ??
          (widget.book.rating == null || widget.book.rating! < 1
              ? null
              : widget.book.rating!.round());
      _review.text = data?['review'] as String? ?? '';
      _readAgain = data?['readAgain'] as bool?;
      for (final key in _ratings.keys.toList()) {
        _ratings[key] = data?[key] as int? ?? 0;
      }
      setState(() {
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load the review.');
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _repository.saveBookReview(widget.book.id, {
        ..._ratings,
        'rating': _overall,
        'review': _review.text.trim(),
        'readAgain': _readAgain,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Review saved')),
        );
      }
    } catch (_) {
      if (mounted)
        setState(() => _error =
            'Could not save the review. Check your connection and retry.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _review.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return _error == null
          ? const LinearProgressIndicator()
          : TextButton(onPressed: _load, child: Text('${_error!} Retry'));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _IconRating('Overall review', Icons.star_border, Icons.star,
            ClayColors.amber, _overall ?? 0, (value) {
          if (!_saving) setState(() => _overall = value == 0 ? null : value);
        }),
        for (final key in _ratings.keys)
          _IconRating(
            {
              'spice': 'Spice',
              'fluff': 'Fluff',
              'tear': 'Tear',
              'humor': 'Humor'
            }[key]!,
            Icons.star_border,
            Icons.star,
            ClayColors.deepPurple,
            _ratings[key]!,
            (value) {
              if (!_saving) setState(() => _ratings[key] = value);
            },
          ),
        const SizedBox(height: 12),
        const Text('Would you read this book again?'),
        Wrap(
          spacing: 8,
          children: [
            for (final answer in [true, false])
              ChoiceChip(
                  label: Text(answer ? 'Yes' : 'No'),
                  selected: _readAgain == answer,
                  onSelected: _saving
                      ? null
                      : (selected) => setState(
                          () => _readAgain = selected ? answer : null)),
          ],
        ),
        TextField(
            controller: _review,
            enabled: !_saving,
            minLines: 2,
            maxLines: 6,
            decoration: const InputDecoration(labelText: 'Your review')),
        if (_error != null) Text(_error!),
        const SizedBox(height: 12),
        FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save review')),
      ],
    );
  }
}
