import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import '../../../../core/account_preferences.dart';
import '../../../../core/design/booklynn_tokens.dart';
import '../../../../core/network/api_config.dart';
import '../../../onboarding/onboarding_preferences.dart';
import '../../../profile/presentation/widgets/html_avatar_selector.dart';
import '../providers/auth_provider.dart';
import '../theme/auth_palette.dart';
import '../widgets/auth_scaffold.dart';
import '../widgets/clay_button.dart';
import '../widgets/clay_text_field.dart';
import '../widgets/social_login_row.dart';

class SignUpScreen extends ConsumerStatefulWidget {
  final String? redirectTo;
  final String initialUsername;
  final Future<void> Function()? onAuthenticated;

  const SignUpScreen({
    super.key,
    this.redirectTo,
    this.initialUsername = '',
    this.onAuthenticated,
  });

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final _formKey = GlobalKey<FormState>();
  late final _usernameController =
      TextEditingController(text: widget.initialUsername);
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  String? _selectedGender;
  bool _submitting = false;
  String? _inlineError;
  OnboardingDraft? _onboardingDraft;

  @override
  void initState() {
    super.initState();
    _loadOnboardingDraft();
  }

  Future<void> _loadOnboardingDraft() async {
    final draft = await OnboardingPreferences.loadDraft();
    if (!mounted || draft == null) return;
    setState(() {
      _onboardingDraft = draft;
      if (_usernameController.text.trim().isEmpty) {
        final suggested = draft.handle.trim().isNotEmpty
            ? draft.handle.trim()
            : draft.displayName.trim();
        if (suggested.isNotEmpty) {
          _usernameController.text = suggested;
        }
      }
    });
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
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

  Future<void> _handleSignUp() async {
    if (_submitting || ref.read(authNotifierProvider).isLoading) return;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    try {
      if (_selectedGender != null) {
        final genderKey = _selectedGender == 'male' ? 'boy' : 'girl';
        ref.read(userGenderProvider.notifier).state = genderKey;
      }
      final success = await ref.read(authNotifierProvider.notifier).register(
            email: _emailController.text.trim(),
            password: _passwordController.text.trim(),
            username: _usernameController.text.trim(),
            gender: _selectedGender,
          );
      if (!mounted) return;
      if (success) {
        if (_selectedGender != null) {
          final genderKey = _selectedGender == 'male' ? 'boy' : 'girl';
          ref.read(authNotifierProvider.notifier).setGender(genderKey);
          ref.read(userGenderProvider.notifier).state = genderKey;
        }
        await _finish();
      } else {
        setState(() {
          _inlineError =
              ref.read(authNotifierProvider).error ?? 'Sign up failed';
        });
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
        await _finish();
      } else {
        final error = ref.read(authNotifierProvider).error;
        if (error != null && error.isNotEmpty) {
          setState(() => _inlineError = error);
        }
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _finish() async {
    await _persistOnboardingDraftToAccount();
    final onAuthenticated = widget.onAuthenticated;
    if (onAuthenticated != null) {
      await onAuthenticated();
    } else if (mounted) {
      GoRouter.maybeOf(context)?.go(_postAuthDestination);
    }
  }

  Future<void> _persistOnboardingDraftToAccount() async {
    final draft = _onboardingDraft;
    if (draft == null) return;
    try {
      final prefs = await AccountPreferences.getInstance();
      await prefs.setString('booklynn_avatar_id', draft.avatarId);
      await prefs.setString('booklynn_avatar_aura', draft.auraId);
      if (draft.avatarCustomB64 != null && draft.avatarCustomB64!.isNotEmpty) {
        await prefs.setString(
          'booklynn_avatar_custom_b64',
          draft.avatarCustomB64!,
        );
      }
      if (draft.bio.trim().isNotEmpty) {
        await prefs.setString('booklynn_profile_bio', draft.bio.trim());
      }
      await prefs.setBool(
        'booklynn_onboarding_reminders',
        draft.remindersEnabled,
      );
      await prefs.setString('booklynn_reminder_time', draft.reminderTime);
      ref.invalidate(selectedAvatarSelectionProvider);

      final token = ref.read(authNotifierProvider).user?.token;
      if (token != null && token.isNotEmpty) {
        final headers = {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        };
        try {
          await http.put(
            Uri.parse('${ApiConfig.baseUrl}/setup'),
            headers: headers,
            body: jsonEncode({
              'revision': 0,
              'step': 24,
              'complete': true,
              'data': draft.toJson(),
            }),
          );
        } catch (_) {}
        if (draft.annualGoal > 0) {
          final year = DateTime.now().year;
          try {
            await http.post(
              Uri.parse('${ApiConfig.baseUrl}/analytics/goals'),
              headers: headers,
              body: jsonEncode({
                'goalType': 'BOOKS_COMPLETED',
                'targetValue': draft.annualGoal,
                'periodType': 'YEARLY',
                'startDate': '$year-01-01',
                'endDate': '$year-12-31',
              }),
            );
          } catch (_) {}
        }
        if (draft.firstBookTitle.trim().isNotEmpty) {
          try {
            await http.post(
              Uri.parse('${ApiConfig.baseUrl}/books'),
              headers: headers,
              body: jsonEncode({
                'title': draft.firstBookTitle.trim(),
                'author': draft.firstBookAuthor.trim().isEmpty
                    ? 'Unknown Author'
                    : draft.firstBookAuthor.trim(),
                'readingStatus': draft.firstBookStatus,
              }),
            );
          } catch (_) {}
        }
      }
      await OnboardingPreferences.markCompleted();
      await OnboardingPreferences.clearDraft();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final palette = BooklynnPalette.of(context);
    final isBusy = _submitting || authState.isLoading;

    final form = Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_onboardingDraft != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: palette.accentSoft.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.border),
              ),
              child: Row(
                children: [
                  Icon(Icons.auto_awesome_rounded,
                      size: 18, color: palette.accentDeep),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Sanctuary ready · ${_onboardingDraft!.annualGoal} books/yr · ${_onboardingDraft!.timber} shelf',
                      style: GoogleFonts.inter(
                        color: palette.ink,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_inlineError != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: palette.error.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.error.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Icon(Icons.error_outline_rounded,
                      size: 18, color: palette.error),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _inlineError!,
                      style: GoogleFonts.inter(
                        color: palette.ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() => _inlineError = null),
                    visualDensity: VisualDensity.compact,
                    iconSize: 16,
                    color: palette.inkMuted,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          ClayTextField(
            controller: _usernameController,
            hintText: 'Username',
            icon: Icons.person_rounded,
            enabled: !isBusy,
            textInputAction: TextInputAction.next,
            validator: (v) {
              if (v == null || v.trim().isEmpty) {
                return 'Please enter your username';
              }
              if (v.trim().length > 100) {
                return 'Username cannot exceed 100 characters';
              }
              return null;
            },
          ),
          const SizedBox(height: 14),
          ClayTextField(
            controller: _emailController,
            hintText: 'Email Address',
            icon: Icons.email_rounded,
            enabled: !isBusy,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            validator: (v) {
              final value = v?.trim() ?? '';
              if (value.isEmpty || !_emailRegex.hasMatch(value)) {
                return 'Please enter a valid email address';
              }
              return null;
            },
          ),
          const SizedBox(height: 14),
          ClayTextField(
            controller: _passwordController,
            hintText: 'Password',
            icon: Icons.lock_rounded,
            enabled: !isBusy,
            isPassword: true,
            textInputAction: TextInputAction.next,
            validator: (v) {
              final value = v ?? '';
              if (value.length < 8) {
                return 'Password must be at least 8 characters';
              }
              if (value.length > 72) {
                return 'Password cannot exceed 72 characters';
              }
              return null;
            },
          ),
          const SizedBox(height: 14),
          ClayTextField(
            controller: _confirmPasswordController,
            hintText: 'Confirm Password',
            icon: Icons.verified_user_rounded,
            enabled: !isBusy,
            isPassword: true,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _handleSignUp(),
            validator: (v) => v == null || v.isEmpty
                ? 'Please confirm your password'
                : v.trim() != _passwordController.text.trim()
                    ? 'Passwords do not match'
                    : null,
          ),
          const SizedBox(height: 14),
          _buildGenderSelector(context, enabled: !isBusy),
          const SizedBox(height: 22),
          ClayButton(
            label: 'Sign Up',
            isLoading: isBusy,
            onPressed: isBusy ? null : _handleSignUp,
          ),
          if (isBusy)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Creating your Booklynn account...',
                textAlign: TextAlign.center,
                style: BooklynnTypography.body(context, size: 12.5),
              ),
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
                  'Already have an account? ',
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
                                ? '/login?redirect=${Uri.encodeComponent(redirect)}'
                                : '/login',
                          );
                        },
                  child: Text(
                    'Login',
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
    );

    if (widget.onAuthenticated != null) return form;

    return AuthScaffold(
      headerAsset: 'assets/images/auth/signup_header.png',
      title: 'Create your sanctuary',
      subtitle: 'Sync your books, shelves, and reading streaks',
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/landing');
        }
      },
      child: form,
    );
  }

  Widget _buildGenderSelector(BuildContext context, {required bool enabled}) {
    final palette = BooklynnPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        color: AuthPalette.inputBgOf(context),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: AuthPalette.inputBorderOf(context),
          width: 1.4,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 4),
            child: Text(
              'Gender',
              style: GoogleFonts.inter(
                color: palette.inkMuted,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          RadioGroup<String>(
            groupValue: _selectedGender,
            onChanged: enabled
                ? (val) => setState(() => _selectedGender = val)
                : (_) {},
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: enabled
                        ? () => setState(() => _selectedGender = 'male')
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Radio<String>(
                            value: 'male',
                            activeColor: palette.accentDeep,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                          const SizedBox(width: 6),
                          Flexible(child: Text(
                            'Male',
                            style: GoogleFonts.inter(
                              color: palette.ink,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          )),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: enabled
                        ? () => setState(() => _selectedGender = 'female')
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Radio<String>(
                            value: 'female',
                            activeColor: palette.accentDeep,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                          const SizedBox(width: 6),
                          Flexible(child: Text(
                            'Female',
                            style: GoogleFonts.inter(
                              color: palette.ink,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          )),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
