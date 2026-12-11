import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/design/booklynn_tokens.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_scaffold.dart';
import '../widgets/clay_button.dart';
import '../widgets/clay_text_field.dart';
import '../widgets/forgot_password_dialog.dart';
import '../widgets/social_login_row.dart';

class LoginScreen extends ConsumerStatefulWidget {
  final String? redirectTo;
  final bool sessionExpired;

  const LoginScreen({
    super.key,
    this.redirectTo,
    this.sessionExpired = false,
  });

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _submitting = false;
  String? _inlineError;

  @override
  void initState() {
    super.initState();
    if (widget.sessionExpired) {
      _inlineError = 'Your session has expired. Please sign in again.';
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String get _postAuthDestination {
    final r = widget.redirectTo;
    if (r != null &&
        r.startsWith('/') &&
        !r.startsWith('/login') &&
        !r.startsWith('/signup')) {
      return r;
    }
    return '/home';
  }

  Future<void> _handleLogin() async {
    if (_submitting || ref.read(authNotifierProvider).isLoading) return;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    try {
      final success = await ref.read(authNotifierProvider.notifier).login(
            email: _emailController.text.trim(),
            password: _passwordController.text.trim(),
          );
      if (!mounted) return;
      if (success) {
        GoRouter.maybeOf(context)?.go(_postAuthDestination);
      } else {
        _setError(ref.read(authNotifierProvider).error ?? 'Login failed');
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _handleSocial(String provider) async {
    if (_submitting || ref.read(authNotifierProvider).isLoading) return;
    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    try {
      final success =
          await ref.read(authNotifierProvider.notifier).loginWithSocial(provider);
      if (!mounted) return;
      if (success) {
        GoRouter.maybeOf(context)?.go(_postAuthDestination);
      } else {
        final error = ref.read(authNotifierProvider).error;
        if (error != null && error.isNotEmpty) {
          _setError(error);
        }
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  void _setError(String message) {
    setState(() => _inlineError = message);
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final palette = BooklynnPalette.of(context);
    final isBusy = _submitting || authState.isLoading;

    return AuthScaffold(
      headerAsset: 'assets/images/auth/login_header.png',
      title: 'Welcome back',
      subtitle: 'Step back into your personal reading sanctuary',
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/landing');
        }
      },
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_inlineError != null) ...[
              _AuthNoticeBanner(
                message: _inlineError!,
                isSessionNotice: widget.sessionExpired &&
                    _inlineError!.contains('session has expired'),
                onDismiss: () => setState(() => _inlineError = null),
              ),
              const SizedBox(height: 14),
            ],
            ClayTextField(
              controller: _emailController,
              hintText: 'Email or Username',
              icon: Icons.person_rounded,
              enabled: !isBusy,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              validator: (val) => val == null || val.trim().isEmpty
                  ? 'Please enter your email or username'
                  : null,
            ),
            const SizedBox(height: 14),
            ClayTextField(
              controller: _passwordController,
              hintText: 'Password',
              icon: Icons.lock_rounded,
              enabled: !isBusy,
              isPassword: true,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _handleLogin(),
              validator: (val) => val == null || val.isEmpty
                  ? 'Please enter your password'
                  : null,
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: isBusy
                    ? null
                    : () async {
                        final email = await ForgotPasswordDialog.show(
                          context,
                          api: ref.read(authApiServiceProvider),
                        );
                        if (mounted && email != null) {
                          _emailController.text = email;
                          _passwordController.clear();
                        }
                      },
                child: Text(
                  'Forgot Password?',
                  style: GoogleFonts.inter(
                    color: palette.accent,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            ClayButton(
              label: 'Login',
              isLoading: isBusy,
              onPressed: isBusy ? null : _handleLogin,
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(child: Container(height: 1, color: palette.border)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'or continue with',
                    style: GoogleFonts.inter(
                      color: palette.inkMuted,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Expanded(child: Container(height: 1, color: palette.border)),
              ],
            ),
            const SizedBox(height: 18),
            AbsorbPointer(
              absorbing: isBusy,
              child: Opacity(
                opacity: isBusy ? 0.6 : 1.0,
                child: SocialLoginRow(onSocialSelect: _handleSocial),
              ),
            ),
            const SizedBox(height: 22),
            Center(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.center,
                children: [
                  Text(
                    "Don't have an account? ",
                    style: GoogleFonts.inter(
                      color: palette.inkMuted,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  GestureDetector(
                    onTap: isBusy
                        ? null
                        : () {
                            final redirect = widget.redirectTo;
                            context.go(
                              redirect != null
                                  ? '/signup?redirect=${Uri.encodeComponent(redirect)}'
                                  : '/signup',
                            );
                          },
                    child: Text(
                      'Sign Up',
                      style: GoogleFonts.inter(
                        color: palette.accent,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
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
  }
}

class _AuthNoticeBanner extends StatelessWidget {
  const _AuthNoticeBanner({
    required this.message,
    required this.isSessionNotice,
    required this.onDismiss,
  });

  final String message;
  final bool isSessionNotice;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final palette = BooklynnPalette.of(context);
    final accent = isSessionNotice ? palette.accent : palette.error;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: accent.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Icon(
              isSessionNotice
                  ? Icons.schedule_rounded
                  : Icons.error_outline_rounded,
              size: 18,
              color: accent,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: GoogleFonts.inter(
                  color: palette.ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            IconButton(
              onPressed: onDismiss,
              visualDensity: VisualDensity.compact,
              iconSize: 16,
              color: palette.inkMuted,
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
      ),
    );
  }
}
