import '../core/network/api_config.dart';
import '../features/audiobook/presentation/pages/audiobook_import_page.dart';
import '../features/virtual_books/presentation/book_scene_screen.dart';
import '../features/notifications/booklynn_notifications.dart';
import '../features/reading_activity/reading_activity_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../features/analytics/presentation/screens/analytics_dashboard_screen.dart';
import '../features/analytics/presentation/screens/reading_goals_screen.dart';
import '../features/analytics/presentation/screens/yearly_wrap_up_screen.dart';
import '../features/audiobook/presentation/screens/audiobook_screen.dart';
import '../features/audiobook/presentation/pages/audiobook_library_page.dart';
import '../features/text_to_speech/presentation/screens/narration_sources_screen.dart';
import '../features/text_to_speech/presentation/screens/tts_screen.dart';
import '../features/audiobook/presentation/pages/audiobook_details_page.dart';
import '../features/audiobook/presentation/pages/audiobook_player_page.dart';
import '../features/audiobook/presentation/pages/audiobook_bookmarks_page.dart';
import '../features/audiobook/presentation/pages/audiobook_history_page.dart';
import '../features/audiobook/presentation/pages/audiobook_settings_page.dart';
import '../features/authentication/presentation/providers/auth_provider.dart';
import '../features/authentication/presentation/screens/login_screen.dart';
import '../features/authentication/presentation/screens/signup_screen.dart';
import '../features/calendar/presentation/screens/reading_calendar_screen.dart';
import '../features/bookshelf/presentation/screens/bookshelves_screen.dart';
import '../features/bookshelf/presentation/screens/bookshelf_detail_screen.dart';
import '../features/bookshelf/presentation/screens/deleted_books_screen.dart';
import '../features/book_details/book_details_screen.dart';
import '../features/book_discovery/presentation/screens/discover_books_screen.dart';
import '../features/discover/presentation/discover_screen.dart';
import '../features/favorites/presentation/screens/favorites_screen.dart';
import '../features/home/home_screen.dart';
import '../features/journal/presentation/journal_screen.dart';
import '../features/journal/presentation/new_journal_entry_screen.dart';
import '../features/reading/reading_screen.dart';
import '../features/library/library_screen.dart';
import '../features/library/screens/add_book_screen.dart';
import '../features/help/presentation/screens/help_screen.dart';
import '../features/search/presentation/screens/search_screen.dart';
import '../features/tracker/presentation/screens/favorite_quotes_screen.dart';
import '../features/tracker/presentation/screens/reading_tracker_screen.dart';
import '../features/tracker/presentation/screens/saved_highlights_screen.dart';
import '../shared/models/book.dart';
import '../features/dnf/screens/dnf_cinematic_screen.dart';
import '../features/profile/presentation/screens/profile_screen.dart';
import '../features/reader/presentation/routes/reader_routes.dart';
import '../features/settings/presentation/screens/settings_screen.dart';
import '../core/sync/presentation/screens/sync_settings_screen.dart';
import '../features/shell/app_shell.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/landing/presentation/screens/landing_screen.dart';
import '../features/splash/splash_screen.dart';
import '../features/text_to_speech/presentation/screens/voice_recorder_screen.dart';
import '../shared/services/providers.dart';

Page<void> _page(GoRouterState s, Widget w) =>
    NoTransitionPage(key: s.pageKey, child: w);

const _publicAuthPaths = {'/', '/landing', '/login', '/signup', '/onboarding'};

bool _isProtectedPath(String path) {
  if (_publicAuthPaths.contains(path)) return false;
  return true;
}

String? _sanitizeRedirectTarget(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  if (!raw.startsWith('/')) return null;
  if (raw == '/' ||
      raw.startsWith('/landing') ||
      raw.startsWith('/onboarding') ||
      raw.startsWith('/login') ||
      raw.startsWith('/signup')) {
    return null;
  }
  return raw;
}

