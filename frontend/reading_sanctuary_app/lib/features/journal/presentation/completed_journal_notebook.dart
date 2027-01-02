import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/account_preferences.dart';
import '../../../core/network/network_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../annotations/providers/annotation_providers.dart';
import '../../annotations/domain/annotation_type.dart';
import '../../tracker/application/quotes_highlights_provider.dart';
import '../../../core/widgets/book_cover.dart';
import '../application/completed_journal_records.dart';
import '../application/journal_provider.dart';

class CompletedJournalNotebook extends StatefulWidget {
  const CompletedJournalNotebook({super.key, required this.records, required this.entries, required this.onEdit});
  final List<CompletedJournalRecord> records;
  final List<JournalEntry> entries;
  final void Function(CompletedJournalRecord) onEdit;

  @override
  State<CompletedJournalNotebook> createState() => _CompletedJournalNotebookState();
}

class _CompletedJournalNotebookState extends State<CompletedJournalNotebook> {
  int? _year;
  int _page = 0;
  bool _favoritesOnly = false;
  Set<String> _favorites = {};
  int _favoriteLoad = 0;

  @override
  void initState() {
    super.initState();
    _loadFavorites();
  }

  @override
  void didUpdateWidget(covariant CompletedJournalNotebook oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.records.map((r) => r.id).join('|') != widget.records.map((r) => r.id).join('|')) {
      _loadFavorites();
    }
  }

  Future<void> _loadFavorites() async {
    final generation = ++_favoriteLoad;
    try {
      final store = await AccountPreferences.getInstance();
      final favorites = <String>{};
      for (final record in widget.records) {
        final raw = store.getString('illustrated_journal_v1:${record.id}');
        if (raw == null) continue;
        try {
          if ((jsonDecode(raw) as Map)['_favorite'] == 'true') favorites.add(record.id);
        } catch (_) { continue; }
      }
      if (mounted && generation == _favoriteLoad) setState(() => _favorites = favorites);
    } catch (_) {
      if (mounted && generation == _favoriteLoad) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Could not load favourite reviews')));
      }
    }
  }
  static const _pageSize = 9;

  @override
  Widget build(BuildContext context) {
    final visible = widget.records.where((r) => !_favoritesOnly || _favorites.contains(r.id)).toList();
    final years = visible.map((r) => r.year).whereType<int>().toSet().toList()..sort((a,b) => b.compareTo(a));
    final year = _year == -1 && visible.any((r) => r.year == null) ? null : years.contains(_year) ? _year : (years.isEmpty ? null : years.first);
    final records = visible.where((r) => r.year == year).toList();
    final pages = (records.length / _pageSize).ceil() + (records.length % _pageSize == 0 ? 1 : 0);
    final page = _page.clamp(0, pages - 1).toInt();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          Expanded(child: Text(_favoritesOnly ? 'Favourite reviews' : 'My reading memories')),
          IconButton(tooltip: _favoritesOnly ? 'Show all reviews' : 'Show favourite reviews', icon: Icon(_favoritesOnly ? Icons.favorite : Icons.favorite_border), onPressed: () { setState(() { _favoritesOnly = !_favoritesOnly; _page = 0; _year = null; }); _loadFavorites(); }),
          DropdownButton<int>(
            value: year ?? -1,
            items: [
              for (final y in years) DropdownMenuItem(value: y, child: Text('$y')),
              if (visible.any((r) => r.year == null) || years.isEmpty)
                const DropdownMenuItem(value: -1, child: Text('Undated')),
            ],
            onChanged: (v) => setState(() { _year = v; _page = 0; }),
          ),
        ]),
      ),
      if (_favoritesOnly && visible.isEmpty) const Expanded(child: Center(child: Text('No favourite reviews yet'))) else Expanded(child: Container(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xffe2d5c0), Color(0xfffaf4e8), Color(0xfffaf4e8), Color(0xffefe4d2)], stops: [0, .045, .95, 1]),
          border: Border.all(color: const Color(0xffc9b89f)),
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(2, 4))],
        ),
        child: CustomPaint(
          painter: _PaperDots(),
          child: AnimatedSwitcher(
            duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 320),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(position: Tween<Offset>(begin: const Offset(.06, 0), end: Offset.zero).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)), child: child),
            ),
            child: GridView.builder(
            key: ValueKey('$year:$page'),
            padding: const EdgeInsets.all(14),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: .56),
            itemCount: _pageSize,
            itemBuilder: (context, i) {
              final index = page * _pageSize + i;
              final record = index < records.length ? records[index] : null;
              return Column(children: [
                Expanded(child: record == null
                  ? Container(decoration: BoxDecoration(border: Border.all(color: const Color(0xffbfb0a1))), alignment: Alignment.center, child: Text('${index+1}', style: const TextStyle(color: Color(0xff89796d))))
                  : InkWell(onTap: () async { await Navigator.of(context).push(PageRouteBuilder<void>(transitionDuration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 380), reverseTransitionDuration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 280), pageBuilder: (_, __, ___) => _ReviewPage(record: record, entries: widget.entries, onEdit: () => widget.onEdit(record)), transitionsBuilder: (_, animation, __, child) => FadeTransition(opacity: animation, child: ScaleTransition(scale: Tween<double>(begin: .96, end: 1).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)), child: child)))); if (mounted) await _loadFavorites(); }, child: Hero(tag: 'journal-cover:${record.id}', child: BookCover(book: record.book, borderRadius: 2, elevation: 2, aspectRatio: null)))),
                const SizedBox(height: 5),
                _Stars(rating: record?.rating),
              ]);
            },
          ),
          ),
        ),
      )),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(tooltip: 'Previous page', onPressed: page > 0 ? () => setState(() => _page = page - 1) : null, icon: const Icon(Icons.chevron_left)),
        Text('${page+1} / $pages'),
        IconButton(tooltip: 'Next page', onPressed: page+1 < pages ? () => setState(() => _page = page + 1) : null, icon: const Icon(Icons.chevron_right)),
      ]),
    ]);
  }
}

