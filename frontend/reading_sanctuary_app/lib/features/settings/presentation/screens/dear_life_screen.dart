import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/network_providers.dart';
import '../../../authentication/presentation/providers/auth_provider.dart';
import '../../../reading_activity/activity_store.dart';

String? normalizeDearLifeCode(String input) {
  final code = input.trim().toLowerCase();
  return RegExp(r'^[a-f0-9]{20}$').hasMatch(code) ? code : null;
}

class DearLifeScreen extends ConsumerWidget {
  const DearLifeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owner = ref.watch(authNotifierProvider.select((a) => a.user?.id));
    if (owner == null) {
      return Scaffold(
          appBar: AppBar(title: const Text('Dear, Life')),
          body: const Center(child: Text('Sign in to Booklynn to connect.')));
    }
    return _AccountLink(key: ValueKey(owner), owner: owner);
  }
}

class _AccountLink extends ConsumerStatefulWidget {
  final String owner;
  const _AccountLink({required super.key, required this.owner});
  @override
  ConsumerState<_AccountLink> createState() => _AccountLinkState();
}

class _AccountLinkState extends ConsumerState<_AccountLink>
    with WidgetsBindingObserver {
  final _code = TextEditingController();
  Map<String, dynamic>? _status;
  bool _busy = false;
  String? _notice, _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_request('status'));
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          ModalRoute.of(context)?.isCurrent == true) {
        unawaited(_request('status'));
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_request('status'));
    if (state == AppLifecycleState.paused) _code.clear();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _code.dispose();
    super.dispose();
  }

  Future<void> _request(String action) async {
    if (_busy || !mounted) return;
    final api = ref.read(apiClientProvider).boundToCurrentSession();
    bool current() =>
        mounted &&
        api.tokenProvider() != null &&
        ref.read(authNotifierProvider).user?.id == widget.owner;
    if (!current()) return;
    final body = <String, String>{};
    if (action == 'pair') {
      final value = normalizeDearLifeCode(_code.text);
      _code.clear();
      if (value == null) {
        setState(() => _error = 'Enter the 20-character pairing code.');
        return;
      }
      body['code'] = value;
    }
    setState(() {
      _busy = true;
      _error = null;
      if (action != 'status') _notice = null;
    });
    try {
      if (action == 'sync') await ref.read(readingActivityProvider)?.sync();
      if (!current()) return;
      if (action != 'status') {
        final result = await api.post('/dear-life/$action', body: body);
        if (!current()) return;
        if (action == 'sync' && result['queued'] == true) {
          _notice = 'Sync requested. Check the last successful sync below.';
        }
        if (action == 'disconnect') _status = null;
      }
      final result = await api.get('/dear-life/status');
      if (!current()) return;
      if (result is! Map<String, dynamic> || result['connected'] is! bool) {
        throw const FormatException();
      }
      setState(() => _status = result);
    } catch (e) {
      if (current()) {
        setState(() {
          _error = switch (e is ApiException ? e.statusCode : 0) {
            400 =>
              'Invalid or expired code. Generate a new code in Dear, Life.',
            409 => 'Check both connection screens before trying again.',
            429 => 'Too many attempts. Wait a minute before retrying.',
            _ => action == 'pair'
                ? 'Pairing could not be confirmed. Check Dear, Life before retrying.'
                : action == 'disconnect'
                    ? 'Disconnect has not been confirmed. Revoke access in Dear, Life if needed.'
                    : 'Unable to refresh. Check your network and server configuration.'
          };
        });
      }
    } finally {
      body.clear();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open() async {
    try {
      if (await launchUrl(
          Uri.parse('https://dear-life-five.vercel.app/journal/booklynn'),
          mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {}
    if (mounted) {
      setState(() =>
          _error = 'Open dear-life-five.vercel.app and select Connected Apps.');
    }
  }

  String _when(dynamic value) {
    final d = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    return d == null
        ? 'Never'
        : '${MaterialLocalizations.of(context).formatMediumDate(d)} · ${TimeOfDay.fromDateTime(d).format(context)}';
  }

  Future<void> _disconnect() async {
    final confirm = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: const Text('Disconnect Dear, Life?'),
                content: const Text(
                    'Existing imports will stay in Dear, Life. To erase them, use its Connected Apps settings.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Disconnect'))
                ]));
    if (confirm == true && mounted) await _request('disconnect');
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    final connected = s?['connected'] == true;
    final revoking = s?['state'] == 'revoking';
    final enabled = s?['configured'] == true;
    return Scaffold(
        appBar: AppBar(title: const Text('Dear, Life'), actions: [
          IconButton(
              tooltip: 'Refresh connection',
              onPressed: _busy ? null : () => _request('status'),
              icon: const Icon(Icons.refresh))
        ]),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          if (_busy) const LinearProgressIndicator(),
          Text(
              connected
                  ? 'Connected'
                  : revoking
                      ? 'Disconnect pending'
                      : s == null
                          ? 'Checking connection'
                          : enabled
                              ? 'Disconnected'
                              : 'Server setup required',
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          if (_error != null)
            Semantics(
                liveRegion: true,
                child: Text(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error))),
          if (_notice != null) Text(_notice!),
          if (s != null && !enabled)
            const Text(
                'The Booklynn server needs Dear, Life configuration before it can synchronize.'),
          if (connected) ...[
            SelectableText('Booklynn account · ${widget.owner}'),
            Text(
                'Linked · ${_when(s!["linked"])}\nLast attempt · ${_when(s["lastAttempt"])}\nLast successful sync · ${_when(s["lastSync"])}'),
            Text('Pending · ${s["pending"]}    Failed · ${s["failed"]}'),
            if (s['error'] != null)
              const Text(
                  'Delivery interrupted. Booklynn will retry automatically.'),
            Text(
                'History · ${s["finished"] == true ? "Complete" : "In progress"}'),
            const SizedBox(height: 16),
            const Text('Sharing permissions'),
            Wrap(spacing: 6, children: [
              for (final name in (s['permissions'] as List? ?? []))
                Chip(label: Text(name.toString()))
            ]),
            FilledButton(
                onPressed: _busy || !enabled ? null : () => _request('sync'),
                child: const Text('Synchronize now')),
            OutlinedButton(
                onPressed: _busy ? null : _disconnect,
                child: const Text('Disconnect')),
          ] else if (enabled && !revoking) ...[
            const Text(
                'In Dear, Life, open Connected Apps → Booklynn. Choose permissions and generate a code. It expires in 10 minutes.'),
            TextField(
                controller: _code,
                enabled: !_busy,
                autocorrect: false,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: false,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'One-time pairing code'),
                onSubmitted: (_) => _request('pair')),
            FilledButton(
                onPressed: _busy ? null : () => _request('pair'),
                child: const Text('Connect Dear, Life')),
          ],
          TextButton.icon(
              onPressed: _open,
              icon: const Icon(Icons.open_in_new),
              label: Text(connected
                  ? 'Manage permissions in Dear, Life'
                  : 'Open Dear, Life')),
          const Text(
              'Books and audio files stay on your device. Only permitted activity is shared.'),
        ]));
  }
}
