import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/design/booklynn_tokens.dart';
import '../../../../core/widgets/book_cover.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart';
import '../../../../shared/utils/book_file_navigation.dart';
import '../../../dnf/screens/dnf_cinematic_screen.dart';

/// Native 2D book quick-action card rendered when tapping a book in
/// Bookshelf Detail, Currently Reading, TBR, Completed, and DNF views.
class BookInspectionOverlay extends ConsumerStatefulWidget {
  const BookInspectionOverlay({
    super.key,
    required this.book,
    required this.onClose,
    this.onRemoveFromShelf,
    this.removeFromShelfLabel,
    this.extraAction,
  });

  final Book book;
  final VoidCallback onClose;
  final VoidCallback? onRemoveFromShelf;
  final String? removeFromShelfLabel;
  final Widget? extraAction;

  @override
  ConsumerState<BookInspectionOverlay> createState() =>
      _BookInspectionOverlayState();
}

class _BookInspectionOverlayState extends ConsumerState<BookInspectionOverlay> {
  bool _busy = false;

  Future<void> _updateStatus(ReadingStatus next) async {
    if (_busy) return;
    if (next == ReadingStatus.dnf) {
      await DnfCinematicScreen.trigger(context, book: widget.book);
      return;
    }

    setState(() => _busy = true);
    try {
      await ref.read(booksProvider.notifier).setStatus(widget.book.id, next);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Moved "${widget.book.title}" to ${next.label}.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not update status: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = BooklynnPalette.of(context);
    final latest = ref
            .watch(booksProvider)
            .valueOrNull
            ?.where((b) => b.id == widget.book.id)
            .firstOrNull ??
        widget.book;
    final pct = (latest.progress * 100).round();
    final hasDocument = latest.files.any((f) => !f.format.isAudio);
    final hasAudio = latest.files.any((f) => f.format.isAudio);

    return Container(
      padding: const EdgeInsets.all(BooklynnSpacing.md),
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(BooklynnSpacing.radiusSheet),
        border: Border.all(color: palette.border),
        boxShadow: [
          BoxShadow(
            color: palette.shadow,
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: palette.accentSoft,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  latest.status.label,
                  style: BooklynnTypography.label(
                    context,
                    size: 11,
                    color: palette.accentDeep,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (latest.pages > 0)
                Text(
                  'Page ${latest.currentPage}/${latest.pages} · $pct%',
                  style: BooklynnTypography.body(context, size: 12),
                )
              else if (latest.progress > 0)
                Text(
                  '$pct% completed',
                  style: BooklynnTypography.body(context, size: 12),
                ),
              const Spacer(),
              IconButton(
                tooltip: 'Close details',
                onPressed: widget.onClose,
                icon: Icon(Icons.close_rounded, color: palette.ink),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 52,
                  height: 74,
                  child: BookCover(book: latest),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      latest.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: BooklynnTypography.display(context, size: 19),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      latest.author.isEmpty ? 'Unknown Author' : latest.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BooklynnTypography.body(context, size: 13),
                    ),
                    if (latest.completionDate != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Completed ${DateFormat.yMMMd().format(latest.completionDate!)}'
                        '${latest.rereadCompletions.isNotEmpty ? ' · ${latest.rereadCompletions.length} reread(s)' : ''}',
                        style: BooklynnTypography.body(context, size: 12),
                      ),
                    ],
                    if (latest.dnfReason != null &&
                        latest.dnfReason!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Paused reason: ${latest.dnfReason}',
                        style: BooklynnTypography.body(context, size: 12),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: BooklynnSpacing.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => context.push('/book/${latest.id}'),
                icon: const Icon(Icons.menu_book_rounded, size: 17),
                label: const Text('Details'),
              ),
              if (hasDocument)
                FilledButton.tonalIcon(
                  onPressed: () => openBookDocument(context, latest),
                  icon: const Icon(Icons.chrome_reader_mode_rounded, size: 17),
                  label: const Text('Read'),
                ),
              if (hasAudio)
                FilledButton.tonalIcon(
                  onPressed: () => openBookAudio(context, latest),
                  icon: const Icon(Icons.headphones_rounded, size: 17),
                  label: const Text('Listen'),
                ),
              PopupMenuButton<ReadingStatus>(
                enabled: !_busy,
                onSelected: _updateStatus,
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: ReadingStatus.currentlyReading,
                    child: Text('Move to Currently Reading'),
                  ),
                  PopupMenuItem(
                    value: ReadingStatus.wantToRead,
                    child: Text('Move to TBR'),
                  ),
                  PopupMenuItem(
                    value: ReadingStatus.completed,
                    child: Text('Mark as Completed'),
                  ),
                  PopupMenuItem(
                    value: ReadingStatus.dnf,
                    child: Text('Retire as DNF'),
                  ),
                ],
                child: Chip(
                  avatar: const Icon(Icons.swap_horiz_rounded, size: 16),
                  label: Text(_busy ? 'Saving...' : 'Change Status'),
                ),
              ),
              if (widget.onRemoveFromShelf != null)
                OutlinedButton.icon(
                  onPressed: widget.onRemoveFromShelf,
                  icon:
                      const Icon(Icons.remove_circle_outline_rounded, size: 16),
                  label: Text(widget.removeFromShelfLabel ?? 'Remove'),
                ),
              if (widget.extraAction != null) widget.extraAction!,
            ],
          ),
        ],
      ),
    );
  }
}