class _Stars extends StatelessWidget {
  const _Stars({this.rating});
  final double? rating;
  @override
  Widget build(BuildContext context) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
    for (var i=0; i<5; i++) Flexible(child: Icon((rating ?? 0) >= i+1 ? Icons.star : (rating ?? 0) >= i+.5 ? Icons.star_half : Icons.star_border, size: 15, color: const Color(0xff89617d))),
  ]);
}

class _PaperDots extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = const Color(0xffd9cebd);
    canvas.drawLine(const Offset(7, 0), Offset(7, size.height), Paint()..color = const Color(0xffc6b69e)..strokeWidth = 1);
    for (double x=8; x<size.width; x+=12) {
      for (double y=8; y<size.height; y+=12) { canvas.drawCircle(Offset(x,y), .65, p); }
    }
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ReviewPage extends ConsumerStatefulWidget {
  const _ReviewPage({required this.record, required this.entries, required this.onEdit});
  final CompletedJournalRecord record;
  final List<JournalEntry> entries;
  final VoidCallback onEdit;
  @override
  ConsumerState<_ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends ConsumerState<_ReviewPage> {
  final GlobalKey _exportKey = GlobalKey();
  AccountPreferences? _store;
  Map<String, String> _edits = {};
  bool _saving = false;
  String? _error;
  String get _key => 'illustrated_journal_v1:${widget.record.id}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final store = await AccountPreferences.getInstance();
      final raw = store.getString(_key);
      final edits = raw == null ? <String,String>{} : Map<String,String>.from(jsonDecode(raw) as Map);
      if (mounted) setState(() { _store = store; _edits = edits; });
      if (mounted && store.getString('$_key:pendingBackup') != null) {
        setState(() => _saving = true);
        try { await _automaticBackup(edits); } finally { if (mounted) setState(() => _saving = false); }
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Saved review could not be loaded.');
    }
  }

  // Explicit backup/restore avoids silently replacing offline edits.
  Future<void> _automaticBackup(Map<String,String> edits) async {
    final store = _store;
    if (store == null || !mounted) return;
    final payload = Map<String,String>.from(edits)..remove('_photo');
    final pendingKey = '$_key:pendingBackup';
    final versionKey = '$_key:serverVersion';
    try {
      await store.setString(pendingKey, jsonEncode(payload));
      if (!mounted) return;
      final api = ref.read(apiClientProvider).boundToCurrentSession();
      final book = widget.record.book;
      final path = '/books/${book.id}/illustrated-reviews';
      final rows = await api.get(path);
      if (rows is! List) throw StateError('Unexpected backup response');
      Map? existing;
      for (final row in rows) {
        if (row is! Map) continue;
        final raw = row['document_json'];
        final doc = raw is String ? jsonDecode(raw) : raw;
        if (doc is Map && doc['nativeCompletionId'] == widget.record.id) {
          existing = row;
          break;
        }
      }
      final body = <String,dynamic>{
        'titleHeading': book.title,
        'ratingStars': book.rating,
        'document': {'nativeCompletionId': widget.record.id, 'nativeEdits': payload},
        'design': {'nativeFormat': 1},
        'privacySettings': {'shareWithDearLife': false},
      };
      dynamic response;
      if (existing == null) {
        response = await api.post(path, body: {...body, 'useAiGeneration': false, 'consentGranted': false, 'idempotencyKey': 'native-journal:${widget.record.id}'});
        if (response is Map) response = response['review'];
      } else {
        if (store.getString(versionKey) != existing['version'].toString()) {
          if (mounted) setState(() => _error = 'A server backup exists. Use Journal backup to resolve the difference. Local edits retained.');
          return;
        }
        response = await api.put('$path/${existing['id']}', body: {...body, 'expectedVersion': existing['version'], 'changeSummary': 'Automatic native Journal backup'});
      }
      if (response is! Map || response['version'] == null) throw StateError('Backup not confirmed');
      final raw = response['document_json'];
      final doc = raw is String ? jsonDecode(raw) : raw;
      if (doc is! Map || doc['nativeEdits'] is! Map ||
          !mapEquals(Map<String,String>.from(doc['nativeEdits'] as Map), payload)) {
        throw StateError('Backup content differs');
      }
      await store.setString(versionKey, response['version'].toString());
      await store.remove(pendingKey);
    } catch (_) {
      if (mounted) setState(() => _error = 'Backup pending. Your changes are saved on this device.');
    }
  }

  Future<void> _backupReview() async {
    if (_store == null || _saving) return;
    final choice = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Journal backup'),
      content: const Text('Back up your review text and decorations, or restore the saved version. Personal photos remain on this device.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, 'restore'), child: const Text('Restore')),
        FilledButton(onPressed: () => Navigator.pop(ctx, 'backup'), child: const Text('Back up')),
      ],
    ));
    if (!mounted || choice == null) return;
    setState(() => _saving = true);
    try {
      final api = ref.read(apiClientProvider);
      final book = widget.record.book;
      final path = '/books/${book.id}/illustrated-reviews';
      final rows = await api.get(path);
      if (rows is! List) throw StateError('Unexpected backup response');
      Map? existing;
      for (final row in rows) {
        if (row is! Map) continue;
        final raw = row['document_json'];
        final doc = raw is String ? jsonDecode(raw) : raw;
        if (doc is Map && doc['nativeCompletionId'] == widget.record.id) {
          existing = row;
          break;
        }
      }
      if (!mounted) return;
      if (choice == 'restore') {
        if (existing == null) throw StateError('No backup exists');
        final raw = existing['document_json'];
        final doc = raw is String ? jsonDecode(raw) : raw;
        final restored = Map<String,String>.from(doc['nativeEdits'] as Map);
        restored.remove('_photo');
        if (_edits.containsKey('_photo')) restored['_photo'] = _edits['_photo']!;
        final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
          title: const Text('Replace local review?'),
          content: const Text('Restoring replaces local review text and decorations with the backed-up version. Your local photo is retained.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Restore'))],
        ));
        if (!mounted || confirm != true) return;
        if (!await _store!.setString(_key, jsonEncode(restored))) throw StateError('Local restore failed');
        await _store!.setString('$_key:serverVersion', existing['version'].toString());
        await _store!.remove('$_key:pendingBackup');
        if (mounted) setState(() => _edits = restored);
      } else {
        final edits = Map<String,String>.from(_edits)..remove('_photo');
        final body = <String,dynamic>{
          'titleHeading': book.title,
          'ratingStars': book.rating,
          'document': {'nativeCompletionId': widget.record.id, 'nativeEdits': edits},
          'design': {'nativeFormat': 1},
          'privacySettings': {'shareWithDearLife': false},
        };
        if (existing == null) {
          await api.post(path, body: {...body, 'useAiGeneration': false, 'consentGranted': false, 'idempotencyKey': 'native-journal:${widget.record.id}'});
        } else {
          final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
            title: const Text('Replace backed-up review?'),
            content: const Text('The previous version is retained in server history.'),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Back up'))],
          ));
          if (!mounted || confirm != true) return;
          await api.put('$path/${existing['id']}', body: {...body, 'expectedVersion': existing['version'], 'changeSummary': 'Native Journal backup'});
        }
      }
      if (mounted) {
        setState(() => _error = null);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(choice == 'restore' ? 'Review restored' : 'Review backed up')));
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Journal backup or restore unavailable. Local review retained.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit(String title, String value) async {
    if (_store == null || _saving) return;
    var draft = value;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextFormField(initialValue: value, minLines: 3, maxLines: 8, onChanged: (v) => draft = v),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, draft), child: const Text('Save')),
        ],
      ),
    );
    if (!mounted || result == null) return;
    setState(() => _saving = true);
    final next = {..._edits, title: result};
    try {
      if (!await _store!.setString(_key, jsonEncode(next))) throw StateError('Save failed');
      if (mounted) setState(() { _edits = next; _error = null; });
      await _automaticBackup(next);
    } catch (_) {
      if (mounted) setState(() => _error = 'Review could not be saved. Please try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _exportImage({bool pdf = false, bool share = false}) async {
    if (_saving) return;
    try {
      final boundary = _exportKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null || boundary.debugNeedsPaint) throw StateError('Review is not ready');
      final ratio = (4096 / boundary.size.longestSide).clamp(.25, 2.0).toDouble();
      final image = await boundary.toImage(pixelRatio: ratio);
      try {
        final data = await image.toByteData(format: pdf ? ui.ImageByteFormat.rawStraightRgba : ui.ImageByteFormat.png);
        if (data == null) throw StateError('Image encoding failed');
        final name = widget.record.book.title.replaceAll(RegExp(r'[^a-zA-Z0-9 _-]'), '_');
        final raw = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
        final extension = pdf ? 'pdf' : 'png';
        final bytes = pdf ? _reviewPdf(raw, image.width, image.height) : raw;
        if (share && !kIsWeb && Platform.isIOS) {
          await const MethodChannel('booklynn/journal_share').invokeMethod<bool>('share', {'name': '$name-review.$extension', 'bytes': bytes});
          return;
        }
        final saved = await FilePicker.platform.saveFile(dialogTitle: 'Export journal review', fileName: '$name-review.$extension', type: FileType.custom, allowedExtensions: [extension], bytes: bytes);
        if (mounted && saved != null) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Review image saved')));
      } finally { image.dispose(); }
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not export this review image.');
    }
  }

  Future<void> _organizeReview(String reflections) async {
    if (_store == null || _saving || reflections.trim().isEmpty) return;
    final consent = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Organize your reflections'),
      content: const Text('Send your existing personal reflections to the Booklynn AI service to prepare an editable draft? No changes will be saved without your approval.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Generate draft')),
      ],
    ));
    if (!mounted || consent != true) return;
    setState(() => _saving = true);
    String generated = '';
    try {
      final res = await ref.read(apiClientProvider).post('/ai-gateway/voice/grammar-organize', body: {
        'action': 'ORGANIZE',
        'transcript': 'Organize only the following personal reflections. Preserve meaning. Do not add opinions, ratings, quotes or facts.\\n$reflections',
        'bookTitle': widget.record.book.title,
        'consentGranted': true,
      });
      if (res is Map) generated = (res['processedText'] ?? res['summary'] ?? '').toString().trim();
    } catch (_) {
      if (mounted) setState(() => _error = 'AI organization is unavailable. Your original review is unchanged.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted || generated.isEmpty) return;
    await _edit('MY REVIEW', generated);
  }

  Future<void> _saveOption(String name, String value) async {
    if (_store == null || _saving) return;
    setState(() => _saving = true);
    final next = {..._edits, name: value};
    try {
      if (!await _store!.setString(_key, jsonEncode(next))) throw StateError('Save failed');
      if (mounted) setState(() { _edits = next; _error = null; });
      await _automaticBackup(next);
    } catch (_) {
      if (mounted) setState(() => _error = 'Review customization could not be saved.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addPhoto() async {
    if (_store == null || _saving) return;
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['jpg','jpeg','png','webp'], withData: true);
      if (!mounted || result == null) return;
      final bytes = result.files.single.bytes;
      if (bytes == null || bytes.length > 1024 * 1024) {
        setState(() => _error = 'Choose a JPG, PNG or WebP image under 1 MB.');
        return;
      }
      await _saveOption('_photo', base64Encode(bytes));
    } catch (_) {
      if (mounted) setState(() => _error = 'Photo could not be imported.');
    }
  }

  Future<void> _placeDecorations() async {
    if (_store == null || _saving) return;
    final result = await Navigator.of(context).push<String>(MaterialPageRoute(
      builder: (_) => _StickerEditor(initial: _edits['_placedStickers'] ?? '[]'),
    ));
    if (!mounted || result == null) return;
    setState(() => _saving = true);
    final next = {..._edits, '_placedStickers': result};
    try {
      if (!await _store!.setString(_key, jsonEncode(next))) throw StateError('Save failed');
      if (mounted) setState(() { _edits = next; _error = null; });
      await _automaticBackup(next);
    } catch (_) {
      if (mounted) setState(() => _error = 'Sticker positions could not be saved.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _customize() async {
    if (_store == null || _saving) return;
    final next = Map<String,String>.from(_edits);
    final accepted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, update) => SafeArea(
        child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Decorate your review', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 16),
            const Text('Paper colour'),
            Wrap(spacing: 8, children: [
              for (final c in [0xfffaf4e8, 0xfffff8fa, 0xffeee8fa, 0xffeaf3eb, 0xffffffff])
                ChoiceChip(label: CircleAvatar(backgroundColor: Color(c), radius: 12), selected: next['_paper'] == '$c', onSelected: (_) => update(() => next['_paper'] = '$c')),
            ]),
            const Text('Accent colour'),
            Wrap(spacing: 8, children: [
              for (final c in [0xff785783, 0xff984e66, 0xff426c85, 0xff52735a, 0xff76523b])
                ChoiceChip(label: CircleAvatar(backgroundColor: Color(c), radius: 12), selected: next['_accent'] == '$c', onSelected: (_) => update(() => next['_accent'] = '$c')),
              ActionChip(label: const Text('Book colours'), onPressed: () => update(() => next.remove('_accent'))),
            ]),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Handwritten style'), value: next['_font'] == 'handwriting', onChanged: (v) => update(() => next['_font'] = v ? 'handwriting' : 'standard')),
            const Text('Decorative stickers'),
            Wrap(spacing: 8, children: [
              for (final sticker in ['♡','✦','❀','☾','☆','❧'])
                ActionChip(label: Text(sticker, style: const TextStyle(fontSize: 24)), onPressed: () => update(() { final old = next['_decorations'] ?? ''; if (old.length < 60) next['_decorations'] = '$old $sticker'; })),
              ActionChip(label: const Text('Clear'), onPressed: () => update(() => next['_decorations'] = '')),
            ]),
            Text(next['_decorations'] ?? '', style: const TextStyle(fontSize: 24)),
            const SizedBox(height: 12),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save decorations')),
          ],
        )),
      )),
    );
    if (!mounted || accepted != true) return;
    setState(() => _saving = true);
    try {
      if (!await _store!.setString(_key, jsonEncode(next))) throw StateError('Save failed');
      if (mounted) setState(() { _edits = next; _error = null; });
      await _automaticBackup(next);
    } catch (_) {
      if (mounted) setState(() => _error = 'Decorations could not be saved.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.record.book;
    final quotes = <String>{};
    final annotationNotes = <String>{};
    var loading = false;
    var failed = false;
    for (final file in b.files) {
      final result = ref.watch(bookFileAnnotationsProvider(BookAnnotationParams(bookId: file.ownerBookId ?? b.id, bookFileId: file.id)));
      loading = loading || result.isLoading;
      failed = failed || result.hasError;
      for (final a in result.valueOrNull ?? []) {
        if (a.isDeletedLocally) continue;
        final text = a.selectedText?.trim() ?? '';
        if (text.isNotEmpty && (a.type == AnnotationType.highlight || a.type == AnnotationType.quote)) quotes.add(text);
        final note = a.noteText?.trim() ?? '';
        if (note.isNotEmpty) annotationNotes.add(note);
      }
    }
    for (final item in ref.watch(quotesHighlightsProvider)) {
      if (item.source.trim().toLowerCase() == b.title.trim().toLowerCase() && item.text.trim().isNotEmpty) quotes.add(item.text.trim());
    }
    final defaultAccent = b.coverColors.isEmpty ? const Color(0xff785783) : Color.lerp(b.coverColors.first, Colors.black, .45)!;
    final accent = Color(int.tryParse(_edits['_accent'] ?? '') ?? defaultAccent.toARGB32());
    final paper = Color(int.tryParse(_edits['_paper'] ?? '') ?? 0xfffaf4e8);
    final handwriting = _edits['_font'] == 'handwriting';
    final decorations = _edits['_decorations'] ?? '';
    final notes = ref.watch(journalProvider).where((e) => e.bookId == b.id).map((e) => e.content).where((s) => s.trim().isNotEmpty).join('\n\n');
    Widget section(String title, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(color: accent, padding: const EdgeInsets.all(6), child: Row(children: [Expanded(child: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))), IconButton(tooltip: 'Edit $title', color: Colors.white, icon: const Icon(Icons.edit_outlined, size: 18), onPressed: _store == null || _saving ? null : () => _edit(title, _edits[title] ?? value))])),
        Container(constraints: const BoxConstraints(minHeight: 48), padding: const EdgeInsets.all(8), child: Text(_edits[title] ?? value, style: TextStyle(color: const Color(0xff40352e), fontSize: 14, fontFamily: handwriting ? 'cursive' : null))),
      ]),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Book Review'), actions: [if (!kIsWeb && Platform.isIOS) PopupMenuButton<String>(tooltip: 'Share review', icon: const Icon(Icons.ios_share), enabled: !_saving, onSelected: (format) => _exportImage(pdf: format == 'pdf', share: true), itemBuilder: (_) => const [PopupMenuItem(value: 'png', child: Text('Share image')), PopupMenuItem(value: 'pdf', child: Text('Share PDF'))]), IconButton(tooltip: 'Journal backup', onPressed: _store == null || _saving ? null : _backupReview, icon: const Icon(Icons.cloud_upload_outlined)), IconButton(tooltip: 'Export review image', onPressed: _saving ? null : () => _exportImage(), icon: const Icon(Icons.download_outlined)), IconButton(tooltip: 'Export review PDF', onPressed: _saving ? null : () => _exportImage(pdf: true), icon: const Icon(Icons.picture_as_pdf_outlined)), IconButton(tooltip: 'Favourite review', onPressed: _store == null || _saving ? null : () => _saveOption('_favorite', _edits['_favorite'] == 'true' ? 'false' : 'true'), icon: Icon(_edits['_favorite'] == 'true' ? Icons.favorite : Icons.favorite_border)), IconButton(tooltip: 'Arrange stickers', onPressed: _store == null || _saving ? null : _placeDecorations, icon: const Icon(Icons.auto_awesome_outlined)), IconButton(tooltip: 'Decorate review', onPressed: _store == null || _saving ? null : _customize, icon: const Icon(Icons.palette_outlined)), IconButton(tooltip: 'Add personal note', onPressed: widget.onEdit, icon: const Icon(Icons.edit_outlined))]),
      backgroundColor: paper,
      body: SafeArea(child: SingleChildScrollView(child: RepaintBoundary(key: _exportKey, child: ColoredBox(color: paper, child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
        if (_saving) const LinearProgressIndicator(),
        Text(b.title, textAlign: TextAlign.center, style: TextStyle(fontFamily: 'serif', fontSize: 30, fontWeight: FontWeight.bold, color: accent)),
        Text(b.author, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xff40352e), fontStyle: FontStyle.italic)),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Hero(tag: 'journal-cover:${widget.record.id}', child: BookCover(book: b, borderRadius: 3))),
          const SizedBox(width: 12),
          Expanded(child: section('ABOUT THE BOOK', [b.genre, if(b.pages>0) '${b.pages} pages', if(b.publicationDate!=null) 'Published ${b.publicationDate!.year}'].where((s)=>s.trim().isNotEmpty).join('\n'))),
        ]),
        const SizedBox(height: 12),
        _Stars(rating: b.rating),
        const SizedBox(height: 16),
        section('OVERVIEW', b.description),
        if (loading) const LinearProgressIndicator(),
        if (failed) const Text('Some saved highlights could not be loaded.', style: TextStyle(color: Color(0xff785783))),
        section('FAVOURITE QUOTE', quotes.isEmpty ? '' : quotes.first),
        section('MY REVIEW', [notes, ...annotationNotes].where((s) => s.trim().isNotEmpty).join('\n\n')),
        if ((_edits['MY REVIEW'] ?? [notes, ...annotationNotes].join('\n\n')).trim().isNotEmpty)
          TextButton.icon(onPressed: _store == null || _saving ? null : () => _organizeReview(_edits['MY REVIEW'] ?? [notes, ...annotationNotes].join('\n\n')), icon: const Icon(Icons.auto_awesome), label: const Text('Organize my reflections with AI')),
        section('SAVED HIGHLIGHTS', quotes.skip(1).join('\n\n')),
        section('WHAT I LOVED', ''),
        section('WHO SHOULD READ THIS?', b.recommendation ?? ''),
        section('FINAL THOUGHT', ''),
        if ((_edits['_photo'] ?? '').isNotEmpty)
          Image.memory(base64Decode(_edits['_photo']!), fit: BoxFit.contain, height: 220, errorBuilder: (_, __, ___) => const Text('Saved image unavailable')),
        Wrap(alignment: WrapAlignment.center, children: [
          TextButton.icon(onPressed: _store == null || _saving ? null : _addPhoto, icon: const Icon(Icons.add_photo_alternate_outlined), label: const Text('Add or replace photo')),
          if ((_edits['_photo'] ?? '').isNotEmpty)
            TextButton(onPressed: _saving ? null : () => _saveOption('_photo', ''), child: const Text('Remove photo')),
        ]),
        if (readStickers(_edits['_placedStickers'] ?? '[]').isNotEmpty) _StickerCanvas(stickers: readStickers(_edits['_placedStickers'] ?? '[]')),
        if (decorations.isNotEmpty) Text(decorations, textAlign: TextAlign.center, style: TextStyle(color: accent, fontSize: 28)),
      ])))))),
    );
  }
}

