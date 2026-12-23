import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/network_providers.dart';

class ScriptableSettingsScreen extends ConsumerStatefulWidget {
  const ScriptableSettingsScreen({super.key});

  @override
  ConsumerState<ScriptableSettingsScreen> createState() =>
      _ScriptableSettingsScreenState();
}

class _ScriptableSettingsScreenState
    extends ConsumerState<ScriptableSettingsScreen> {
  List<dynamic> _tokens = [];
  bool _busy = false;
  bool _readerEnabled = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refresh();
    });
  }

  Future<void> _refresh() async {
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final result = await ref.read(apiClientProvider).get('/widgets/tokens');
      if (!mounted) return;
      final preferences =
          await ref.read(apiClientProvider).get('/widgets/reader/preferences');
      if (!mounted) return;
      setState(() {
        _tokens = result as List<dynamic>;
        _readerEnabled = preferences['enabled'] == true;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load widget connections.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setReaderEnabled(bool enabled) async {
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await ref.read(apiClientProvider).put(
        '/widgets/reader/preferences',
        body: {'enabled': enabled},
      );

      if (mounted) {
        setState(() => _readerEnabled = enabled);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not update reader privacy settings.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createToken() async {
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final result = await ref.read(apiClientProvider).post(
        '/widgets/tokens',
        body: {'deviceName': 'Scriptable'},
      );

      if (!mounted) return;
      final token = result['token'] as String;

      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Connect Scriptable'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Copy this private token into Scriptable. '
                  'It expires after 90 days. '
                  'Do not share it with anyone.',
                ),
                const SizedBox(height: 16),
                SelectableText(token),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: token));
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Copy token'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not create a connection.');
      }
    } finally {
      if (mounted) await _refresh();
    }
  }

  Future<void> _revoke(String id) async {
    setState(() => _busy = true);

    try {
      await ref.read(apiClientProvider).delete('/widgets/tokens/$id');
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not revoke the connection.');
      }
    } finally {
      if (mounted) await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _tokens.where((item) {
      final expiry = DateTime.tryParse(
        '${item['expires_at']}',
      );
      return item['revoked_at'] == null &&
          expiry != null &&
          expiry.isAfter(DateTime.now());
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Scriptable Widgets')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Icon(Icons.widgets_outlined, size: 56),
          const SizedBox(height: 16),
          Text(
            'Connect your home screen',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          const Text(
            'Connect Scriptable to your Booklynn account '
            'without requiring Apple App Group access.',
          ),
          const SizedBox(height: 20),
          const Text('Library'),
          const Text('Audiobook Player'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Booklynn Reader'),
            subtitle: const Text(
              'Allow your latest reading excerpt to be '
              'stored on the server for Scriptable. '
              'Turning this off deletes the stored excerpt.',
            ),
            value: _readerEnabled,
            onChanged: _busy ? null : _setReaderEnabled,
          ),
          const Text('Voice Recorder'),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _busy ? null : _createToken,
            icon: const Icon(Icons.link),
            label: const Text('Create connection token'),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) Text(_error!),
          const SizedBox(height: 24),
          Text(
            'Active connections',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (active.isEmpty)
            const ListTile(title: Text('No active connections')),
          for (final item in active)
            ListTile(
              leading: const Icon(Icons.phone_iphone),
              title: Text('${item['device_name']}'),
              subtitle: Text('Expires: ${item['expires_at']}'),
              trailing: TextButton(
                onPressed: _busy ? null : () => _revoke('${item['id']}'),
                child: const Text('Revoke'),
              ),
            ),
          OutlinedButton(
            onPressed: _busy ? null : _refresh,
            child: const Text('Refresh connections'),
          ),
        ],
      ),
    );
  }
}
