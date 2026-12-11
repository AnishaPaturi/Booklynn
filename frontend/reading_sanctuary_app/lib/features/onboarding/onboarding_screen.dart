import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../core/account_preferences.dart';
import '../../core/widgets/clay_components.dart';
import '../../shared/models/book.dart';
import '../../shared/services/providers.dart';
import '../analytics/application/analytics_providers.dart';
import '../analytics/data/models/reading_goal.dart';
import '../audiobook/presentation/providers/audiobook_providers.dart';
import '../audiobook/services/audiobook_artwork_service.dart';
import '../authentication/presentation/providers/auth_provider.dart';
import '../authentication/presentation/screens/signup_screen.dart';
import '../bookshelf/presentation/providers/bookshelf_provider.dart';
import '../notifications/notification_service.dart';
import 'reading_nook.dart';

enum _Step {
  welcome,
  library,
  name,
  yearlyGoal,
  room,
  shelf,
  decorations,
  firstBook,
  weeklyGoal,
  reminders,
  character,
  account,
}

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.redirectTo});

  final String? redirectTo;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _name = TextEditingController();
  final _title = TextEditingController();
  final _author = TextEditingController();
  final _query = TextEditingController();
  List<OnlineCoverResult> _results = const [];
  bool _lookupRunning = false;
  bool _lookupAttempted = false;
  String? _coverUrl;
  _Step _step = _Step.welcome;
  bool _import = false;
  bool _cool = false;
  bool _reminder = false;
  TimeOfDay _time = const TimeOfDay(hour: 20, minute: 0);
  ReadingStatus _status = ReadingStatus.wantToRead;
  DateTime? _finishedOn;
  int _yearly = 24, _weekly = 4;
  int _room = 0, _wall = 0, _board = 0, _light = 1, _ornament = 0, _plant = 0;
  int _companion = 0, _character = 0;
  bool _saving = false, _bookCreated = false, _bookLinked = false;
  bool _goalCreated = false;
  String? _shelfId, _saveError;

  bool get _nativeReminder =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void dispose() {
    _name.dispose();
    _title.dispose();
    _author.dispose();
    _query.dispose();
    super.dispose();
  }

  void _move(int offset) {
    FocusScope.of(context).unfocus();
    setState(() => _step = _Step.values[_step.index + offset]);
  }

  void _signIn() {
    final target = widget.redirectTo;
    context.go(Uri(
            path: '/login',
            queryParameters: target == null ? null : {'redirect': target})
        .toString());
  }

  String _hex(Color color) =>
      '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';

  Future<void> _save() async {
    final account = ref.read(authNotifierProvider).user;
    if (_saving || account == null) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });

    final shelves = ref.read(bookshelfListNotifierProvider.notifier);
    final books = ref.read(bookRepositoryProvider);
    final goals = ref.read(analyticsRepositoryProvider);
    final owner = account.id;
    bool isCurrent() =>
        mounted && ref.read(authNotifierProvider).user?.id == owner;

    try {
      final name = _name.text.trim();
      if (_shelfId == null) {
        final shelf = await shelves.createShelf(
          name: name.isEmpty ? 'My reading nook' : '$name’s reading nook',
          themeColor: _hex(shelfWalls[_wall]),
          accentColor: _hex(shelfBoards[_board]),
        );
        if (!isCurrent()) return;
        _shelfId = shelf.id;
      }

      final prefs = await AccountPreferences.forAccount(owner);
      final stamp = DateTime.now();
      if (prefs.getString('booklynn.nook.$_shelfId') == null) {
        await prefs.setString(
            'booklynn.nook.$_shelfId',
            jsonEncode({
              'name': name,
              'room': _room,
              'wall': _wall,
              'board': _board,
              'light': _light,
              'ornament': _ornament,
              'plant': _plant,
              'companion': _companion,
              'cool': _cool,
              'character': _character,
              'weekly': _weekly,
              'startedAt': DateUtils.dateOnly(stamp).toIso8601String(),
            }));
      }
      if (!isCurrent()) return;
      if (_title.text.trim().isNotEmpty && !_bookLinked) {
        final title = _title.text.trim();
        final enteredAuthor = _author.text.trim();
        final author = enteredAuthor.isEmpty ? 'Unknown Author' : enteredAuthor;
        Book? match(List<Book> candidates) => candidates
            .where((book) =>
                book.title.toLowerCase() == title.toLowerCase() &&
                book.author.toLowerCase() == author.toLowerCase())
            .firstOrNull;
        var first = match(await books.getBooks());
        if (!isCurrent()) return;
        if (first == null && !_bookCreated) {
          await books.addBook(Book(
            id: stamp.microsecondsSinceEpoch.toString(),
            title: title,
            author: author,
            genre: '',
            description: '',
            status: _status,
            progress: _status == ReadingStatus.completed ? 1 : 0,
            pages: 0,
            formats: const [BookFormat.ebook],
            addedAt: stamp,
            coverColors: const [],
            coverImageUrl: _coverUrl,
            completionDate: _status == ReadingStatus.completed
                ? _finishedOn ?? stamp
                : null,
          ));
          _bookCreated = true;
          first = match(await books.getBooks());
          if (!isCurrent()) return;
        }
        if (first == null) {
          throw StateError('The first book could not be found.');
        }
        await shelves.addBookToShelf(_shelfId!, first.id);
        _bookLinked = true;
        if (!isCurrent()) return;
        ref.invalidate(booksProvider);
      }

      if (!_goalCreated) {
        final active = await goals.getGoals();
        if (!isCurrent()) return;
        if (!active.any((goal) =>
            goal.active &&
            goal.goalType == GoalType.BOOKS_COMPLETED &&
            goal.periodType == GoalPeriod.YEARLY &&
            !goal.endDate.isBefore(DateUtils.dateOnly(stamp)))) {
          final date = DateFormat('yyyy-MM-dd');
          await goals.createGoal(ReadingGoalRequest(
            goalType: GoalType.BOOKS_COMPLETED,
            targetValue: _yearly,
            periodType: GoalPeriod.YEARLY,
            startDate: date.format(stamp),
            endDate: date.format(DateTime(stamp.year, 12, 31)),
          ));
        }
        _goalCreated = true;
        if (!isCurrent()) return;
        ref.invalidate(readingGoalsProvider);
      }

      if (_nativeReminder) {
        final notifications =
            ref.read(notificationsControllerProvider.notifier);
        final prefs = ref.read(notificationsControllerProvider).preferences;
        await notifications.updatePreferences(
          prefs.copyWith(
            dailyReadingReminders: _reminder,
            reminderHour: _time.hour,
            reminderMinute: _time.minute,
          ),
          requestPermission: _reminder,
        );
      }
      if (!isCurrent()) return;
      await shelves.loadShelves(forceRefresh: true);
      if (isCurrent()) _openShelf();
    } catch (_) {
      if (isCurrent()) {
        setState(() => _saveError =
            'Booklynn couldn’t save everything yet. Retry to finish your shelf.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _openShelf() {
    context.go(widget.redirectTo ??
        (_import
            ? '/library/discover'
            : _shelfId == null
                ? '/home'
                : '/bookshelf/$_shelfId'));
  }

  ReadingNook _preview({int bookCount = 22, bool featureBook = false}) =>
      ReadingNook(
        name: _name.text.trim(),
        bookCount: bookCount,
        room: _room,
        wall: _wall,
        board: _board,
        light: _light,
        ornament: _ornament,
        plant: _plant,
        companion: _companion,
        cool: _cool,
        featuredTitle: featureBook ? _title.text.trim() : '',
        featuredCoverUrl: featureBook ? _coverUrl : null,
        character: _step.index >= _Step.character.index ? _character : null,
      );

  Future<void> _searchBooks() async {
    final query = _query.text.trim();
    if (_lookupRunning || query.isEmpty) return;
    setState(() {
      _lookupRunning = true;
      _lookupAttempted = false;
      _results = const [];
    });
    final results = await ref
        .read(audiobookArtworkServiceProvider)
        .searchOnlineCovers(title: query);
    if (!mounted) return;
    setState(() {
      _lookupRunning = false;
      _lookupAttempted = true;
      _results = results;
    });
  }

  void _selectBook(OnlineCoverResult book) {
    setState(() {
      _title.text = book.title;
      _author.text = book.author ?? '';
      _coverUrl = book.fullCoverUrl;
      _results = const [];
      _lookupAttempted = false;
    });
  }

  (String, String) get _heading => switch (_step) {
        _Step.welcome => (
            'Make room for your\nnext good read.',
            'Give your books a place of their own.'
          ),
        _Step.library => (
            'Where are your books?',
            'Bring in your own files or start with an empty shelf.'
          ),
        _Step.name => (
            'Put your name on it.',
            'Give your reading nook a name.'
          ),
        _Step.yearlyGoal => (
            'A year in books.',
            'Set a reading target that feels right for you.'
          ),
        _Step.room => (
            'Find your reading spot.',
            'Choose the colours and company for your nook.'
          ),
        _Step.shelf => (
            'Design your shelf.',
            'Try a finish and see it change as you go.'
          ),
        _Step.decorations => (
            'Make it feel lived in.',
            'Add a small treasure and choose a plant to grow as you read.'
          ),
        _Step.firstBook => (
            'Leave room for one book.',
            'Log a title now, or add one when you’re ready.'
          ),
        _Step.weeklyGoal => (
            'Make time to read.',
            'Choose how many days you’d like to read each week.'
          ),
        _Step.reminders => (
            'A gentle reminder.',
            'Choose a time for Booklynn to remind you to read.'
          ),
        _Step.character => (
            'Choose a shelf companion.',
            'Pick a character for your reading nook.'
          ),
        _Step.account => (
            'Keep your reading nook.',
            'Create your account to save your shelf and start reading.'
          ),
      };

  @override
  Widget build(BuildContext context) {
    final (heading, subheading) = _heading;
    final account = ref.watch(authNotifierProvider);
    return Scaffold(
      backgroundColor: ClayColors.background,
      body: DecoratedBox(
        decoration:
            const BoxDecoration(gradient: ClayColors.backgroundGradient),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    child: Row(
                      children: [
                        if (_step != _Step.welcome)
                          IconButton(
                            onPressed: _saving ||
                                    account.isLoading ||
                                    account.isAuthenticated
                                ? null
                                : () => _move(-1),
                            icon: const Icon(Icons.arrow_back_rounded),
                            tooltip: 'Previous step',
                          ),
                        Text('Booklynn',
                            style: GoogleFonts.dmSerifText(
                                color: ClayColors.darkNavy, fontSize: 23)),
                        const Spacer(),
                        if (_step == _Step.welcome)
                          TextButton(
                              onPressed: _signIn, child: const Text('Sign in')),
                      ],
                    ),
                  ),
                  if (_step != _Step.welcome)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: LinearProgressIndicator(
                        value: _step.index / (_Step.values.length - 1),
                        minHeight: 4,
                        borderRadius: BorderRadius.circular(8),
                        semanticsLabel: 'Shelf setup progress',
                      ),
                    ),
                  Expanded(
                    child: ListView(
                      key: ValueKey(_step),
                      padding: const EdgeInsets.fromLTRB(24, 22, 24, 28),
                      children: [
                        if (_step == _Step.welcome) ...[
                          _preview(),
                          const SizedBox(height: 23)
                        ],
                        Text(heading,
                            style: GoogleFonts.dmSerifText(
                              color: ClayColors.darkNavy,
                              fontSize: 38,
                              height: 1.03,
                            )),
                        const SizedBox(height: 9),
                        Text(
                            _step == _Step.reminders && !_nativeReminder
                                ? 'You can manage reading reminders in the Booklynn mobile app.'
                                : subheading,
                            style: Theme.of(context).textTheme.bodyLarge),
                        const SizedBox(height: 23),
                        ..._content(account.isAuthenticated),
                      ],
                    ),
                  ),
                  if (_step != _Step.account && _step != _Step.library)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 4, 24, 18),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: ClayColors.deepPurple,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                          onPressed: () => _move(1),
                          child: Text(switch (_step) {
                            _Step.welcome => 'Set up my shelf',
                            _Step.firstBook => _title.text.trim().isEmpty
                                ? 'Skip for now'
                                : 'Keep this book',
                            _Step.character => 'Finish setup',
                            _ => 'Continue',
                          }),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _content(bool signedIn) => switch (_step) {
        _Step.welcome => [],
        _Step.library => [
            _preview(bookCount: 0),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () {
                _import = true;
                _move(1);
              },
              icon: const Icon(Icons.file_open_outlined),
              label: const Text('Import files after setup'),
            ),
            OutlinedButton(
              onPressed: () {
                _import = false;
                _move(1);
              },
              child: const Text('Start with an empty shelf'),
            ),
          ],
        _Step.name => [
            _field(_name, 'Your first name'),
            const SizedBox(height: 18),
            _preview(),
          ],
        _Step.yearlyGoal => [
            _preview(bookCount: (_yearly / 4).ceil()),
            const SizedBox(height: 16),
            Text('$_yearly books a year',
                style: Theme.of(context).textTheme.headlineSmall),
            Slider(
                value: _yearly.toDouble(),
                min: 1,
                max: 104,
                divisions: 103,
                label: '$_yearly',
                onChanged: (value) => setState(() => _yearly = value.round())),
            Text(
                'At this pace you could finish ${_yearly * 10} books in ten years.'),
          ],
        _Step.room => [
            _preview(),
            _options(
                'Room',
                ['Lavender loft', 'Peach studio', 'Garden room'],
                _room,
                (i) => setState(() {
                      _room = i;
                      _wall = i;
                    })),
            _options('Atmosphere', ['Sunlight', 'Frosted'], _cool ? 1 : 0,
                (i) => setState(() => _cool = i == 1)),
            _options('Companion', ['Paws', 'Moon', 'Heart'], _companion,
                (i) => setState(() => _companion = i)),
          ],
        _Step.shelf => [
            _preview(),
            _options('Wall', ['Lilac', 'Apricot', 'Sea glass'], _wall,
                (i) => setState(() => _wall = i)),
            _options('Boards', ['Violet', 'Walnut', 'Sage'], _board,
                (i) => setState(() => _board = i)),
            _options('Lighting', ['Off', 'Warm lights', 'Rose lights'], _light,
                (i) => setState(() => _light = i)),
          ],
        _Step.decorations => [
            _preview(),
            _options('Ornament', ['Starlight', 'Coffee cup', 'Crescent'],
                _ornament, (i) => setState(() => _ornament = i)),
            _options('Plant', ['Succulent', 'Fern', 'Wildflower'], _plant,
                (i) => setState(() => _plant = i)),
          ],
        _Step.firstBook => [
            _preview(bookCount: 0, featureBook: true),
            const SizedBox(height: 14),
            TextField(
              controller: _query,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _searchBooks(),
              decoration: InputDecoration(
                labelText: 'Search title, author or ISBN',
                suffixIcon: IconButton(
                  onPressed: _lookupRunning ? null : _searchBooks,
                  icon: const Icon(Icons.search_rounded),
                  tooltip: 'Search books',
                ),
              ),
            ),
            if (_lookupRunning) const LinearProgressIndicator(),
            if (_lookupAttempted && _results.isEmpty)
              const Text('No covers found. You can enter the book below.'),
            for (final result in _results.take(5))
              ListTile(
                leading: const Icon(Icons.menu_book_rounded),
                title: Text(result.title),
                subtitle: result.author == null ? null : Text(result.author!),
                onTap: () => _selectBook(result),
              ),
            const SizedBox(height: 14),
            _field(_title, 'Book title'),
            const SizedBox(height: 10),
            _field(_author, 'Author (optional)'),
            _options(
                'Reading status',
                ['Want to read', 'Reading', 'Finished'],
                _readingStatuses.indexOf(_status),
                (i) => setState(() => _status = _readingStatuses[i])),
            if (_status == ReadingStatus.completed)
              OutlinedButton.icon(
                onPressed: () async {
                  final now = DateTime.now();
                  final date = await showDatePicker(
                      context: context,
                      firstDate: DateTime(1900),
                      lastDate: now,
                      initialDate: _finishedOn ?? now);
                  if (date != null && mounted)
                    setState(() => _finishedOn = date);
                },
                icon: const Icon(Icons.calendar_month_outlined),
                label: Text(_finishedOn == null
                    ? 'Finished today · Change date'
                    : DateFormat.yMMMd().format(_finishedOn!)),
              ),
          ],
        _Step.weeklyGoal => [
            Text('$_weekly days per week',
                style: Theme.of(context).textTheme.headlineSmall),
            Slider(
                value: _weekly.toDouble(),
                min: 1,
                max: 7,
                divisions: 6,
                label: '$_weekly',
                onChanged: (value) => setState(() => _weekly = value.round())),
            Wrap(
                spacing: 8,
                children: List.generate(
                    7,
                    (i) => Icon(
                          i < _weekly
                              ? Icons.circle_rounded
                              : Icons.circle_outlined,
                          color: ClayColors.deepPurple,
                        ))),
          ],
        _Step.reminders => [
            if (_nativeReminder) ...[
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Daily reading reminder'),
                  value: _reminder,
                  onChanged: (value) => setState(() => _reminder = value)),
              if (_reminder)
                OutlinedButton.icon(
                  onPressed: () async {
                    final time = await showTimePicker(
                        context: context, initialTime: _time);
                    if (time != null && mounted) setState(() => _time = time);
                  },
                  icon: const Icon(Icons.schedule_rounded),
                  label: Text(_time.format(context)),
                ),
            ],
          ],
        _Step.character => [
            _preview(bookCount: 6, featureBook: true),
            _options(
                'Character',
                ['The Stargazer', 'The Storykeeper', 'The Gardener'],
                _character,
                (i) => setState(() {
                      _character = i;
                    })),
          ],
        _Step.account => [
            if (_saving) const LinearProgressIndicator(),
            if (_saveError != null) ...[
              Text(_saveError!, style: _errorStyle(context)),
              FilledButton(onPressed: _save, child: const Text('Retry saving')),
              TextButton(
                  onPressed: _openShelf, child: const Text('Open Booklynn')),
            ],
            if (signedIn && !_saving && _saveError == null)
              FilledButton(
                  onPressed: _save, child: const Text('Save my shelf')),
            if (!signedIn)
              SignUpScreen(
                  initialUsername: _name.text.trim(),
                  onAuthenticated: _save,
                  redirectTo: widget.redirectTo),
          ],
      };

  static const _readingStatuses = [
    ReadingStatus.wantToRead,
    ReadingStatus.currentlyReading,
    ReadingStatus.completed,
  ];

  TextStyle _errorStyle(BuildContext context) =>
      TextStyle(color: Theme.of(context).colorScheme.error);

  Widget _field(TextEditingController controller, String label) => TextField(
        controller: controller,
        textCapitalization: TextCapitalization.words,
        maxLength: label == 'Your first name' ? 70 : 150,
        onChanged: (_) => setState(() {
          if (controller == _title || controller == _author) _coverUrl = null;
        }),
        decoration: InputDecoration(
            labelText: label,
            counterText: '',
            filled: true,
            fillColor: ClayColors.cardSurface,
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(16))),
      );

  Widget _options(String title, List<String> labels, int selected,
          ValueChanged<int> select) =>
      Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 5),
          Wrap(
              spacing: 8,
              runSpacing: 2,
              children: List.generate(
                  labels.length,
                  (i) => ChoiceChip(
                      label: Text(labels[i]),
                      selected: selected == i,
                      onSelected: (_) => select(i)))),
        ]),
      );
}