List<Map<String,dynamic>> readStickers(String raw) {
  try {
    return (jsonDecode(raw) as List).map((v) => Map<String,dynamic>.from(v as Map)).where((v) => v['symbol'] is String && v['x'] is num && v['y'] is num).take(40).toList();
  } catch (_) { return []; }
}

class _StickerCanvas extends StatelessWidget {
  const _StickerCanvas({required this.stickers, this.onMove, this.onRemove});
  final List<Map<String,dynamic>> stickers;
  final void Function(int, double, double)? onMove;
  final void Function(int)? onRemove;
  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1.35,
    child: LayoutBuilder(builder: (context, box) {
      final w = (box.maxWidth - 64).clamp(1.0, double.infinity).toDouble();
      final h = (box.maxHeight - 48).clamp(1.0, double.infinity).toDouble();
      return Container(
        decoration: BoxDecoration(color: const Color(0xfffaf4e8), border: Border.all(color: const Color(0xffc9b89f)), borderRadius: BorderRadius.circular(8)),
        child: CustomPaint(painter: _PaperDots(), child: Stack(children: [
          for (var i = 0; i < stickers.length; i++)
            Positioned(
              left: (stickers[i]['x'] as num).clamp(0,1) * w,
              top: (stickers[i]['y'] as num).clamp(0,1) * h,
              child: GestureDetector(
                onPanUpdate: onMove == null ? null : (event) => onMove!(i, ((stickers[i]['x'] as num) + event.delta.dx/w).clamp(0,1).toDouble(), ((stickers[i]['y'] as num) + event.delta.dy/h).clamp(0,1).toDouble()),
                onLongPress: onRemove == null ? null : () => onRemove!(i),
                child: Container(width: 64, height: 48, alignment: Alignment.center,
                  decoration: stickers[i]['symbol'] == 'tape' ? BoxDecoration(color: const Color(0xffd8c0e9), borderRadius: BorderRadius.circular(3)) : null,
                  child: Text(stickers[i]['symbol'] == 'tape' ? '✦ ✦ ✦' : stickers[i]['symbol'] as String, style: TextStyle(fontSize: stickers[i]['symbol'] == 'tape' ? 15 : 32, color: const Color(0xff785783))),
                ),
              ),
            ),
        ])),
      );
    }),
  );
}

