import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/booklynn_tokens.dart';
import '../profile/presentation/widgets/html_avatar_selector.dart';
import 'onboarding_preferences.dart';

class _StepMeta {
  final int number;
  final String category;
  final String title;
  final String subtitle;
  final bool optional;

  const _StepMeta({
    required this.number,
    required this.category,
    required this.title,
    required this.subtitle,
    this.optional = false,
  });
}

const List<_StepMeta> _onboardingSteps = [
  _StepMeta(
    number: 1,
    category: 'WELCOME',
    title: "Let's create your reading sanctuary",
    subtitle:
        'Design your cozy 2D/2.5D bookshelf, customize your literary avatar, and align your reading & listening goals in 24 quick steps.',
  ),
  _StepMeta(
    number: 2,
    category: 'STORY MEDIUM',
    title: 'How do you love to experience stories?',
    subtitle:
        'Booklynn syncs PDF, EPUB, Audiobooks, TTS, and AI Multi-Voice seamlessly.',
  ),
  _StepMeta(
    number: 3,
    category: 'ANNUAL GOAL',
    title: 'How many books would you like to read this year?',
    subtitle:
        'Choose a preset, drag the slider (0–366), or enter any custom target.',
  ),
  _StepMeta(
    number: 4,
    category: 'PACE PROJECTION',
    title: 'Here is your sustainable reading pace',
    subtitle:
        'We break your yearly target into gentle monthly and weekly milestones.',
  ),
  _StepMeta(
    number: 5,
    category: 'ENVIRONMENT',
    title: 'Choose your sanctuary setting',
    subtitle:
        'Pair your bookshelf with an inspiring 2D/2.5D atmospheric backdrop.',
  ),
  _StepMeta(
    number: 6,
    category: 'SEASON',
    title: 'Pick a favorite season outside your window',
    subtitle: 'Sets subtle seasonal warmth across your sanctuary headers.',
  ),
  _StepMeta(
    number: 7,
    category: 'COMPANION',
    title: 'Invite a cozy reading companion',
    subtitle:
        'Optional bookshelf companion keeping watch while you turn pages.',
    optional: true,
  ),
  _StepMeta(
    number: 8,
    category: 'WALLS',
    title: 'Select your wall finish',
    subtitle:
        'Frames your wood shelves in signature lavender & pastel clay tones.',
  ),
  _StepMeta(
    number: 9,
    category: 'TIMBER',
    title: 'Choose your shelf timber',
    subtitle: 'Applies warm grain and board depth to your 2D/2.5D bookcase.',
  ),
  _StepMeta(
    number: 10,
    category: 'LIGHTING',
    title: 'Dial in lamp ambience & shelf lighting',
    subtitle:
        'Control lamp color temperature, brightness, and warm shelf light strips.',
  ),
  _StepMeta(
    number: 11,
    category: 'DECOR & FIGURINES',
    title: 'Add starter decorations & figurines',
    subtitle: 'Pick objects and figurines to arrange alongside your books.',
    optional: true,
  ),
  _StepMeta(
    number: 12,
    category: 'BOTANICALS',
    title: 'Choose a shelf plant',
    subtitle: 'Tuck greenery next to your spines — zero visual clutter.',
    optional: true,
  ),
  _StepMeta(
    number: 13,
    category: 'NAMEPLATE',
    title: 'Engrave your sanctuary nameplate',
    subtitle:
        'Personalize the brass or timber plaque mounted on your top shelf.',
    optional: true,
  ),
  _StepMeta(
    number: 14,
    category: 'SANCTUARY PREVIEW',
    title: 'Your bookshelf sanctuary is ready to stock',
    subtitle:
        'Inspect your 2D/2.5D configuration below before adding your first book.',
  ),
  _StepMeta(
    number: 15,
    category: 'FIRST BOOK',
    title: 'Add your first book right now',
    subtitle:
        'Optional — enter a title and author, or skip straight to your goal habits.',
    optional: true,
  ),
  _StepMeta(
    number: 16,
    category: 'BOOK STATUS',
    title: 'Where are you with this read?',
    subtitle:
        'Helps organize your Home dashboard and Bookshelf tiers from day one.',
    optional: true,
  ),
  _StepMeta(
    number: 17,
    category: 'WEEKLY HABIT',
    title: 'How many days a week feel realistic?',
    subtitle: 'Builds compassionate streaks that respect rest days.',
  ),
  _StepMeta(
    number: 18,
    category: 'REMINDERS',
    title: 'Would you like gentle reading reminders?',
    subtitle:
        'Set a daily reading & listening nudge time or leave notifications off.',
    optional: true,
  ),
  _StepMeta(
    number: 19,
    category: 'MOTIVATIONS',
    title: 'What brings you back to books?',
    subtitle:
        'Tailors Discover recommendations, Journal prompts, and Wrapped summaries.',
    optional: true,
  ),
  _StepMeta(
    number: 20,
    category: 'AVATAR',
    title: 'Choose your literary character avatar',
    subtitle:
        'Swipe, drag, or filter categories — reused identically in Edit Profile.',
  ),
  _StepMeta(
    number: 21,
    category: 'IDENTITY',
    title: 'Introduce yourself as a reader',
    subtitle:
        'Pre-fills your Booklynn Sign-Up profile so you never enter details twice.',
  ),
  _StepMeta(
    number: 22,
    category: 'REFERRAL',
    title: 'Have an invite or book-club code?',
    subtitle: 'Optional — enter it below or skip ahead.',
    optional: true,
  ),
  _StepMeta(
    number: 23,
    category: 'SOCIAL DISCOVERY',
    title: 'Connect with fellow readers',
    subtitle:
        'Control whether your public shelf & profile appear in club discovery.',
  ),
  _StepMeta(
    number: 24,
    category: 'FINAL LAUNCH',
    title: 'Ready to save your sanctuary',
    subtitle:
        'Your avatar, goal, nameplate, and preferences will carry directly into Sign Up.',
  ),
];

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({
    super.key,
    this.redirectTo,
  });

  final String? redirectTo;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  OnboardingDraft _draft = const OnboardingDraft();
  bool _loadedDraft = false;

  late final TextEditingController _annualGoalController =
      TextEditingController(text: '24');
  late final TextEditingController _nameplateController =
      TextEditingController();
  late final TextEditingController _firstBookTitleController =
      TextEditingController();
  late final TextEditingController _firstBookAuthorController =
      TextEditingController();
  late final TextEditingController _displayNameController =
      TextEditingController();
  late final TextEditingController _handleController = TextEditingController();
  late final TextEditingController _bioController = TextEditingController();
  late final TextEditingController _referralController =
      TextEditingController();

  @override
  void initState() {
    super.initState();
    _restoreDraft();
  }

  Future<void> _restoreDraft() async {
    final saved = await OnboardingPreferences.loadDraft();
    if (!mounted) return;
    if (saved != null) {
      setState(() {
        _draft = saved;
        _annualGoalController.text = '${saved.annualGoal}';
        _nameplateController.text = saved.nameplateText;
        _firstBookTitleController.text = saved.firstBookTitle;
        _firstBookAuthorController.text = saved.firstBookAuthor;
        _displayNameController.text = saved.displayName;
        _handleController.text = saved.handle;
        _bioController.text = saved.bio;
        _referralController.text = saved.referralCode;
        _loadedDraft = true;
      });
    } else {
      setState(() => _loadedDraft = true);
    }
  }

  @override
  void dispose() {
    _annualGoalController.dispose();
    _nameplateController.dispose();
    _firstBookTitleController.dispose();
    _firstBookAuthorController.dispose();
    _displayNameController.dispose();
    _handleController.dispose();
    _bioController.dispose();
    _referralController.dispose();
    super.dispose();
  }

  void _updateDraft(OnboardingDraft next) {
    setState(() => _draft = next);
    OnboardingPreferences.saveDraft(next);
  }

  Future<void> _goToStep(int targetIndex) async {
    final clamped = targetIndex.clamp(0, _onboardingSteps.length - 1);
    _updateDraft(_draft.copyWith(stepIndex: clamped));
  }

  String _routeWithRedirect(String path) {
    final redirect = widget.redirectTo;
    if (redirect == null || redirect.isEmpty) return path;
    return Uri(
      path: path,
      queryParameters: {'redirect': redirect},
    ).toString();
  }

  Future<void> _completeAndNavigate(String path) async {
    await OnboardingPreferences.saveDraft(_draft);
    await OnboardingPreferences.markCompleted();
    if (!mounted) return;
    context.go(_routeWithRedirect(path));
  }

  @override
  Widget build(BuildContext context) {
    final palette = BooklynnPalette.of(context);
    final step = _onboardingSteps[_draft.stepIndex];
    final isFirst = _draft.stepIndex == 0;
    final isLast = _draft.stepIndex == _onboardingSteps.length - 1;
    final size = MediaQuery.sizeOf(context);
    final isWide = size.width >= 680;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final showShelfPreview = !keyboard &&
        size.height >= 660 &&
        (_draft.stepIndex == 0 ||
            (_draft.stepIndex >= 2 && _draft.stepIndex <= 15) ||
            isLast);

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: palette.backgroundGradient),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints:
                  BoxConstraints(maxWidth: isWide ? 620 : double.infinity),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: BooklynnSpacing.md,
                  vertical: BooklynnSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Top bar: Back + Step indicator pill + Skip
                    Row(
                      children: [
                        IconButton.filledTonal(
                          tooltip:
                              isFirst ? 'Back to Landing' : 'Previous step',
                          onPressed: () {
                            if (isFirst) {
                              context.go(_routeWithRedirect('/landing'));
                            } else {
                              _goToStep(_draft.stepIndex - 1);
                            }
                          },
                          style: IconButton.styleFrom(
                            backgroundColor:
                                palette.surface.withValues(alpha: 0.92),
                            foregroundColor: palette.ink,
                          ),
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'STEP ${step.number} OF 24 · ${step.category}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BooklynnTypography.label(
                                  context,
                                  size: 11.5,
                                  color: palette.accent,
                                ),
                              ),
                              const SizedBox(height: 4),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(99),
                                child: LinearProgressIndicator(
                                  value: (step.number) / 24,
                                  minHeight: 6,
                                  backgroundColor: palette.accentSoft
                                      .withValues(alpha: 0.55),
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    palette.accent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () => _completeAndNavigate('/signup'),
                          style: TextButton.styleFrom(
                            backgroundColor:
                                palette.surface.withValues(alpha: 0.88),
                            foregroundColor: palette.ink,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            shape: const StadiumBorder(),
                          ),
                          child: Text(
                            'Skip',
                            style: BooklynnTypography.label(
                              context,
                              size: 13,
                              color: palette.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: BooklynnSpacing.sm),

                    if (showShelfPreview) ...[
                      _MiniShelf25DPreview(draft: _draft, palette: palette),
                      const SizedBox(height: BooklynnSpacing.sm),
                    ],

                    // Main step card
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(BooklynnSpacing.lg),
                        decoration: BoxDecoration(
                          color: palette.surface.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(
                            BooklynnSpacing.radiusSheet,
                          ),
                          border: Border.all(color: palette.border),
                          boxShadow: [
                            BoxShadow(
                              color: palette.shadow,
                              blurRadius: 24,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              step.title,
                              style: BooklynnTypography.display(
                                context,
                                size: 22,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              step.subtitle,
                              style: BooklynnTypography.body(
                                context,
                                size: 13.5,
                              ),
                            ),
                            const SizedBox(height: BooklynnSpacing.md),
                            Expanded(
                              child: Material(
                                type: MaterialType.transparency,
                                child: !_loadedDraft
                                    ? const Center(
                                        child: CircularProgressIndicator(),
                                      )
                                    : SingleChildScrollView(
                                        child: _buildStepBody(
                                          context,
                                          step.number,
                                          palette,
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(height: BooklynnSpacing.md),
                            if (keyboard)
                              TextButton(
                                  onPressed: () =>
                                      FocusScope.of(context).unfocus(),
                                  child: const Text("Done"))
                            else if (!isLast)
                              Row(
                                children: [
                                  if (!isFirst && size.width >= 420) ...[
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: () =>
                                            _goToStep(_draft.stepIndex - 1),
                                        style: OutlinedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 4),
                                          minimumSize:
                                              const Size.fromHeight(48),
                                          side:
                                              BorderSide(color: palette.border),
                                        ),
                                        child: Text(
                                          'Previous',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: BooklynnTypography.label(
                                            context,
                                            size: 14,
                                            color: palette.ink,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: BooklynnSpacing.sm),
                                  ],
                                  if (step.optional) ...[
                                    TextButton(
                                      onPressed: () =>
                                          _goToStep(_draft.stepIndex + 1),
                                      child: Text(
                                        'Skip step',
                                        style: BooklynnTypography.label(
                                          context,
                                          size: 13.5,
                                          color: palette.inkMuted,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  Expanded(
                                    flex: 2,
                                    child: FilledButton(
                                      onPressed: () =>
                                          _goToStep(_draft.stepIndex + 1),
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size.fromHeight(48),
                                      ),
                                      child: Text(
                                        isFirst
                                            ? 'Begin Sanctuary Setup'
                                            : 'Continue',
                                        style: BooklynnTypography.label(
                                          context,
                                          size: 15,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            else
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  FilledButton(
                                    onPressed: () =>
                                        _completeAndNavigate('/signup'),
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size.fromHeight(50),
                                    ),
                                    child: Text(
                                      'Create Account',
                                      style: BooklynnTypography.label(
                                        context,
                                        size: 15.5,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: BooklynnSpacing.xs),
                                  OutlinedButton(
                                    onPressed: () =>
                                        _completeAndNavigate('/login'),
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size.fromHeight(46),
                                      side: BorderSide(color: palette.border),
                                    ),
                                    child: Text(
                                      'I already have an account · Log In',
                                      style: BooklynnTypography.label(
                                        context,
                                        size: 14,
                                        color: palette.ink,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepBody(
    BuildContext context,
    int stepNumber,
    BooklynnPalette palette,
  ) {
    switch (stepNumber) {
      case 1:
        return Column(
          children: [
            _FeatureTile(
              palette: palette,
              icon: Icons.shelves,
              title: 'Physical 2D/2.5D Bookshelves',
              subtitle:
                  'Real spine textures, covers, decorations & 3D 360° book viewing.',
            ),
            const SizedBox(height: 10),
            _FeatureTile(
              palette: palette,
              icon: Icons.sync_rounded,
              title: '5-Mode Synced Reading',
              subtitle:
                  'PDF, EPUB, Audiobooks, TTS, and AI Multi-Voice stay aligned automatically.',
            ),
            const SizedBox(height: 10),
            _FeatureTile(
              palette: palette,
              icon: Icons.auto_stories_rounded,
              title: 'Journal, Voice Notes & Goals',
              subtitle:
                  'Rich literary avatar, scrapbook journals, and honest reading streaks.',
            ),
          ],
        );
      case 2:
        return _SingleChoiceColumn(
          palette: palette,
          options: const [
            ('read', 'Visual Reader', 'PDFs, EPUBs, annotations & highlights'),
            (
              'listen',
              'Audio Listener',
              'Audiobooks, Standard TTS & AI Multi-Voice'
            ),
            (
              'both',
              'Read & Listen (Synced)',
              'Switch formats & live read-along effortlessly'
            ),
          ],
          selected: _draft.medium,
          onSelect: (val) => _updateDraft(_draft.copyWith(medium: val)),
        );
      case 3:
        final presets = [12, 24, 50, 100];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: presets.map((n) {
                final selected = _draft.annualGoal == n;
                return ChoiceChip(
                  label: Text('$n books'),
                  selected: selected,
                  onSelected: (_) {
                    _annualGoalController.text = '$n';
                    _updateDraft(_draft.copyWith(annualGoal: n));
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            Text(
              '${_draft.annualGoal} books per year',
              style: BooklynnTypography.display(context, size: 20),
            ),
            Slider(
              value: _draft.annualGoal.toDouble().clamp(0, 366),
              min: 0,
              max: 366,
              divisions: 366,
              label: '${_draft.annualGoal}',
              onChanged: (v) {
                final val = v.round();
                _annualGoalController.text = '$val';
                _updateDraft(_draft.copyWith(annualGoal: val));
              },
            ),
            TextField(
              controller: _annualGoalController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Or type custom yearly target (0–366)',
                border: OutlineInputBorder(),
              ),
              onChanged: (raw) {
                final parsed = int.tryParse(raw.trim());
                if (parsed != null) {
                  _updateDraft(
                    _draft.copyWith(annualGoal: parsed.clamp(0, 366)),
                  );
                }
              },
            ),
          ],
        );
      case 4:
        final perMonth = (_draft.annualGoal / 12.0).toStringAsFixed(1);
        final perWeek = (_draft.annualGoal / 52.0).toStringAsFixed(1);
        final goal = _draft.annualGoal;
        return Column(
          children: [
            _FeatureTile(
              palette: palette,
              icon: Icons.calendar_month_rounded,
              title: '${goal * 10} books in ten years',
              subtitle:
                  'About ${(goal * 10 * 4.9 / 100).toStringAsFixed(1)} metres of shelf space at 4.9 cm per book.',
            ),
            const SizedBox(height: 10),
            _FeatureTile(
              palette: palette,
              icon: Icons.view_week_rounded,
              title: '$perWeek books / week',
              subtitle: '$perMonth books per month.',
            ),
            const SizedBox(height: 10),
            _FeatureTile(
              palette: palette,
              icon: Icons.timer_outlined,
              title: goal > 0
                  ? '${(365 / goal).toStringAsFixed(1)} days per book'
                  : 'Read at your own pace',
              subtitle: goal > 0
                  ? 'Based on a 365-day year.'
                  : 'You can set a goal later.',
            ),
          ],
        );
      case 5:
        return _SingleChoiceWrap(
          options: const [
            'Sunlit Study',
            'Rainy Conservatory',
            'Midnight Library',
            'Attic Loft',
            'Greenhouse',
            'Mountain Cabin',
          ],
          selected: _draft.environment,
          onSelect: (v) => _updateDraft(_draft.copyWith(environment: v)),
        );
      case 6:
        return _SingleChoiceWrap(
          options: const ['Autumn', 'Winter', 'Spring', 'Summer'],
          selected: _draft.season,
          onSelect: (v) => _updateDraft(_draft.copyWith(season: v)),
        );
      case 7:
        return _SingleChoiceWrap(
          options: const [
            'Tuxedo Cat',
            'Golden Retriever',
            'Barn Owl',
            'Fox Kit',
            'Reading Alone',
          ],
          selected: _draft.companion,
          onSelect: (v) => _updateDraft(_draft.copyWith(companion: v)),
        );
      case 8:
        return _SingleChoiceWrap(
          options: const [
            'Lavender Plaster',
            'Warm Cream',
            'Forest Panel',
            'Stone Brick',
            'Midnight Slate',
          ],
          selected: _draft.wallAppearance,
          onSelect: (v) => _updateDraft(_draft.copyWith(wallAppearance: v)),
        );
      case 9:
        return _SingleChoiceWrap(
          options: const ['Walnut', 'Mahogany', 'Oak'],
          selected: _draft.timber,
          onSelect: (v) => _updateDraft(_draft.copyWith(timber: v)),
        );
      case 10:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SingleChoiceWrap(
              options: const ['Warm', 'Neutral', 'Cool'],
              selected: _draft.lightingMode,
              onSelect: (v) => _updateDraft(_draft.copyWith(lightingMode: v)),
            ),
            const SizedBox(height: 14),
            Text(
              'Lamp brightness: ${(_draft.lampBrightness * 100).round()}%',
              style: BooklynnTypography.label(context,
                  size: 13.5, color: palette.ink),
            ),
            Slider(
              value: _draft.lampBrightness,
              min: 0.1,
              max: 1.0,
              divisions: 18,
              onChanged: (v) =>
                  _updateDraft(_draft.copyWith(lampBrightness: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Warm under-shelf LED strips'),
              value: _draft.shelfLighting,
              onChanged: (v) => _updateDraft(_draft.copyWith(shelfLighting: v)),
            ),
          ],
        );
      case 11:
        const items = [
          'Brass Owl',
          'Pillar Candle',
          'Marble Bust',
          'Library Cat',
          'Brass Globe',
          'Pressed Bookends',
        ];
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: items.map((item) {
            final selected = _draft.decorations.contains(item);
            return FilterChip(
              label: Text(item),
              selected: selected,
              onSelected: (on) {
                final next = List<String>.from(_draft.decorations);
                if (on) {
                  if (!next.contains(item)) next.add(item);
                } else {
                  next.remove(item);
                }
                _updateDraft(_draft.copyWith(decorations: next));
              },
            );
          }).toList(),
        );
      case 12:
        return _SingleChoiceWrap(
          options: const [
            'Monstera',
            'Trailing Ivy',
            'Boston Fern',
            'Dried Lavender',
            'None',
          ],
          selected: _draft.plant,
          onSelect: (v) => _updateDraft(_draft.copyWith(plant: v)),
        );
      case 13:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nameplateController,
              decoration: const InputDecoration(
                labelText: 'Nameplate inscription',
                hintText: 'e.g. Anisha’s Archive',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => _updateDraft(_draft.copyWith(nameplateText: v)),
            ),
            const SizedBox(height: 12),
            _SingleChoiceWrap(
              options: const ['Antique Brass', 'Engraved Timber'],
              selected: _draft.nameplateStyle,
              onSelect: (v) => _updateDraft(_draft.copyWith(nameplateStyle: v)),
            ),
          ],
        );
      case 14:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _FeatureTile(
              palette: palette,
              icon: Icons.check_circle_outline_rounded,
              title: '${_draft.timber} Shelf · ${_draft.environment}',
              subtitle:
                  '${_draft.lightingMode} light (${(_draft.lampBrightness * 100).round()}%) · ${_draft.plant} · ${_draft.decorations.length} decor pieces',
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _goToStep(4),
              icon: const Icon(Icons.tune_rounded),
              label: const Text('Adjust Sanctuary Aesthetics'),
            ),
          ],
        );
      case 15:
        return Column(
          children: [
            TextField(
              controller: _firstBookTitleController,
              decoration: const InputDecoration(
                labelText: 'Book Title',
                hintText: 'Optional first book on your shelf',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) =>
                  _updateDraft(_draft.copyWith(firstBookTitle: v)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _firstBookAuthorController,
              decoration: const InputDecoration(
                labelText: 'Author',
                hintText: 'Author name',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) =>
                  _updateDraft(_draft.copyWith(firstBookAuthor: v)),
            ),
          ],
        );
      case 16:
        return _SingleChoiceWrap(
          options: const [
            'Currently Reading',
            'Want to Read',
            'Completed',
            'Paused'
          ],
          selected: _draft.firstBookStatus,
          onSelect: (v) => _updateDraft(_draft.copyWith(firstBookStatus: v)),
        );
      case 17:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(
                  tooltip: 'One day fewer',
                  onPressed: _draft.weeklyGoalDays > 1
                      ? () => _updateDraft(_draft.copyWith(
                          weeklyGoalDays: _draft.weeklyGoalDays - 1))
                      : null,
                  icon: const Icon(Icons.remove)),
              Flexible(
                  child: Text('Read on ${_draft.weeklyGoalDays} of 7 days',
                      textAlign: TextAlign.center)),
              IconButton(
                  tooltip: 'One day more',
                  onPressed: _draft.weeklyGoalDays < 7
                      ? () => _updateDraft(_draft.copyWith(
                          weeklyGoalDays: _draft.weeklyGoalDays + 1))
                      : null,
                  icon: const Icon(Icons.add)),
            ]),
            Wrap(
              alignment: WrapAlignment.center,
              children: List.generate(7, (idx) {
                final d = idx + 1;
                return ChoiceChip(
                  label: Text('$d'),
                  selected: _draft.weeklyGoalDays == d,
                  onSelected: (_) =>
                      _updateDraft(_draft.copyWith(weeklyGoalDays: d)),
                );
              }),
            ),
            const SizedBox(height: 12),
            Text(
              'You get ${7 - _draft.weeklyGoalDays} built-in rest day${(7 - _draft.weeklyGoalDays) == 1 ? '' : 's'} per week.',
              style: BooklynnTypography.body(context, size: 13),
            ),
          ],
        );
      case 18:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Enable daily reading reminder'),
              value: _draft.remindersEnabled,
              onChanged: (v) =>
                  _updateDraft(_draft.copyWith(remindersEnabled: v)),
            ),
            if (_draft.remindersEnabled) ...[
              const SizedBox(height: 8),
              _SingleChoiceWrap(
                options: const ['08:00', '13:00', '20:00', '21:30'],
                selected: _draft.reminderTime,
                onSelect: (v) => _updateDraft(_draft.copyWith(reminderTime: v)),
              ),
            ],
          ],
        );
      case 19:
        const motives = [
          'Cozy Escape',
          'Track Progress',
          'Build Daily Habit',
          'Annotate & Journal',
          'Series Completion',
          'Audiobook Listening',
        ];
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: motives.map((m) {
            final selected = _draft.motivations.contains(m);
            return FilterChip(
              label: Text(m),
              selected: selected,
              onSelected: (on) {
                final next = List<String>.from(_draft.motivations);
                if (on) {
                  if (!next.contains(m)) next.add(m);
                } else {
                  next.remove(m);
                }
                _updateDraft(_draft.copyWith(motivations: next));
              },
            );
          }).toList(),
        );
      case 20:
        return HtmlAvatarSelectorWidget(
          initialAvatarId: _draft.avatarId,
          initialAuraId: _draft.auraId,
          confirmLabel: 'Use This Avatar & Continue',
          onConfirm: (avatar, aura, customBytes) {
            _updateDraft(
              _draft.copyWith(
                avatarId: avatar.id,
                auraId: aura.id,
              ),
            );
            _goToStep(20); // advances to Step 21 (0-based index 20)
          },
        );
      case 21:
        return Column(
          children: [
            TextField(
              controller: _displayNameController,
              decoration: const InputDecoration(
                labelText: 'Reader Name',
                hintText: 'How your sanctuary greets you',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => _updateDraft(_draft.copyWith(displayName: v)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _handleController,
              decoration: const InputDecoration(
                labelText: 'Username / Handle',
                hintText: 'e.g. anisha_reads',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => _updateDraft(_draft.copyWith(handle: v)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _bioController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Reader Bio',
                hintText: 'Favorite tropes, current obsession, etc.',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => _updateDraft(_draft.copyWith(bio: v)),
            ),
          ],
        );
      case 22:
        return TextField(
          controller: _referralController,
          decoration: const InputDecoration(
            labelText: 'Referral or Club Code (Optional)',
            hintText: 'BOOKLYNN-2026',
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => _updateDraft(_draft.copyWith(referralCode: v)),
        );
      case 23:
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Enable Booklynn Social Discovery'),
          subtitle: const Text(
            'Let friends discover your public profile and shared reading shelves.',
          ),
          value: _draft.socialDiscovery,
          onChanged: (v) => _updateDraft(_draft.copyWith(socialDiscovery: v)),
        );
      case 24:
      default:
        final chosenAvatar = booklynnHtmlAvatars.firstWhere(
          (a) => a.id == _draft.avatarId,
          orElse: () => booklynnHtmlAvatars.first,
        );
        return Column(
          children: [
            _FeatureTile(
              palette: palette,
              icon: Icons.face_retouching_natural_rounded,
              title: 'Avatar: ${chosenAvatar.name}',
              subtitle: _draft.displayName.isNotEmpty
                  ? '${_draft.displayName} (@${_draft.handle.isNotEmpty ? _draft.handle : 'reader'})'
                  : 'Ready to link with your Sign-Up account',
            ),
            const SizedBox(height: 10),
            _FeatureTile(
              palette: palette,
              icon: Icons.flag_rounded,
              title:
                  'Goals: ${_draft.annualGoal} books/yr · ${_draft.weeklyGoalDays} days/wk',
              subtitle: _draft.firstBookTitle.isNotEmpty
                  ? 'First book: ${_draft.firstBookTitle} (${_draft.firstBookStatus})'
                  : '${_draft.timber} sanctuary · ${_draft.environment}',
            ),
          ],
        );
    }
  }
}

class _MiniShelf25DPreview extends StatelessWidget {
  final OnboardingDraft draft;
  final BooklynnPalette palette;

  const _MiniShelf25DPreview({
    required this.draft,
    required this.palette,
  });

  static const _decorImages = {
    0: 'monstera_pot',
    1: 'fern_pot',
    3: 'lavender_vase',
    6: 'taper_candle',
    7: 'lavender_jar_candle',
    12: 'lavender_globe',
    24: 'moon_black_cat',
    25: 'lavender_owl',
    28: 'classical_bust'
  };

  Color get _timberColor {
    switch (draft.timber) {
      case 'Mahogany':
        return const Color(0xFF6B3A2E);
      case 'Oak':
        return const Color(0xFFC19A6B);
      case 'Walnut':
      default:
        return const Color(0xFF53392D);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wall = const {
          'Warm Cream': Color(0xffffedcd),
          'Forest Panel': Color(0xff648077),
          'Stone Brick': Color(0xffaea4b2),
          'Midnight Slate': Color(0xff353054)
        }[draft.wallAppearance] ??
        palette.accentSoft;
    final ornaments = <int>[
      for (final label in draft.decorations)
        if (label != 'Pressed Bookends')
          const {
                'Brass Owl': 25,
                'Pillar Candle': 7,
                'Marble Bust': 28,
                'Library Cat': 24,
                'Brass Globe': 12
              }[label] ??
              6,
      if (draft.plant != 'None')
        const {
              'Boston Fern': 1,
              'Dried Lavender': 3,
              'Trailing Ivy': 1
            }[draft.plant] ??
            0,
    ];
    final tint = draft.lightingMode == 'Warm'
        ? const Color(0xFFFFD89B)
        : draft.lightingMode == 'Cool'
            ? const Color(0xFFC5DBFF)
            : Colors.white;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: 0.90),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  draft.nameplateText.trim().isEmpty
                      ? '${draft.environment} · ${draft.timber}'
                      : draft.nameplateText.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BooklynnTypography.label(
                    context,
                    size: 12,
                    color: palette.ink,
                  ),
                ),
              ),
              Icon(
                Icons.light_mode_rounded,
                size: 15,
                color: palette.accent.withValues(alpha: draft.lampBrightness),
              ),
              const SizedBox(width: 4),
              Text(
                '${draft.season} · ${draft.plant}',
                style: BooklynnTypography.body(context, size: 11),
              ),
            ],
          ),
          const SizedBox(height: 6),
          AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 280),
            height: 64,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color.lerp(wall, tint,
                        draft.shelfLighting ? draft.lampBrightness * .65 : 0)!,
                    wall,
                    Color.lerp(wall, Colors.black, .28)!,
                  ]),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                  child: Align(
                      alignment: Alignment.bottomLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.bottomLeft,
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (draft.decorations
                                  .contains('Pressed Bookends'))
                                _spineRect(_timberColor, 7, 34),
                              for (var i = 0;
                                  i <
                                      (draft.annualGoal / 2)
                                          .ceil()
                                          .clamp(1, 26);
                                  i++)
                                _spineRect(
                                    const [
                                      Color(0xFF6C5CE7),
                                      Color(0xFFFF9E7D),
                                      Color(0xFFFDCB6E),
                                      Color(0xFF7E9377)
                                    ][i % 4],
                                    8.0 + i % 5,
                                    38.0 + (i * 7) % 20),
                              if (draft.decorations
                                  .contains('Pressed Bookends'))
                                _spineRect(_timberColor, 7, 34),
                            ]),
                      ))),
              for (final id in ornaments)
                Image.asset('assets/images/decor/${_decorImages[id]}.png',
                    key: ValueKey(id),
                    width: 31,
                    height: 42,
                    alignment: Alignment.bottomCenter),
            ]),
          ),
          Container(
            height: 6,
            decoration: BoxDecoration(
              color: _timberColor,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ],
      ),
    );
  }

  Widget _spineRect(Color color, double w, double h) {
    return Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
      ),
    );
  }
}