class _RouterAuthRefreshNotifier extends ChangeNotifier {
  _RouterAuthRefreshNotifier(Ref ref) {
    _subRestored = ref.listen<bool>(authSessionRestoredProvider, (_, __) {
      notifyListeners();
    });
    _subAuth = ref.listen<AuthState>(authNotifierProvider, (prev, next) {
      if (prev?.isAuthenticated != next.isAuthenticated) {
        notifyListeners();
      }
    });
  }

  late final ProviderSubscription<bool> _subRestored;
  late final ProviderSubscription<AuthState> _subAuth;

  @override
  void dispose() {
    _subRestored.close();
    _subAuth.close();
    super.dispose();
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterAuthRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  // Trigger session restoration once on startup before protected routes run API calls.
  Future.microtask(
      () => ref.read(authNotifierProvider.notifier).restoreSession());

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final isRestored = ref.read(authSessionRestoredProvider);
      if (!isRestored) return null;

      final isAuthenticated = ref.read(authNotifierProvider).isAuthenticated;
      final expired = ref.read(authSessionExpiredProvider);
      final path = state.uri.path;
      final safeRedirect =
          _sanitizeRedirectTarget(state.uri.queryParameters['redirect']);

      if (path == '/') {
        if (isAuthenticated) return safeRedirect ?? '/home';
        if (expired) {
          return Uri(
            path: '/login',
            queryParameters: {
              'expired': '1',
              if (safeRedirect != null) 'redirect': safeRedirect,
            },
          ).toString();
        }
        return safeRedirect == null
            ? '/landing'
            : Uri(path: '/landing', queryParameters: {'redirect': safeRedirect})
                .toString();
      }

      if (!isAuthenticated && _isProtectedPath(path)) {
        final redirectParam = Uri.encodeComponent(state.uri.toString());
        return expired
            ? '/login?redirect=$redirectParam&expired=1'
            : '/login?redirect=$redirectParam';
      }

      if (isAuthenticated &&
          (path == '/landing' ||
              path == '/onboarding' ||
              path == '/login' ||
              path == '/signup')) {
        return safeRedirect ?? '/home';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        pageBuilder: (_, s) => _page(
          s,
          SplashScreen(
            redirectTo:
                _sanitizeRedirectTarget(s.uri.queryParameters['redirect']),
          ),
        ),
      ),
      GoRoute(
        path: '/landing',
        builder: (_, s) => LandingScreen(
          redirectTo:
              _sanitizeRedirectTarget(s.uri.queryParameters['redirect']),
        ),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (_, s) => OnboardingScreen(
          redirectTo:
              _sanitizeRedirectTarget(s.uri.queryParameters['redirect']),
        ),
      ),
      GoRoute(
        path: '/login',
        builder: (_, s) => LoginScreen(
          redirectTo:
              _sanitizeRedirectTarget(s.uri.queryParameters['redirect']),
          sessionExpired: s.uri.queryParameters['expired'] == '1',
        ),
      ),
      GoRoute(
        path: '/signup',
        builder: (_, s) => SignUpScreen(
          redirectTo:
              _sanitizeRedirectTarget(s.uri.queryParameters['redirect']),
        ),
      ),
      ShellRoute(
        builder: (context, state, child) => Consumer(
          builder: (context, ref, _) {
            final isRestored = ref.watch(authSessionRestoredProvider);
            final isAuthenticated =
                ref.watch(authNotifierProvider).isAuthenticated;
            if (_isProtectedPath(state.uri.path) &&
                (!isRestored || !isAuthenticated)) {
              if (state.uri.path.startsWith('/reader/')) return child;
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            return AppShell(location: state.uri.path, child: child);
          },
        ),
        routes: [
          GoRoute(
            path: '/dnf/:id',
            pageBuilder: (context, state) {
              final bookId = state.pathParameters['id']!;
              return NoTransitionPage(
                child: Consumer(
                  builder: (context, ref, _) {
                    final isRestored = ref.watch(authSessionRestoredProvider);
                    final isAuthenticated =
                        ref.watch(authNotifierProvider).isAuthenticated;
                    if (!isRestored || !isAuthenticated) {
                      return const Scaffold(
                        body: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final books = ref.watch(booksProvider).valueOrNull ?? [];
                    final matches = books.where((b) => b.id == bookId);
                    if (matches.isEmpty) {
                      return const Scaffold(
                        body: Center(child: Text('Book not found')),
                      );
                    }
                    return DnfCinematicScreen(book: matches.first);
                  },
                ),
              );
            },
          ),
          ...readerRoutes,
          GoRoute(
            path: '/voice-recorder',
            pageBuilder: (context, state) {
              final q = state.uri.queryParameters;
              final autoStart = q['dictate'] == '1' || q['dictate'] == 'true';
              return _page(
                state,
                VoiceRecorderScreen(
                  autoStartDictation: autoStart,
                  dictateKey: autoStart ? (q['ts'] ?? q['dictate']) : null,
                ),
              );
            },
          ),
          GoRoute(
            path: '/read-aloud/:bookId',
            name: 'readAloud',
            builder: (context, state) {
              final query = state.uri.queryParameters;
              return TtsScreen(
                key: state.pageKey,
                bookId: state.pathParameters['bookId']!,
                fileId: query['file'] ?? '',
                bookTitle: query['title'],
                fileFormat: query['format'],
                initialPage: int.tryParse(query['page'] ?? ''),
                initialChapter: int.tryParse(query['chapter'] ?? ''),
              );
            },
          ),
          GoRoute(
            path: '/listen/:bookId/:fileId',
            name: 'listen',
            builder: (context, state) {
              final bookId = state.pathParameters['bookId']!;
              final fileId = state.pathParameters['fileId']!;
              final mode = state.uri.queryParameters['mode'];
              final isTts = mode == 'tts';

              return Consumer(
                builder: (context, ref, _) {
                  final isRestored = ref.watch(authSessionRestoredProvider);
                  final isAuthenticated =
                      ref.watch(authNotifierProvider).isAuthenticated;
                  if (!isRestored || !isAuthenticated) {
                    return const Scaffold(
                      body: Center(child: CircularProgressIndicator()),
                    );
                  }
                  return AudiobookScreen(
                    bookId: bookId,
                    fileId: fileId,
                    bookTitle: state.uri.queryParameters['title'],
                    author: state.uri.queryParameters['author'],
                    format: state.uri.queryParameters['format'],
                    isTtsMode: isTts,
                    ttsStartPage:
                        int.tryParse(state.uri.queryParameters['page'] ?? ''),
                    ttsStartChapter: int.tryParse(
                        state.uri.queryParameters['chapter'] ?? ''),
                  );
                },
              );
            },
          ),
          GoRoute(
            path: '/audiobooks/:id/player',
            builder: (context, state) {
              final id = state.pathParameters['id']!;
              return AudiobookPlayerPage(audiobookId: id);
            },
          ),
          GoRoute(
              path: '/home',
              pageBuilder: (c, s) => _page(
                  s,
                  const BookSceneScreen(
                      scene: BookScene.home, nativeScreen: HomeScreen()))),
          GoRoute(
              path: '/dashboard',
              pageBuilder: (c, s) => _page(
                  s,
                  const BookSceneScreen(
                      scene: BookScene.home, nativeScreen: HomeScreen()))),
          GoRoute(
              path: '/calendar',
              pageBuilder: (c, s) => _page(s, const ReadingCalendarScreen())),
          GoRoute(
              path: '/library',
              pageBuilder: (c, s) => _page(
                  s,
                  const BookSceneScreen(
                      scene: BookScene.library,
                      nativeScreen: LibraryScreen()))),
          GoRoute(
              path: '/audiobooks',
              pageBuilder: (c, s) => _page(
                  s,
                  const BookSceneScreen(
                      scene: BookScene.audioLibrary,
                      nativeScreen: AudiobookLibraryPage()))),
          GoRoute(
              path: '/audiobooks/read-aloud',
              pageBuilder: (c, s) => _page(s, const NarrationSourcesScreen())),
          GoRoute(
              path: '/audiobooks/read-aloud/:sourceId',
              pageBuilder: (c, s) => _page(
                  s,
                  TtsScreen(
                    bookId: '',
                    fileId: '',
                    sourceId: s.pathParameters['sourceId'],
                  ))),
          GoRoute(
              path: '/audiobooks/import',
              pageBuilder: (c, s) => _page(
                  s,
                  ApiConfig.iosCloudLibrary
                      ? const AddBookScreen()
                      : const AudiobookImportPage())),
          GoRoute(
              path: '/audiobooks/collection',
              redirect: (context, state) => '/audiobooks'),
          GoRoute(
              path: '/downloads',
              redirect: (context, state) => '/sync/settings'),
          GoRoute(
              path: '/library/import',
              pageBuilder: (c, s) => _page(s, const AddBookScreen())),
          GoRoute(
              path: '/audiobooks/bookmarks',
              pageBuilder: (c, s) => _page(s, const AudiobookBookmarksPage())),
          GoRoute(
              path: '/audiobooks/history',
              pageBuilder: (c, s) => _page(s, const AudiobookHistoryPage())),
          GoRoute(
              path: '/audiobooks/settings',
              pageBuilder: (c, s) => _page(s, const AudiobookSettingsPage())),
          GoRoute(
            path: '/audiobooks/:id',
            pageBuilder: (c, s) => _page(
                s, AudiobookDetailsPage(audiobookId: s.pathParameters['id']!)),
          ),
          GoRoute(
            path: '/library/deleted',
            pageBuilder: (c, s) => _page(
                s,
                const BookSceneScreen(
                    scene: BookScene.archive,
                    nativeScreen: DeletedBooksScreen())),
          ),
          GoRoute(
            path: '/library/discover',
            pageBuilder: (c, s) => _page(
                s,
                const BookSceneScreen(
                    scene: BookScene.deviceBooks,
                    nativeScreen: DiscoverBooksScreen())),
          ),
          GoRoute(
            path: '/library/add',
            pageBuilder: (c, s) => _page(
              s,
              BookSceneScreen(
                scene: BookScene.studio,
                shelfId: s.uri.queryParameters['shelfId'],
                startInControls: s.uri.queryParameters['autoPick'] == 'true',
                nativeScreen: AddBookScreen(
                  targetShelfId: s.uri.queryParameters['shelfId'],
                  autoPick: s.uri.queryParameters['autoPick'] == 'true',
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/library/add-manual',
            pageBuilder: (c, s) => _page(
              s,
              AddBookScreen(
                targetShelfId: s.uri.queryParameters['shelfId'],
                autoPick: false,
                isManual: true,
              ),
            ),
          ),
          GoRoute(
            path: '/add-book',
            pageBuilder: (c, s) => _page(
              s,
              BookSceneScreen(
                scene: BookScene.studio,
                shelfId: s.uri.queryParameters['shelfId'],
                startInControls: s.uri.queryParameters['autoPick'] == 'true',
                nativeScreen: AddBookScreen(
                  targetShelfId: s.uri.queryParameters['shelfId'],
                  autoPick: s.uri.queryParameters['autoPick'] == 'true',
                ),
              ),
            ),
          ),
          GoRoute(
              path: '/favorites',
              pageBuilder: (c, s) => _page(
                  s,
                  const BookSceneScreen(
                      scene: BookScene.favorites,
                      nativeScreen: FavoritesScreen()))),
          GoRoute(
              path: '/discover',
              pageBuilder: (c, s) => _page(
                  s,
                  const BookSceneScreen(
                      scene: BookScene.discover,
                      nativeScreen: DiscoverScreen()))),
          GoRoute(
              path: '/reading',
              pageBuilder: (c, s) => _page(s, const ReadingScreen())),
          GoRoute(
              path: '/profile',
              pageBuilder: (c, s) => _page(
                  s,
                  const BookSceneScreen(
                      scene: BookScene.profile,
                      nativeScreen: ProfileScreen()))),
          GoRoute(
              path: '/sync/settings',
              pageBuilder: (c, s) => _page(s, const SyncSettingsScreen())),
          GoRoute(
              path: '/settings',
              pageBuilder: (c, s) => _page(s, const SettingsScreen())),
          GoRoute(
              path: '/notifications',
              pageBuilder: (c, s) => _page(
                  s,
                  const BookSceneScreen(
                      scene: BookScene.correspondence,
                      nativeScreen: NotificationsScreen()))),
          GoRoute(
              path: '/journal',
              pageBuilder: (c, s) => _page(s, const JournalScreen())),
          GoRoute(
              path: '/journal/new',
              pageBuilder: (c, s) => _page(
                    s,
                    NewJournalEntryScreen(
                      entryId: s.uri.queryParameters['entryId'],
                      initialBookId: s.uri.queryParameters['bookId'],
                      initialBookTitle: s.uri.queryParameters['bookTitle'],
                    ),
                  )),
          GoRoute(
            path: '/book/:id',
            pageBuilder: (c, s) =>
                _page(s, BookDetailsScreen(bookId: s.pathParameters['id']!)),
          ),
          GoRoute(
            path: '/reading-activity',
            pageBuilder: (c, s) => _page(s, const ReadingActivityScreen()),
            routes: [
              for (final entry
                  in const {'daily': 0, 'weekly': 1, 'calendar': 2}.entries)
                GoRoute(
                    path: entry.key,
                    pageBuilder: (c, s) => _page(
                        s,
                        ReadingActivityScreen(
                            initialView: entry.value,
                            initialDate: DateTime.tryParse(
                                s.uri.queryParameters['date'] ?? '')))),
            ],
          ),
          GoRoute(
            path: '/statistics',
            pageBuilder: (c, s) => _page(s, const AnalyticsDashboardScreen()),
            routes: [
              GoRoute(
                path: 'goals',
                pageBuilder: (c, s) => _page(s, const ReadingGoalsScreen()),
              ),
              GoRoute(
                path: 'wrap-up',
                pageBuilder: (c, s) {
                  final yearStr = s.uri.queryParameters['year'];
                  final year = yearStr != null ? int.tryParse(yearStr) : null;
                  return _page(s, YearlyWrapUpScreen(year: year));
                },
              ),
            ],
          ),
          GoRoute(
            path: '/analytics',
            pageBuilder: (c, s) => _page(s, const AnalyticsDashboardScreen()),
          ),
          GoRoute(
              path: '/help',
              pageBuilder: (c, s) => _page(s, const HelpScreen())),
          GoRoute(
              path: '/search',
              pageBuilder: (c, s) => _page(s, const SearchScreen())),
          GoRoute(
            path: '/tracker/reading',
            pageBuilder: (c, s) => _page(
                s,
                const ReadingTrackerScreen(
                  title: 'Currently Reading',
                  statusFilter: ReadingStatus.currentlyReading,
                )),
          ),
          GoRoute(
            path: '/tracker/tbr',
            pageBuilder: (c, s) => _page(
                s,
                const ReadingTrackerScreen(
                  title: 'Want to Read',
                  statusFilter: ReadingStatus.wantToRead,
                )),
          ),
          GoRoute(
            path: '/tracker/completed',
            pageBuilder: (c, s) => _page(
                s,
                const ReadingTrackerScreen(
                  title: 'Completed Books',
                  statusFilter: ReadingStatus.completed,
                )),
          ),
          GoRoute(
            path: '/tracker/dnf',
            pageBuilder: (c, s) => _page(
                s,
                const ReadingTrackerScreen(
                  title: 'Did Not Finish',
                  statusFilter: ReadingStatus.dnf,
                )),
          ),
          GoRoute(
            path: '/bookshelves',
            pageBuilder: (c, s) =>
                _page(s, const BookshelvesScreen(activeRoute: '/bookshelves')),
          ),
          GoRoute(
            path: '/bookshelf/:id',
            pageBuilder: (c, s) {
              final id = s.pathParameters['id'] ?? '';
              return _page(s, BookshelfDetailScreen(shelfId: id));
            },
          ),
          GoRoute(
            path: '/highlights',
            pageBuilder: (c, s) => _page(s, const SavedHighlightsScreen()),
          ),
          GoRoute(
            path: '/quotes',
            pageBuilder: (c, s) => _page(s, const FavoriteQuotesScreen()),
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) =>
        const Scaffold(body: Center(child: Text('Page not found'))),
  );
});