class _StickerEditor extends StatefulWidget {
  const _StickerEditor({required this.initial});
  final String initial;
  @override
  State<_StickerEditor> createState() => _StickerEditorState();
}
class _StickerEditorState extends State<_StickerEditor> {
  late final List<Map<String,dynamic>> stickers = readStickers(widget.initial);
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Scrapbook decorations'), actions: [
      TextButton(onPressed: () => Navigator.pop(context, jsonEncode(stickers)), child: const Text('Save')),
    ]),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Drag decorations to arrange them. Long press to remove.'),
      const SizedBox(height: 12),
      _StickerCanvas(stickers: stickers, onMove: (i,x,y) => setState(() { stickers[i]['x'] = x; stickers[i]['y'] = y; }), onRemove: (i) => setState(() => stickers.removeAt(i))),
      const SizedBox(height: 16),
      Wrap(spacing: 8, children: [
        for (final symbol in ['♡','✦','❀','☾','☆','❧','tape'])
          ActionChip(label: Text(symbol == 'tape' ? 'Washi tape' : symbol), onPressed: stickers.length >= 40 ? null : () => setState(() => stickers.add({'symbol':symbol,'x':.5,'y':.5}))),
        ActionChip(label: const Text('Clear all'), onPressed: () => setState(stickers.clear)),
      ]),
    ])),
  );
}