class _FeatureTile extends StatelessWidget {
  final BooklynnPalette palette;
  final IconData icon;
  final String title;
  final String subtitle;

  const _FeatureTile({
    required this.palette,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.accentSoft.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Icon(icon, color: palette.accent, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: BooklynnTypography.label(
                    context,
                    size: 13.5,
                    color: palette.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: BooklynnTypography.body(context, size: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SingleChoiceColumn extends StatelessWidget {
  final BooklynnPalette palette;
  final List<(String, String, String)> options;
  final String selected;
  final ValueChanged<String> onSelect;

  const _SingleChoiceColumn({
    required this.palette,
    required this.options,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: options.map((opt) {
        final active = opt.$1 == selected;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => onSelect(opt.$1),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: active
                    ? palette.accent.withValues(alpha: 0.14)
                    : palette.accentSoft.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: active ? palette.accent : palette.border,
                  width: active ? 1.8 : 1.0,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          opt.$2,
                          style: BooklynnTypography.label(
                            context,
                            size: 14,
                            color: palette.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          opt.$3,
                          style: BooklynnTypography.body(context, size: 12),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    active
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    color: active ? palette.accent : palette.inkMuted,
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _SingleChoiceWrap extends StatelessWidget {
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelect;

  const _SingleChoiceWrap({
    required this.options,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((opt) {
        return ChoiceChip(
          label: Text(opt),
          selected: opt == selected,
          onSelected: (_) => onSelect(opt),
        );
      }).toList(),
    );
  }
}
