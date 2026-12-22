import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/network_providers.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../core/design/booklynn_tokens.dart';
import '../../../shared/models/book.dart';
import '../../../shared/services/providers.dart';
import '../application/journal_provider.dart';

/// Screen 29 — New Journal Entry (`/journal/new`):
/// Pure native Flutter distraction-free writing surface (no 3D engine loop),
/// supporting create & edit modes, book association, temporary account-scoped
/// draft recovery, duplicate submit prevention, and unsaved-changes confirmation.
class NewJournalEntryScreen extends ConsumerStatefulWidget {
  const NewJournalEntryScreen({
    super.key,
    this.existingEntry,
    this.entryId,
    this.initialBookId,
    this.initialBookTitle,
  });

  final JournalEntry? existingEntry;
  final String? entryId;
  final String? initialBookId;
  final String? initialBookTitle;

  @override
  ConsumerState<NewJournalEntryScreen> createState() =>
      _NewJournalEntryScreenState();
}

class _NewJournalEntryScreenState extends ConsumerState<NewJournalEntryScreen> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();
  final TextEditingController _tagController = TextEditingController();

  static const List<String> _moods = [
    'Inspiring',
    'Insightful',
    'Emotional',
    'Comforting',
    'Mind-bending',
    'Thrilling',
  ];

  String _selectedBookTitle = 'My Reading';
  String? _selectedBookId;
  String _selectedMood = 'Inspiring';
  double _rating = 5.0;
  List<String> _tags = [];

  bool _saving = false;
  String? _saveError;
  bool _dirty = false;
  bool _savedCompleted = false;
  bool _isReread = false;
  bool _syncingAi = false;
  JournalDraft? _recoverableDraft;
  JournalEntry? _editingEntry;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingEntry ??
        (widget.entryId != null
            ? ref
                .read(journalProvider)
                .where((e) => e.id == widget.entryId)
                .firstOrNull
            : null);

    if (existing != null) {
      _editingEntry = existing;
      _titleController.text = existing.title;
      _contentController.text = existing.content;
      _selectedBookTitle = existing.bookTitle;
      _selectedBookId = existing.bookId;
      _selectedMood = existing.mood;
      _rating = existing.rating;
      _tags = List<String>.from(existing.tags);
    } else {
      final books = ref.read(booksProvider).valueOrNull ?? const [];
      if (widget.initialBookId != null) {
        final match =
            books.where((b) => b.id == widget.initialBookId).firstOrNull;
        _selectedBookId = widget.initialBookId;
        _selectedBookTitle =
            match?.title ?? widget.initialBookTitle ?? 'My Reading';
      } else if (widget.initialBookTitle != null &&
          widget.initialBookTitle!.isNotEmpty) {
        _selectedBookTitle = widget.initialBookTitle!;
      } else if (books.isNotEmpty) {
        _selectedBookId = books.first.id;
        _selectedBookTitle = books.first.title;
      }
      _checkRecoverableDraft();
    }

    _titleController.addListener(_onChanged);
    _contentController.addListener(_onChanged);
  }

  Future<void> _checkRecoverableDraft() async {
    final draft = await ref.read(journalProvider.notifier).loadDraft();
    if (!mounted || draft == null) return;
    setState(() => _recoverableDraft = draft);
  }

  void _onChanged() {
    if (!_dirty) {
      setState(() => _dirty = true);
    }
    if (_editingEntry == null && !_savedCompleted) {
      ref.read(journalProvider.notifier).saveDraft(
            JournalDraft(
              title: _titleController.text,
              bookTitle: _selectedBookTitle,
              bookId: _selectedBookId,
              content: _contentController.text,
              mood: _selectedMood,
              rating: _rating,
              tags: _tags,
            ),
          );
    }
  }

  @override
  void dispose() {
    _titleController.removeListener(_onChanged);
    _contentController.removeListener(_onChanged);
    _titleController.dispose();
    _contentController.dispose();
    _tagController.dispose();
    super.dispose();
  }

  void _restoreDraft(JournalDraft draft) {
    setState(() {
      _titleController.text = draft.title;
      _contentController.text = draft.content;
      _selectedBookTitle = draft.bookTitle;
      _selectedBookId = draft.bookId;
      _selectedMood = draft.mood;
      _rating = draft.rating;
      _tags = List<String>.from(draft.tags);
      _recoverableDraft = null;
      _dirty = true;
    });
  }

  Future<void> _runAiSync() async {
    if (_syncingAi) return;
    setState(() => _syncingAi = true);
    try {
      final books = ref.read(booksProvider).valueOrNull ?? const <Book>[];
      final book = books
          .where((b) =>
              b.id == _selectedBookId || b.title == _selectedBookTitle)
          .firstOrNull;
      final res =
          await ref.read(apiClientProvider).post('/ai-gateway/voice/grammar-organize', body: {
        'action': 'ORGANIZE',
        'transcript':
            'Book: $_selectedBookTitle (${book?.author ?? ""}). Highlights & reflection:\n${_contentController.text}',
        'bookTitle': _selectedBookTitle,
        'consentGranted': true,
      });
      final generated = (res is Map<String, dynamic>
              ? (res['processedText'] ?? res['summary'])?.toString()
              : null) ??
          '';
      if (!mounted || generated.isEmpty) return;
      final apply = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('AI Journal Sync Preview'),
          content: SingleChildScrollView(child: Text(generated)),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Keep Current')),
            FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Apply Summary')),
          ],
        ),
      );
      if (apply == true && mounted) {
        setState(() {
          _contentController.text = generated;
          _dirty = true;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('AI Sync unavailable: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _syncingAi = false);
    }
  }

  Future<void> _exportAndShare() async {
    final summary = '''
# ${_titleController.text.trim().isEmpty ? 'Reading Journal' : _titleController.text.trim()}
Book: $_selectedBookTitle
Mood: $_selectedMood | Rating: ${_rating.toStringAsFixed(1)}/5${_isReread ? ' | Reread' : ''}
Tags: ${_tags.join(', ')}

${_contentController.text.trim()}
''';
    await Clipboard.setData(ClipboardData(text: summary));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Journal card formatted & copied for Share / Export.'),
      ),
    );
  }

  Future<bool> _saveEntry() async {
    if (_saving) return false;
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();
    if (content.isEmpty) {
      setState(() {
        _saveError = 'Please write your reflection before saving.';
      });
      return false;
    }

    setState(() {
      _saving = true;
      _saveError = null;
    });

    try {
      final resolvedTitle = title.isEmpty ? 'Reading Note' : title;
      final notifier = ref.read(journalProvider.notifier);
      if (_editingEntry != null) {
        await notifier.updateEntry(
          _editingEntry!.id,
          title: resolvedTitle,
          bookTitle: _selectedBookTitle,
          bookId: _selectedBookId,
          content: content,
          rating: _rating,
          mood: _selectedMood,
          tags: _tags,
        );
      } else {
        await notifier.addEntry(
          title: resolvedTitle,
          bookTitle: _selectedBookTitle,
          bookId: _selectedBookId,
          content: content,
          rating: _rating,
          mood: _selectedMood,
          tags: _tags,
        );
      }
      _savedCompleted = true;
      _dirty = false;
      if (mounted) {
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop(true);
        } else {
          context.go('/journal');
        }
      }
      return true;
    } catch (e) {
      if (mounted) {
        setState(() {
          _saveError = 'Could not save entry: $e';
        });
      }
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _attemptExit() async {
    final hasMeaningfulText = _dirty &&
        (_titleController.text.trim().isNotEmpty ||
            _contentController.text.trim().isNotEmpty);
    if (!hasMeaningfulText || _savedCompleted) {
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else {
        context.go('/journal');
      }
      return;
    }

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unsaved Journal Changes'),
        content: const Text(
          'You have unsaved writing in this entry. Would you like to save before leaving?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('keep'),
            child: const Text('Keep Editing'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('discard'),
            child: const Text('Discard'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop('save'),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (action == 'save') {
      await _saveEntry();
    } else if (action == 'discard') {
      await ref.read(journalProvider.notifier).clearDraft();
      if (!mounted) return;
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else {
        context.go('/journal');
      }
    }
  }

  void _addTag() {
    final tag = _tagController.text.trim();
    if (tag.isEmpty || _tags.contains(tag)) return;
    setState(() {
      _tags = [..._tags, tag];
      _tagController.clear();
    });
    _onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final palette = BooklynnPalette.of(context);
    final books = ref.watch(booksProvider).valueOrNull ?? const <Book>[];
    final bookTitles = <String>{
      'My Reading',
      'General',
      _selectedBookTitle,
      ...books.map((b) => b.title),
    }.toList();

    return PopScope(
      canPop: !_dirty || _savedCompleted,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _attemptExit();
        }
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: TextButton(
            onPressed: _saving ? null : _attemptExit,
            child: const Text('Cancel'),
          ),
          leadingWidth: 82,
          title: Text(
            _editingEntry != null ? 'Edit Journal Entry' : 'New Journal Entry',
            style: Theme.of(context).textTheme.titleMedium,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              tooltip: 'AI Sync Summary',
              onPressed: _syncingAi ? null : _runAiSync,
              icon: _syncingAi
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome_rounded),
            ),
            IconButton(
              tooltip: 'Export & Share',
              onPressed: _exportAndShare,
              icon: const Icon(Icons.ios_share_rounded),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                onPressed: _saving ? null : _saveEntry,
                child: Text(_saving ? 'Saving...' : 'Save'),
              ),
            ),
          ],
        ),
        body: Container(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_recoverableDraft != null)
                        Card(
                          margin: const EdgeInsets.only(bottom: 14),
                          color: palette.accentSoft,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Icon(Icons.restore_rounded,
                                    color: palette.accentDeep),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Recover unsaved draft?',
                                    style: BooklynnTypography.label(context,
                                        size: 13),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () {
                                    ref
                                        .read(journalProvider.notifier)
                                        .clearDraft();
                                    setState(() => _recoverableDraft = null);
                                  },
                                  child: const Text('Dismiss'),
                                ),
                                FilledButton.tonal(
                                  onPressed: () =>
                                      _restoreDraft(_recoverableDraft!),
                                  child: const Text('Restore'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: palette.surfaceElevated,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: palette.border),
                          boxShadow: [
                            BoxShadow(
                              color: palette.shadow,
                              blurRadius: 18,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              DateFormat.yMMMMd().format(
                                _editingEntry?.date ?? DateTime.now(),
                              ),
                              style:
                                  BooklynnTypography.body(context, size: 12),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _titleController,
                              textCapitalization: TextCapitalization.sentences,
                              style: GoogleFonts.inter(
                                fontSize: 21,
                                fontWeight: FontWeight.w700,
                                color: palette.ink,
                              ),
                              decoration: const InputDecoration(
                                hintText:
                                    'Entry Title (e.g. Chapter 4 Thoughts)',
                                filled: false,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                border: InputBorder.none,
                              ),
                            ),
                            const Divider(height: 20),
                            DropdownButtonFormField<String>(
                              initialValue: bookTitles.contains(_selectedBookTitle)
                                  ? _selectedBookTitle
                                  : bookTitles.first,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Book',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                              ),
                              items: bookTitles
                                  .map(
                                    (t) => DropdownMenuItem(
                                      value: t,
                                      child: Text(
                                        t,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (value) {
                                if (value == null) return;
                                final matched = books
                                    .where((b) => b.title == value)
                                    .firstOrNull;
                                setState(() {
                                  _selectedBookTitle = value;
                                  _selectedBookId = matched?.id;
                                  _dirty = true;
                                });
                              },
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'Mood:',
                              style:
                                  BooklynnTypography.label(context, size: 13),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: _moods.map((m) {
                                return ChoiceChip(
                                  label: Text(m),
                                  selected: _selectedMood == m,
                                  onSelected: (_) {
                                    setState(() {
                                      _selectedMood = m;
                                      _dirty = true;
                                    });
                                  },
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Text(
                                  'Reflection Rating: ${_rating.toStringAsFixed(1)}',
                                  style: BooklynnTypography.label(context,
                                      size: 12.5),
                                ),
                                Expanded(
                                  child: Slider(
                                    value: _rating,
                                    min: 1.0,
                                    max: 5.0,
                                    divisions: 8,
                                    onChanged: (v) {
                                      setState(() {
                                        _rating = v;
                                        _dirty = true;
                                      });
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _contentController,
                              maxLines: 10,
                              minLines: 6,
                              textCapitalization: TextCapitalization.sentences,
                              style: GoogleFonts.inter(
                                fontSize: 15,
                                height: 1.65,
                                color: palette.ink,
                              ),
                              decoration: const InputDecoration(
                                hintText:
                                    'What are you thinking? Key takeaways, favourite quotes, or emotional reactions...',
                                filled: false,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                border: InputBorder.none,
                              ),
                            ),
                            const Divider(height: 20),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _tagController,
                                    decoration: InputDecoration(
                                      hintText: 'Add tag (optional)',
                                      isDense: true,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    onSubmitted: (_) => _addTag(),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton(
                                  onPressed: _addTag,
                                  child: const Text('Add Tag'),
                                ),
                              ],
                            ),
                            if (_tags.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: _tags
                                    .map(
                                      (tag) => InputChip(
                                        label: Text('#$tag'),
                                        onDeleted: () {
                                          setState(() {
                                            _tags = _tags
                                                .where((t) => t != tag)
                                                .toList();
                                            _dirty = true;
                                          });
                                        },
                                      ),
                                    )
                                    .toList(),
                              ),
                            ],
                            if (_saveError != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                _saveError!,
                                style: TextStyle(
                                  color: palette.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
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
      ),
    );
  }
}
