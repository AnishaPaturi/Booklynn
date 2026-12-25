import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/network/network_providers.dart';

class TelegramCatalogueScreen extends ConsumerStatefulWidget {
  const TelegramCatalogueScreen({super.key});
  @override
  ConsumerState<TelegramCatalogueScreen> createState() => _TelegramCatalogueScreenState();
}

class _TelegramCatalogueScreenState extends ConsumerState<TelegramCatalogueScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();

  void _prefetchNextPage() {
    if (_scroll.hasClients && _scroll.position.extentAfter < 500 &&
        !_loading && !_error && _more && _items.isNotEmpty) {
      _load();
    }
  }
  final _items = <Map<String, dynamic>>[];
  String _query = '';
  bool _loading = false, _more = true, _error = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_prefetchNextPage);
    Future.microtask(() { if (mounted) _load(reset: true); });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (!reset && (_loading || !_more)) return;
    if (reset && _scroll.hasClients) _scroll.jumpTo(0);
    final generation = ++_generation;
    setState(() {
      if (reset) {
        _query = _search.text.trim();
        _items.clear();
        _more = true;
      }
      _loading = true;
      _error = false;
    });
    try {
      final response = await ref.read(apiClientProvider).get('/discovery/catalogue',
          queryParameters: {'q': _query, 'limit': 50, 'offset': _items.length});
      if (!mounted || generation != _generation) return;
      if (response is! List) throw const FormatException('Invalid catalogue');
      final page = response.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      setState(() {
        _items.addAll(page);
        _more = page.length == 50;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() { _loading = false; _error = true; });
    }
  }

  Future<void> _open(String? value) async {
    final uri = Uri.tryParse(value ?? '');
    if (uri == null || uri.scheme != 'https' || uri.host != 't.me') return;
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Unable to open Telegram')));
  }

  Widget _cover(Map<String, dynamic> item, {double width = 44, double height = 64}) {
    final uri = Uri.tryParse(item['cover_url']?.toString() ?? '');
    final fallback = SizedBox(width: width, height: height,
      child: const Icon(Icons.menu_book));
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Image.network(uri.toString(), width: width, height: height,
        cacheWidth: (width * MediaQuery.devicePixelRatioOf(context)).ceil(),
        fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback),
    );
  }

  String _subtitle(Map<String, dynamic> item) {
    final series = item['series']?.toString();
    final number = item['series_number']?.toString();
    return [item['author']?.toString(),
      if (series != null && series.isNotEmpty)
        number == null ? series : '$series #$number',
    ].whereType<String>().join(' • ');
  }

  Widget _details(BuildContext context, Map<String, dynamic> item) {
    final title = item['title']?.toString() ?? 'Book details';
    final description = item['description']?.toString() ?? '';
    final link = Uri.tryParse(item['message_url']?.toString() ?? '');
    final canOpen = link != null && link.scheme == 'https' &&
        link.host == 't.me' && link.userInfo.isEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Book details')),
      body: SafeArea(child: ListView(padding: const EdgeInsets.all(24), children: [
        Center(child: _cover(item, width: 160, height: 232)),
        const SizedBox(height: 20),
        Text(title, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(_subtitle(item), style: Theme.of(context).textTheme.titleMedium),
        for (final field in ['genres', 'tropes'])
          if ((item[field]?.toString() ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(field == 'genres' ? 'Genres' : 'Tropes',
                style: Theme.of(context).textTheme.titleMedium),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final tag in item[field].toString().split(','))
                if (tag.trim().isNotEmpty) Chip(label: Text(tag.trim())),
            ]),
          ],
        const SizedBox(height: 24),
        Text('About the book', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(description.isEmpty ? 'No synopsis available.' : description),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: canOpen ? () => _open(link.toString()) : null,
          icon: const Icon(Icons.send),
          label: const Text('Open in Telegram'),
        ),
        if (!canOpen) const Text('No Telegram message link available.'),
      ])),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Telegram Catalogue')),
    body: SafeArea(child: Column(children: [
      Padding(padding: const EdgeInsets.all(16), child: TextField(
        controller: _search, maxLength: 200,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _load(reset: true),
        decoration: InputDecoration(labelText: 'Search title, author, series or tropes',
          suffixIcon: IconButton(icon: const Icon(Icons.search), onPressed: () => _load(reset: true))),
      )),
      Expanded(child: RefreshIndicator(onRefresh: () => _load(reset: true),
        child: ListView.builder(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: _items.length + 1,
          itemBuilder: (context, index) {
            if (index == _items.length) {
              if (_loading) return const Center(child: CircularProgressIndicator());
              if (_error) return Center(child: TextButton(onPressed: () => _load(), child: const Text('Catalogue unavailable. Retry')));
              if (_items.isEmpty) return const Center(child: Text('No catalogue books found.'));
              if (_more) return Center(child: TextButton(onPressed: () => _load(), child: const Text('Load more')));
              return const SizedBox(height: 24);
            }
            final item = _items[index];
            return Card(child: ListTile(
              leading: _cover(item),
              title: Text(item['title']?.toString() ?? ''),
              subtitle: Text(_subtitle(item)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (context) => _details(context, item))),
            ));
          },
        ),
      )),
    ])),
  );
}