// Raster PDF with bounded page dimensions and lossless RGB compression.
Uint8List _reviewPdf(Uint8List rgba, int width, int height) {
  final out = BytesBuilder();
  final offsets = <int>[0];
  void write(String value) => out.add(ascii.encode(value));
  void object(int id, String body) {
    offsets.add(out.length);
    write('$id 0 obj\n$body\nendobj\n');
  }
  final pageWidth = 595.0;
  final scale = pageWidth / width;
  final pageHeight = height * scale;
  final rgb = Uint8List(width * height * 3);
  for (var i = 0, j = 0; i < rgba.length; i += 4) {
    final alpha = rgba[i+3];
    for (var c = 0; c < 3; c++) {
      rgb[j++] = (rgba[i+c] * alpha + 255 * (255-alpha)) ~/ 255;
    }
  }
  final compressed = zlib.encode(rgb);
  write('%PDF-1.4\n');
  object(1, '<< /Type /Catalog /Pages 2 0 R >>');
  object(2, '<< /Type /Pages /Kids [3 0 R] /Count 1 >>');
  object(3, '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $pageWidth $pageHeight] /Resources << /XObject << /Im0 4 0 R >> >> /Contents 5 0 R >>');
  offsets.add(out.length);
  write('4 0 obj\n<< /Type /XObject /Subtype /Image /Width $width /Height $height /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode /Length ${compressed.length} >>\nstream\n');
  out.add(compressed);
  write('\nendstream\nendobj\n');
  final commands = 'q $pageWidth 0 0 $pageHeight 0 0 cm /Im0 Do Q\n';
  object(5, '<< /Length ${commands.length} >>\nstream\n${commands}endstream');
  final xref = out.length;
  write('xref\n0 6\n0000000000 65535 f \n');
  for (final offset in offsets.skip(1)) {
    write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  write('trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n');
  return out.takeBytes();
}
