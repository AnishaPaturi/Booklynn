import 'package:flutter/material.dart';

import 'onboarding_preferences.dart';

class BookLite {
  final String id;
  final String title;
  final String author;
  final int pages;
  final Color color;

  const BookLite({
    required this.id,
    required this.title,
    required this.author,
    this.pages = 340,
    required this.color,
  });
}

/// Curated 9 popular starter titles for quick selection during onboarding.
const List<BookLite> onboardingPopularBooks = [
  BookLite(
    id: 'acotar',
    title: 'A Court of Thorns and Roses',
    author: 'Sarah J. Maas',
    pages: 419,
    color: Color(0xFF9C2C3B),
  ),
  BookLite(
    id: 'fourth-wing',
    title: 'Fourth Wing',
    author: 'Rebecca Yarros',
    pages: 517,
    color: Color(0xFFC59B27),
  ),
  BookLite(
    id: 'secret-history',
    title: 'The Secret History',
    author: 'Donna Tartt',
    pages: 559,
    color: Color(0xFF3E3556),
  ),
  BookLite(
    id: 'piranesi',
    title: 'Piranesi',
    author: 'Susanna Clarke',
    pages: 272,
    color: Color(0xFF5D768E),
  ),
  BookLite(
    id: 'night-circus',
    title: 'The Night Circus',
    author: 'Erin Morgenstern',
    pages: 387,
    color: Color(0xFF282036),
  ),
  BookLite(
    id: 'babel',
    title: 'Babel',
    author: 'R. F. Kuang',
    pages: 544,
    color: Color(0xFF5A438A),
  ),
  BookLite(
    id: 'circe',
    title: 'Circe',
    author: 'Madeline Miller',
    pages: 393,
    color: Color(0xFFB37939),
  ),
  BookLite(
    id: 'dune',
    title: 'Dune',
    author: 'Frank Herbert',
    pages: 658,
    color: Color(0xFF7B4F2B),
  ),
  BookLite(
    id: 'pride-prejudice',
    title: 'Pride and Prejudice',
    author: 'Jane Austen',
    pages: 279,
    color: Color(0xFF6B8A72),
  ),
];

/// Reactive persistent onboarding state holding all 14 steps.
class OnboardingState extends ChangeNotifier {
  static const int totalSteps = 14;

  OnboardingDraft _draft;
  bool _loaded = false;

  OnboardingState({OnboardingDraft? initialDraft})
      : _draft = initialDraft ?? const OnboardingDraft();

  OnboardingDraft get draft => _draft;
  bool get isLoaded => _loaded;

  int get step => _draft.stepIndex.clamp(0, totalSteps - 1);
  double get progress =>
      totalSteps <= 1 ? 1.0 : step / (totalSteps - 1);

  int get booksPerYear => _draft.annualGoal.clamp(1, 366);
  String get wall => _draft.wallAppearance;
  String get boards => _draft.timber;
  String get light => _draft.lightingMode;
  String get readingSpot => _draft.environment;
  List<String> get decor => _draft.decorations;
  String? get plant => _draft.plant.isEmpty ? null : _draft.plant;

  BookLite? get firstBook {
    if (_draft.firstBookTitle.trim().isEmpty) return null;
    return BookLite(
      id: _draft.firstBookId.isNotEmpty
          ? _draft.firstBookId
          : 'custom-${_draft.firstBookTitle.hashCode}',
      title: _draft.firstBookTitle,
      author: _draft.firstBookAuthor,
      color: _draft.firstBookColorValue != null
          ? Color(_draft.firstBookColorValue!)
          : const Color(0xFF6C5CE7),
    );
  }

  bool get firstBookAdded => _draft.firstBookAdded;
  String get status => _draft.firstBookStatus;
  DateTime? get finishedOn => _draft.finishedOn;
  int get weeklyDays => _draft.weeklyGoalDays;
  bool get weeklyGoalEnabled => _draft.weeklyGoalEnabled;
  String get reminderPeriod => _draft.reminderPeriod;
  String get reminderTime => _draft.reminderTime;
  bool get remindersEnabled => _draft.remindersEnabled;
  int get importedBookCount => _draft.importedBookCount;
  String get character => _draft.avatarId;
  String get auraId => _draft.auraId;
  String get name => _draft.displayName;
  String get handle => _draft.handle;

  Future<void> restore() async {
    final saved = await OnboardingPreferences.loadDraft();
    if (saved != null) {
      _draft = saved;
    }
    _loaded = true;
    notifyListeners();
  }

  void update(OnboardingDraft Function(OnboardingDraft current) transform) {
    _draft = transform(_draft);
    notifyListeners();
    OnboardingPreferences.saveDraft(_draft);
  }

  void goToStep(int index) {
    final clamped = index.clamp(0, totalSteps - 1);
    if (clamped == _draft.stepIndex) return;
    update((d) => d.copyWith(stepIndex: clamped));
  }

  void next() => goToStep(step + 1);
  void back() => goToStep(step - 1);

  Future<void> complete() async {
    await OnboardingPreferences.saveDraft(_draft);
    await OnboardingPreferences.markCompleted();
  }
}
