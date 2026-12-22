import '../../../audiobook/presentation/providers/audiobook_library_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/widgets/book_cover.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart';

class DeletedBooksScreen extends ConsumerWidget {
  const DeletedBooksScreen({super.key});

  Future<void> _restoreBook(
      BuildContext context, WidgetRef ref, Book book) async {
    try {
      if (book.id.startsWith('local-audio:')) {
        await ref.read(audiobookLibraryProvider.notifier).restoreAudiobook(
              book.id.substring('local-audio:'.length),
            );
      } else {
        await ref.read(booksProvider.notifier).restoreBook(book.id);
      }
      if (context.mounted) {
        final target = book.previousStatus?.label ?? 'Library';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '"${book.title}" restored to $target',
              style: GoogleFonts.inter(
                color: Theme.of(context).colorScheme.onInverseSurface,
                fontWeight: FontWeight.w500,
              ),
            ),
            backgroundColor: Theme.of(context).colorScheme.inverseSurface,
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to restore book: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
            behavior: SnackBarBehavior.floating,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          ),
        );
      }
    }
  }

  Future<void> _confirmPermanentDelete(
      BuildContext context, WidgetRef ref, Book book) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.48),
      builder: (ctx) => AlertDialog(
        title: const Text('Delete forever?'),
        content: Text('Permanently delete "${book.title}" and all its reading data and files? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete forever'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        if (book.id.startsWith('local-audio:')) {
          await ref
              .read(audiobookLibraryProvider.notifier)
              .permanentlyDeleteAudiobook(
                book.id.substring('local-audio:'.length),
              );
        } else {
          await ref.read(booksProvider.notifier).permanentlyDeleteBook(book.id);
        }
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '"${book.title}" was permanently removed.',
                style: GoogleFonts.inter(
                  color: Theme.of(context).colorScheme.onInverseSurface,
                  fontWeight: FontWeight.w500,
                ),
              ),
              backgroundColor: Theme.of(context).colorScheme.inverseSurface,
              behavior: SnackBarBehavior.floating,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to permanently delete: $e'),
              backgroundColor: Theme.of(context).colorScheme.error,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deletedAudio = ref.watch(audiobookLibraryProvider).allBooks.where(
          (audio) =>
              audio.deletedAt != null &&
              audio.deletedAt!.add(Book.trashRetention).isAfter(DateTime.now()),
        );
    final deletedAsync = ref.watch(deletedBooksProvider).whenData((books) => [
          ...books,
          for (final audio in deletedAudio)
            Book(
              id: 'local-audio:${audio.id}',
              title: audio.title,
              author: audio.author,
              genre: '',
              description: audio.description ?? '',
              status: ReadingStatus.deleted,
              progress: 0,
              pages: 0,
              formats: const [BookFormat.audiobook],
              addedAt: audio.dateAdded,
              deletedAt: audio.deletedAt,
              coverColors: const [],
            ),
        ]);
    final isWide = MediaQuery.of(context).size.width >= 800;

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(children: [
                IconButton(
                  tooltip: 'Back to Library',
                  onPressed: () => context.canPop() ? context.pop() : context.go('/library'),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text('Trash', style: theme.textTheme.titleLarge)),
              ]),
            ),
            Expanded(
              child: deletedAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => Center(child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Could not load deleted books'),
                    TextButton(onPressed: () => ref.invalidate(deletedBooksProvider), child: const Text('Retry')),
                  ],
                )),
                data: (books) => books.isEmpty
                  ? Center(child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        CircleAvatar(radius: 36, backgroundColor: scheme.primaryContainer,
                          child: Icon(Icons.auto_stories_outlined, size: 32, color: scheme.onPrimaryContainer)),
                        const SizedBox(height: 16),
                        Text('The forgotten shelf is empty', textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
                        const SizedBox(height: 8),
                        Text('Deleted books will appear here.', textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
                      ]),
                    ))
                  : ListView(
                      padding: EdgeInsets.fromLTRB(isWide ? 32 : 16, 8, isWide ? 32 : 16, 24),
                      children: [
                        Text('${books.length} deleted books', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 8),
                        const Text('Restore books to their previous status or permanently delete them.'),
                        const SizedBox(height: 16),
                        for (final book in books) _DeletedBookCard(
                          book: book,
                          onRestore: () => _restoreBook(context, ref, book),
                          onPermanentDelete: () => _confirmPermanentDelete(context, ref, book),
                        ),
                      ],
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeletedBookCard extends StatelessWidget {
  final Book book;
  final VoidCallback onRestore;
  final VoidCallback onPermanentDelete;

  const _DeletedBookCard({
    required this.book,
    required this.onRestore,
    required this.onPermanentDelete,
  });

  @override
  Widget build(BuildContext context) {
    final prevStatusLabel = book.previousStatus?.label ?? 'Want to Read';
    final expiresAt = book.trashExpiresAt;
    final expiryLabel = expiresAt == null
        ? null
        : MaterialLocalizations.of(context)
            .formatMediumDate(expiresAt.toLocal());

    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ClayCard(
        padding: const EdgeInsets.all(12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 72, height: 108, child: BookCover(book: book, borderRadius: 9, elevation: 0, aspectRatio: null)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(book.title, style: theme.textTheme.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
            Text(book.author, style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 8),
            Text('Previously: $prevStatusLabel', style: theme.textTheme.bodySmall),
            if (expiryLabel != null) Text('Permanently deletes $expiryLabel', style: theme.textTheme.bodySmall),
            Wrap(spacing: 8, runSpacing: 4, children: [
              FilledButton.tonal(onPressed: onRestore, child: const Text('Restore')),
              TextButton(onPressed: onPermanentDelete,
                style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
                child: const Text('Delete forever')),
            ]),
          ])),
        ]),
      ),
    );
  }
}
