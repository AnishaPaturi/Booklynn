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
  final _items = <Map<String, dynamic>>[];
  String _query = '';
  bool _loading = false, _more = true, _error = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    Future.microtask(() { if (mounted) _load(reset: true); });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (!reset && (_loading || !_more)) return;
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

  Widget _cover(Map<String, dynamic> item) {
    final uri = Uri.tryParse(item['cover_url']?.toString() ?? '');
    const fallback = SizedBox(width: 44, height: 64,
      child: Icon(Icons.menu_book));
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Image.network(uri.toString(), width: 44, height: 64,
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Telegram Catalogue')),
    body: SafeArea(child: Column(children: [
      Padding(padding: const EdgeInsets.all(16), child: TextField(
        controller: _search, maxLength: 200,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _load(reset: true),
        decoration: InputDecoration(labelText: 'Search title, author or series',
          suffixIcon: IconButton(icon: const Icon(Icons.search), onPressed: () => _load(reset: true))),
      )),
      Expanded(child: RefreshIndicator(onRefresh: () => _load(reset: true),
        child: ListView.builder(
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
            return Card(child: ExpansionTile(
              leading: _cover(item),
              title: Text(item['title']?.toString() ?? ''),
              subtitle: Text(_subtitle(item)),
              children: [
                if (item['description'] != null) Padding(padding: const EdgeInsets.all(16), child: Text(item['description'].toString())),
                if (item['message_url'] != null) TextButton.icon(
                  onPressed: () => _open(item['message_url'].toString()),
                  icon: const Icon(Icons.send), label: const Text('View in Telegram')),
              ],
            ));
          },
        ),
      )),
    ])),
  );
}
