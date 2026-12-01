import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/network/api_exception.dart';
import '../../data/services/auth_api_service.dart';

class ForgotPasswordDialog extends StatefulWidget {
  const ForgotPasswordDialog({
    super.key,
    required this.api,
    this.setup = false,
  });

  final AuthApiService api;
  final bool setup;

  static Future<String?> show(
    BuildContext context, {
    required AuthApiService api,
    bool setup = false,
  }) =>
      showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ForgotPasswordDialog(api: api, setup: setup),
      );

  @override
  State<ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<ForgotPasswordDialog> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String? _generatedCode;
  String? _error;
  bool _busy = false;
  bool _reset = false;
  String? _accountEmail;

  @override
  void dispose() {
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.setup) {
        final code = await widget.api.createRecoveryCode(_password.text.trim());
        if (!mounted) return;
        setState(() => _generatedCode = code);
      } else {
        final email = await widget.api.recoverPassword(
          code: _code.text.trim(),
          password: _password.text.trim(),
        );
        if (!mounted) return;
        setState(() {
          _reset = true;
          _accountEmail = email;
        });
      }
      _password.clear();
      _confirm.clear();
      _code.clear();
    } on ApiException catch (error) {
      if (mounted) {
        setState(() => _error = switch (error.statusCode) {
              400 => widget.setup
                  ? 'Check your current Booklynn password.'
                  : 'Check your recovery code. Used codes cannot be used again.',
              401 => 'Sign in again to create a recovery code.',
              _ =>
                'Could not reach password recovery. Try again when the Booklynn server is available.',
            });
      }
    } catch (_) {
      if (mounted)
        setState(() => _error = 'Could not complete password recovery.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _validatePassword(String? value) {
    final password = (value ?? '').trim();
    if (widget.setup)
      return password.isEmpty ? 'Enter your current password' : null;
    if (password.length < 8) return 'Use at least 8 characters';
    if (utf8.encode(password).length > 72) return 'Use a shorter password';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final code = _generatedCode;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(widget.setup ? 'Account recovery' : 'Reset Password'),
        scrollable: true,
        content: code != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                      'Save this one-time code somewhere safe. Anyone with it can reset your password.'),
                  const SizedBox(height: 12),
                  SelectableText(code),
                ],
              )
            : _reset
                ? Text(
                    'Password updated. Sign in as $_accountEmail with your new password.')
                : Form(
                    key: _form,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.setup
                            ? 'Enter your current password to create a one-time recovery code. Creating one replaces your previous code.'
                            : 'Enter the recovery code you saved in Settings and choose a new password. You can use the code without your email address.'),
                        if (!widget.setup) ...[
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _code,
                            autocorrect: false,
                            enableSuggestions: false,
                            decoration: const InputDecoration(
                                labelText: 'Recovery code'),
                            validator: (value) => RegExp(r'^[A-Za-z0-9_-]{43}$')
                                    .hasMatch((value ?? '').trim())
                                ? null
                                : 'Enter your saved recovery code',
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _password,
                          obscureText: true,
                          decoration: InputDecoration(
                              labelText: widget.setup
                                  ? 'Current password'
                                  : 'New password'),
                          validator: _validatePassword,
                        ),
                        if (!widget.setup)
                          TextFormField(
                            controller: _confirm,
                            obscureText: true,
                            decoration: const InputDecoration(
                                labelText: 'Confirm new password'),
                            validator: (value) =>
                                (value ?? '').trim() == _password.text.trim()
                                    ? null
                                    : 'Passwords must match',
                          ),
                        if (_busy) const LinearProgressIndicator(),
                        if (_error != null)
                          Text(_error!,
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.error)),
                      ],
                    ),
                  ),
        actions: [
          TextButton(
            onPressed:
                _busy ? null : () => Navigator.of(context).pop(_accountEmail),
            child: Text(
                _reset ? 'Back to Login' : (code == null ? 'Cancel' : 'Done')),
          ),
          if (code != null)
            FilledButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (context.mounted)
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Recovery code copied.')),
                  );
              },
              child: const Text('Copy code'),
            )
          else if (!_reset)
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(
                  widget.setup ? 'Create recovery code' : 'Set new password'),
            ),
        ],
      ),
    );
  }
}
