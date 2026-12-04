import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../../../shared/services/providers.dart';
import '../providers/audiobook_library_provider.dart';
import '../providers/audiobook_providers.dart';
import '../widgets/audiobook_cover.dart';
import '../widgets/clay_audio_player_view.dart';
import '../../services/audiobook_scanner_service.dart';
import '../../services/audiobook_duplicate_detection_service.dart';
import '../../utils/audiobook_duration_utils.dart';

class AudiobookImportPage extends ConsumerStatefulWidget {
  const AudiobookImportPage({super.key});

  @override
  ConsumerState<AudiobookImportPage> createState() =>
      _AudiobookImportPageState();
}

class _AudiobookImportPageState extends ConsumerState<AudiobookImportPage> {
  bool _isScanning = false;
  Completer<void>? _browserPicker;
  String? _statusMessage;
  String? _warningMessage;
  List<DiscoveredBook> _discoveredBooks = [];
  List<AudiobookDuplicateEntry> _duplicateEntries = [];
  List<RejectedAudioFile> _rejectedFiles = [];

  void _cancelBrowserPicker() {
    final picker = _browserPicker;
    if (picker != null && !picker.isCompleted) picker.complete();
  }

  @override
  void dispose() {
    _cancelBrowserPicker();
    super.dispose();
  }

  Future<void> _pickBrowser({required bool folder}) async {
    final importer = ref.read(audiobookImportServiceProvider);
    final duplicates = ref.read(audiobookDuplicateDetectionServiceProvider);
    final picker = Completer<void>();
    setState(() {
      _browserPicker = picker;
      _isScanning = true;
      _warningMessage = null;
      _statusMessage =
          folder ? 'Choose an audiobook folder...' : 'Choose audio files...';
    });
    try {
      final result = await importer.previewBrowserSelection(
        folder: folder,
        cancel: picker.future,
        onSelection: () {
          if (mounted) {
            setState(() {
              _browserPicker = null;
              _statusMessage = 'Reading audio metadata...';
            });
          }
        },
      );
      if (!mounted || result == null) return;
      final entries =
          await duplicates.checkDuplicates(discoveredBooks: result.books);
      if (!mounted) return;
      setState(() {
        _discoveredBooks = result.books;
        _duplicateEntries = entries;
        _rejectedFiles = result.rejectedFiles;
        if (result.books.isEmpty) {
          _warningMessage = 'No supported audio files were found.';
        }
      });
    } catch (error) {
      if (mounted) {
        setState(() => _warningMessage =
            'Could not import the selected audio files: $error');
      }
    } finally {
      if (!picker.isCompleted) picker.complete();
      if (mounted) {
        setState(() {
          _browserPicker = null;
          _isScanning = false;
          _statusMessage = null;
        });
      }
    }
  }

  Future<void> _pickFiles() async {
    if (kIsWeb) return _pickBrowser(folder: false);
    final importService = ref.read(audiobookImportServiceProvider);

    setState(() {
      _isScanning = true;
      _statusMessage = 'Selecting audio files...';
      _warningMessage = null;
    });

    try {
      final pickResult = await importService.pickAudioFilesDetailed();

      if (!mounted) return;

      if (pickResult.wasCancelled) {
        setState(() {
          _isScanning = false;
          _statusMessage = null;
        });
        return;
      }

      final pickerRejected = <RejectedAudioFile>[];
      for (final name in pickResult.unsupportedFiles) {
        pickerRejected.add(RejectedAudioFile(
          fileName: name,
          filePath: name,
          reason: RejectedFileReason.unsupportedFormat,
        ));
      }
      for (final name in pickResult.inaccessibleFiles) {
        pickerRejected.add(RejectedAudioFile(
          fileName: name,
          filePath: name,
          reason: RejectedFileReason.inaccessible,
        ));
      }

      if (pickResult.isEmpty) {
        setState(() {
          _isScanning = false;
          _statusMessage = null;
          _rejectedFiles = pickerRejected;
          _warningMessage =
              'No valid audio files selected. Supported formats: MP3, M4B, M4A, OGG, OPUS.';
        });
        return;
      }

      setState(
          () => _statusMessage = 'Reading metadata and grouping tracks...');

      final scanResult =
          await importService.previewPickedFiles(pickResult.validFiles);

      if (!mounted) return;

      setState(
          () => _statusMessage = 'Checking for existing library duplicates...');
      final duplicateService =
          ref.read(audiobookDuplicateDetectionServiceProvider);
      final entries = await duplicateService.checkDuplicates(
          discoveredBooks: scanResult.books);

      if (!mounted) return;

      final allRejected = [...pickerRejected, ...scanResult.rejectedFiles];
      String? issueNotice;
      if (allRejected.isNotEmpty) {
        issueNotice = '${allRejected.length} file(s) were skipped or rejected.';
      }

      setState(() {
        _discoveredBooks = scanResult.books;
        _duplicateEntries = entries;
        _rejectedFiles = allRejected;
        _isScanning = false;
        _statusMessage = null;
        _warningMessage = issueNotice;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isScanning = false;
        _statusMessage = null;
        _warningMessage = 'Error scanning files: $e';
      });
    }
  }

  Future<void> _pickFolder() async {
    if (kIsWeb) return _pickBrowser(folder: true);
    final importService = ref.read(audiobookImportServiceProvider);

    setState(() {
      _isScanning = true;
      _statusMessage = 'Selecting folder...';
      _warningMessage = null;
    });

    try {
      final folderPath = await importService.pickAudiobookFolder();

      if (!mounted) return;

      if (folderPath == null) {
        setState(() {
          _isScanning = false;
          _statusMessage = null;
        });
        return;
      }

      setState(() => _statusMessage = 'Scanning folder and subfolders...');

      final scanResult = await importService.previewFolderScan(folderPath);

      if (!mounted) return;

      if (scanResult.books.isEmpty) {
        setState(() {
          _discoveredBooks = [];
          _duplicateEntries = [];
          _rejectedFiles = scanResult.rejectedFiles;
          _isScanning = false;
          _statusMessage = null;
          _warningMessage = scanResult.hasRejectedFiles
              ? 'No audiobooks found. ${scanResult.rejectedFiles.length} file(s) were rejected.'
              : 'No supported audio files found in selected folder. Supported formats: MP3, M4B, M4A, OGG, OPUS.';
        });
        return;
      }

      setState(
          () => _statusMessage = 'Checking for existing library duplicates...');
      final duplicateService =
          ref.read(audiobookDuplicateDetectionServiceProvider);
      final entries = await duplicateService.checkDuplicates(
          discoveredBooks: scanResult.books);

      if (!mounted) return;

      String? issueNotice;
      if (scanResult.hasRejectedFiles) {
        issueNotice =
            '${scanResult.rejectedFiles.length} file(s) in folder were skipped (unsupported or invalid).';
      }

      setState(() {
        _discoveredBooks = scanResult.books;
        _duplicateEntries = entries;
        _rejectedFiles = scanResult.rejectedFiles;
        _isScanning = false;
        _statusMessage = null;
        _warningMessage = issueNotice;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isScanning = false;
        _statusMessage = null;
        _warningMessage = 'Error scanning folder: $e';
      });
    }
  }

  Future<void> _commitImport() async {
    if (_discoveredBooks.isEmpty || _duplicateEntries.isEmpty) return;

    // Check if any duplicate book is missing an explicit decision
    final missingDecision = _duplicateEntries
        .where((e) => e.result.isDuplicate && e.action == null)
        .toList();
    if (missingDecision.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Please choose an action (Skip, Import Anyway, or Replace) for "${missingDecision.first.book.title}".'),
          backgroundColor: const Color(0xFFD9480F),
        ),
      );
      return;
    }

    final importService = ref.read(audiobookImportServiceProvider);

    setState(() {
      _isScanning = true;
      _statusMessage = 'Saving audiobooks to your library…';
      _warningMessage = null;
    });

    try {
      final result =
          await importService.commitImportedBooks(entries: _duplicateEntries);
      await ref.read(audiobookLibraryProvider.notifier).refresh();
      ref.invalidate(booksProvider);

      if (!mounted) return;

      if (result.hasErrors) {
        setState(() {
          _isScanning = false;
          _statusMessage = null;
          _warningMessage =
              'Import completed with errors:\n${result.errors.join('\n')}';
        });
        return;
      }

      final successMsg = StringBuffer();
      if (result.importedBooks.isNotEmpty) {
        successMsg.write('Imported ${result.importedBooks.length}');
      }
      if (result.replacedBooks.isNotEmpty) {
        if (successMsg.isNotEmpty) successMsg.write(', ');
        successMsg.write('Replaced ${result.replacedBooks.length}');
      }
      if (result.skippedBooks.isNotEmpty) {
        if (successMsg.isNotEmpty) successMsg.write(', ');
        successMsg.write('Skipped ${result.skippedBooks.length}');
      }
      successMsg.write(' audiobook(s)!');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(successMsg.toString()),
          backgroundColor: ClayColors.primaryPurple,
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isScanning = false;
        _statusMessage = null;
        _warningMessage = 'Failed to save imported books: $e';
      });
    }
  }

  void _handleBack() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    GoRouter.maybeOf(context)?.go('/audiobooks');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWide = screenWidth >= 700;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? const [
                    Color(0xFF231B33),
                    Color(0xFF1A1427),
                    Color(0xFF251D36),
                  ]
                : const [
                    Color(0xFFECE6FB),
                    Color(0xFFF2EEFC),
                    Color(0xFFEBE4FA),
                  ],
          ),
        ),
        child: Stack(
          children: [
            // Decorative clay sparkles & dots matching the screen design
            const Positioned.fill(
              child: IgnorePointer(
                child: _ImportScreenBackdropSparkles(),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  _buildHeader(isDark, isWide),
                  Expanded(
                    child: _isScanning
                        ? _buildScanningView(isDark)
                        : SingleChildScrollView(
                            padding: EdgeInsets.fromLTRB(
                              isWide ? 36 : 18,
                              isWide ? 18 : 10,
                              isWide ? 36 : 18,
                              32,
                            ),
                            physics: const BouncingScrollPhysics(),
                            child: Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 960),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _buildSourceSelectionCard(isDark, isWide),

                                    // Warning or Info Message
                                    if (_warningMessage != null) ...[
                                      const SizedBox(height: 18),
                                      _buildWarningBanner(),
                                    ],

                                    // Skipped / Rejected Files Details Card
                                    if (_rejectedFiles.isNotEmpty) ...[
                                      _buildRejectedFilesCard(isDark),
                                    ],

                                    // Discovered Audiobooks Preview
                                    if (_discoveredBooks.isNotEmpty) ...[
                                      const SizedBox(height: 28),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            'Proposed Audiobooks (${_discoveredBooks.length})',
                                            style: GoogleFonts.nunito(
                                              fontSize: 19,
                                              fontWeight: FontWeight.w800,
                                              color: isDark
                                                  ? Colors.white
                                                  : ClayColors.textDark,
                                            ),
                                          ),
                                          TextButton(
                                            onPressed: () => setState(() {
                                              _discoveredBooks.clear();
                                              _duplicateEntries.clear();
                                              _rejectedFiles.clear();
                                            }),
                                            child: Text(
                                              'Clear',
                                              style: GoogleFonts.inter(
                                                color: ClayColors.primaryPurple,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      ListView.builder(
                                        shrinkWrap: true,
                                        physics:
                                            const NeverScrollableScrollPhysics(),
                                        itemCount: _discoveredBooks.length,
                                        itemBuilder: (context, index) {
                                          return _buildDiscoveredBookCard(
                                              index, isDark);
                                        },
                                      ),
                                      const SizedBox(height: 20),
                                      _ClayPurplePillButton(
                                        height: 54,
                                        onPressed: _commitImport,
                                        label:
                                            'Import ${_discoveredBooks.length} Audiobook(s)',
                                      ),
                                      const SizedBox(height: 40),
                                    ],
                                  ],
                                ),
                              ),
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

  Widget _buildHeader(bool isDark, bool isWide) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        isWide ? 36 : 16,
        isWide ? 18 : 10,
        isWide ? 36 : 16,
        8,
      ),
      child: Row(
        children: [
          _buildBackButton(isDark),
          Expanded(
            child: Text(
              'Import Audiobooks',
              textAlign: TextAlign.center,
              style: GoogleFonts.nunito(
                fontWeight: FontWeight.w900,
                fontSize: isWide ? 34 : 26,
                letterSpacing: -0.4,
                color:
                    isDark ? const Color(0xFFD8C6FF) : const Color(0xFF5D46AC),
                shadows: isDark
                    ? null
                    : const [
                        Shadow(
                          color: Color(0x333B257E),
                          offset: Offset(0, 3),
                          blurRadius: 6,
                        ),
                      ],
              ),
            ),
          ),
          const SizedBox(width: 44),
        ],
      ),
    );
  }

  Widget _buildBackButton(bool isDark) {
    if (!isDark) {
      return Tooltip(
        message: 'Back',
        child: ClayCircularButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Back',
          onTap: _handleBack,
        ),
      );
    }
    return Tooltip(
      message: 'Back',
      child: Container(
        width: 44,
        height: 44,
        decoration: const BoxDecoration(
          color: Color(0xFF34294A),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Color(0x55000000),
              offset: Offset(0, 5),
              blurRadius: 10,
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: _handleBack,
            child: const Center(
              child: Icon(
                Icons.arrow_back_rounded,
                size: 22,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScanningView(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
            decoration: _clayCreamCardDecoration(isDark),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(
                  color: Color(0xFF5A3DB8),
                ),
                const SizedBox(height: 20),
                Text(
                  _statusMessage ?? 'Processing...',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : ClayColors.textDark,
                  ),
                ),
                if (_browserPicker != null) ...[
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _cancelBrowserPicker,
                    child: const Text('Cancel selection'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  BoxDecoration _clayCreamCardDecoration(bool isDark) {
    return BoxDecoration(
      color: isDark ? const Color(0xFF2B223D) : const Color(0xFFFCF8E6),
      borderRadius: BorderRadius.circular(28),
      border: Border.all(
        color: isDark
            ? Colors.white.withValues(alpha: 0.1)
            : Colors.white.withValues(alpha: 0.92),
        width: 1.5,
      ),
      boxShadow: isDark
          ? [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 24,
                offset: const Offset(0, 12),
              ),
            ]
          : const [
              BoxShadow(
                color: Color(0x285B459E),
                blurRadius: 24,
                offset: Offset(0, 12),
              ),
              BoxShadow(
                color: Color(0x14000000),
                blurRadius: 6,
                offset: Offset(0, 3),
              ),
            ],
    );
  }

  Widget _buildSourceSelectionCard(bool isDark, bool isWide) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Bottom-left sparkle cluster anchored to the card's lower-left edge
        const Positioned(
          left: -8,
          bottom: -44,
          child: IgnorePointer(
            child: _CardBottomLeftSparkles(),
          ),
        ),
        Container(
          padding: EdgeInsets.all(isWide ? 28 : 20),
          decoration: _clayCreamCardDecoration(isDark),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: isDark
                            ? const [Color(0xFF473768), Color(0xFF35284E)]
                            : const [Color(0xFFEDE6FC), Color(0xFFD9CEF5)],
                      ),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(
                        color: isDark
                            ? Colors.white12
                            : const Color(0xFFCBBDF0),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF5E4BCE)
                              .withValues(alpha: isDark ? 0.25 : 0.16),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Center(
                      child: CustomPaint(
                        size: const Size(22, 22),
                        painter: _DoubleNotePainter(
                          color: isDark
                              ? const Color(0xFFD6C4FF)
                              : const Color(0xFF6B53BE),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Select Audio Source',
                      style: GoogleFonts.nunito(
                        fontSize: isWide ? 23 : 20,
                        fontWeight: FontWeight.w900,
                        color: isDark ? Colors.white : const Color(0xFF2B214A),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Import your own DRM-free audiobooks. Supported audio formats: MP3, M4B, M4A, OGG, OPUS.',
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white70 : const Color(0xFF3D3358),
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 22),
              LayoutBuilder(
                builder: (context, constraints) {
                  final stackButtons = constraints.maxWidth < 330;
                  final scanButton = _ClayPurplePillButton(
                    height: 50,
                    onPressed: _pickFolder,
                    icon: const Icon(
                      Icons.folder_rounded,
                      size: 20,
                      color: Color(0xFFE7DFFC),
                    ),
                    label: 'Scan Folder',
                  );
                  final pickButton = _ClayLavenderOutlinePillButton(
                    height: 50,
                    isDark: isDark,
                    onPressed: _pickFiles,
                    icon: CustomPaint(
                      size: const Size(18, 18),
                      painter: _DoubleNotePainter(
                        color: isDark
                            ? const Color(0xFFD6C4FF)
                            : const Color(0xFF4D359F),
                      ),
                    ),
                    label: 'Pick Files',
                  );

                  if (stackButtons) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        scanButton,
                        const SizedBox(height: 12),
                        pickButton,
                      ],
                    );
                  }

                  return Row(
                    children: [
                      Expanded(child: scanButton),
                      const SizedBox(width: 16),
                      Expanded(child: pickButton),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWarningBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3CD),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFFEEBA)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded,
              color: Color(0xFF856404), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _warningMessage!,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: const Color(0xFF856404),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded,
                size: 16, color: Color(0xFF856404)),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: () => setState(() => _warningMessage = null),
          ),
        ],
      ),
    );
  }

  Widget _buildDiscoveredBookCard(int index, bool isDark) {
    final entry = index < _duplicateEntries.length
        ? _duplicateEntries[index]
        : AudiobookDuplicateEntry(
            book: _discoveredBooks[index],
            result: const DuplicateCheckResult(status: DuplicateStatus.none),
          );
    final book = entry.book;
    final dupResult = entry.result;
    final selectedAction = entry.action;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF2B223D) : const Color(0xFFFCF8E6),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: dupResult.isDuplicate
              ? (dupResult.isExactMatch
                  ? const Color(0xFFE03131)
                  : const Color(0xFFFD7E14))
              : (isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : Colors.white.withValues(alpha: 0.92)),
          width: dupResult.isDuplicate ? 1.6 : 1.4,
        ),
        boxShadow: isDark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x1E5B459E),
                  blurRadius: 16,
                  offset: Offset(0, 8),
                ),
              ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (book.coverBytes != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.memory(book.coverBytes!,
                        width: 64, height: 64, fit: BoxFit.cover),
                  )
                else
                  AudiobookCover(
                    coverPath: book.coverPath,
                    title: book.title,
                    author: book.author,
                    width: 64,
                    height: 64,
                    borderRadius: 10,
                  ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book.title,
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : ClayColors.textDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        book.author,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: ClayColors.primaryPurple,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${book.tracks.length} track(s) · ${AudiobookDurationUtils.formatDurationHuman(Duration(milliseconds: book.totalDurationMs))}',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: isDark ? Colors.white60 : ClayColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.edit_outlined,
                      size: 20, color: ClayColors.primaryPurple),
                  tooltip: 'Edit details',
                  onPressed: () => _editBookDetails(index),
                ),
              ],
            ),

            // Duplicate Detection Banner and Action Controls
            if (dupResult.isDuplicate) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: dupResult.isExactMatch
                      ? (isDark
                          ? const Color(0xFF381A1A)
                          : const Color(0xFFFFF0F0))
                      : (isDark
                          ? const Color(0xFF302012)
                          : const Color(0xFFFFF7ED)),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: dupResult.isExactMatch
                        ? (isDark
                            ? const Color(0xFF8B2C2C)
                            : const Color(0xFFFFC9C9))
                        : (isDark
                            ? const Color(0xFF7C4A1E)
                            : const Color(0xFFFFD8A8)),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          dupResult.isExactMatch
                              ? Icons.error_outline_rounded
                              : Icons.info_outline_rounded,
                          size: 16,
                          color: dupResult.isExactMatch
                              ? const Color(0xFFE03131)
                              : const Color(0xFFE8590C),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          dupResult.isExactMatch
                              ? 'Exact File Match'
                              : 'Possible Duplicate',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: dupResult.isExactMatch
                                ? const Color(0xFFE03131)
                                : const Color(0xFFE8590C),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Existing library match: ${dupResult.existingBookTitle ?? "Unknown"}'
                      '${dupResult.existingAuthor != null ? " by ${dupResult.existingAuthor}" : ""}',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white70 : ClayColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      dupResult.isExactMatch
                          ? '${dupResult.matchingFilePaths.length} identical track path(s) already in library.'
                          : 'Same normalized title and author.',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: isDark ? Colors.white60 : ClayColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Choose an action:',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white70 : ClayColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          label: const Text('Skip'),
                          selected: selectedAction == DuplicateAction.skip,
                          selectedColor:
                              const Color(0xFFFA5252).withValues(alpha: 0.2),
                          onSelected: (val) {
                            setState(() {
                              _duplicateEntries[index] = entry.copyWith(
                                action: val ? DuplicateAction.skip : null,
                              );
                            });
                          },
                        ),
                        ChoiceChip(
                          label: const Text('Import Anyway'),
                          selected:
                              selectedAction == DuplicateAction.importAnyway,
                          selectedColor:
                              ClayColors.primaryPurple.withValues(alpha: 0.2),
                          onSelected: (val) {
                            setState(() {
                              _duplicateEntries[index] = entry.copyWith(
                                action:
                                    val ? DuplicateAction.importAnyway : null,
                              );
                            });
                          },
                        ),
                        ChoiceChip(
                          label: const Text('Replace'),
                          selected: selectedAction == DuplicateAction.replace,
                          selectedColor:
                              const Color(0xFFFD7E14).withValues(alpha: 0.2),
                          onSelected: (val) {
                            if (val) {
                              _confirmReplace(index, isDark);
                            } else {
                              setState(() {
                                _duplicateEntries[index] =
                                    entry.copyWith(action: null);
                              });
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ] else ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.check_circle_outline_rounded,
                      size: 14, color: Color(0xFF2B8A3E)),
                  const SizedBox(width: 4),
                  Text(
                    'Ready to import',
                    style: GoogleFonts.inter(
                        fontSize: 11,
                        color: const Color(0xFF2B8A3E),
                        fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 8),
            Theme(
              data:
                  Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  'Track list (${book.tracks.length})',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: ClayColors.primaryPurple,
                  ),
                ),
                children: book.tracks.map((t) {
                  return ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.only(left: 8),
                    leading: Text(
                      '${t.trackOrder}.',
                      style: const TextStyle(
                          fontSize: 11, color: ClayColors.textMuted),
                    ),
                    title: Text(
                      t.chapterTitle ?? t.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.white70 : ClayColors.textDark,
                      ),
                    ),
                    trailing: Text(
                      AudiobookDurationUtils.formatDuration(
                          Duration(milliseconds: t.durationMs)),
                      style: const TextStyle(
                          fontSize: 11, color: ClayColors.textMuted),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmReplace(int index, bool isDark) {
    final entry = _duplicateEntries[index];
    final title = entry.result.existingBookTitle ?? entry.book.title;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF271E38) : ClayColors.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Color(0xFFD9480F)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Replace Existing Audiobook?',
                style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ),
          ],
        ),
        content: Text(
          'Replacing "$title" will update its audio tracks and metadata while keeping its library identity.\n\n'
          'Listening progress will be reset.\n\n'
          'Original audio files on disk will not be deleted.',
          style: GoogleFonts.inter(fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel',
                style: TextStyle(color: ClayColors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFD9480F),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              setState(() {
                _duplicateEntries[index] =
                    entry.copyWith(action: DuplicateAction.replace);
              });
            },
            child: const Text('Confirm Replace'),
          ),
        ],
      ),
    );
  }

  void _editBookDetails(int index) {
    final book = _discoveredBooks[index];
    final titleCtrl = TextEditingController(text: book.title);
    final authorCtrl = TextEditingController(text: book.author);

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          backgroundColor: ClayColors.cardBg,
          title: Text(
            'Edit Book Details',
            style: GoogleFonts.inter(
                fontWeight: FontWeight.w700, color: ClayColors.textDark),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: authorCtrl,
                decoration: const InputDecoration(labelText: 'Author'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel',
                  style: TextStyle(color: ClayColors.textMuted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: ClayColors.primaryPurple,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () async {
                setState(() {
                  book.title = titleCtrl.text.trim();
                  book.author = authorCtrl.text.trim();
                });
                Navigator.pop(ctx);

                // Re-evaluate duplicates after detail edit
                final duplicateService =
                    ref.read(audiobookDuplicateDetectionServiceProvider);
                final updatedEntries = await duplicateService.checkDuplicates(
                    discoveredBooks: _discoveredBooks);
                if (mounted) {
                  setState(() {
                    _duplicateEntries = updatedEntries;
                  });
                }
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildRejectedFilesCard(bool isDark) {
    return Container(
      margin: const EdgeInsets.only(top: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF2E2218) : const Color(0xFFFFF9F2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF6B4A28) : const Color(0xFFFFD8A8),
          width: 1.2,
        ),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: false,
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          leading: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFFE67700).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.warning_amber_rounded,
                color: Color(0xFFD9480F), size: 20),
          ),
          title: Text(
            'Skipped / Rejected Files (${_rejectedFiles.length})',
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: isDark ? const Color(0xFFFFC078) : const Color(0xFFD9480F),
            ),
          ),
          subtitle: Text(
            'Files that could not be processed as audio tracks',
            style: GoogleFonts.inter(
              fontSize: 11,
              color: isDark ? Colors.white60 : ClayColors.textMuted,
            ),
          ),
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, bottom: 12),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _rejectedFiles.length,
                separatorBuilder: (_, __) => Divider(
                  height: 12,
                  color: isDark ? Colors.white10 : const Color(0xFFFFE8CC),
                ),
                itemBuilder: (context, index) {
                  final file = _rejectedFiles[index];
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 3, right: 8),
                        child: Icon(Icons.block_rounded,
                            size: 14, color: Color(0xFFD9480F)),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              file.fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color:
                                    isDark ? Colors.white : ClayColors.textDark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              file.reasonLabel,
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: isDark
                                    ? const Color(0xFFFF922B)
                                    : const Color(0xFFE67700),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 3D clay primary purple pill button (wraps [ElevatedButton] for accessibility & semantics).
class _ClayPurplePillButton extends StatelessWidget {
  final double height;
  final VoidCallback onPressed;
  final Widget? icon;
  final String label;

  const _ClayPurplePillButton({
    required this.height,
    required this.onPressed,
    this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final textStyle = GoogleFonts.inter(
      fontSize: 15,
      fontWeight: FontWeight.w700,
      color: Colors.white,
    );

    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF6B52CB),
            Color(0xFF5337B0),
            Color(0xFF472C9E),
          ],
        ),
        border: Border.all(
          color: const Color(0xFF8C76E2).withValues(alpha: 0.7),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D4B2FA8),
            blurRadius: 12,
            offset: Offset(0, 5),
          ),
          BoxShadow(
            color: Color(0x55FFFFFF),
            blurRadius: 2,
            offset: Offset(0, -1),
          ),
        ],
      ),
      child: icon != null
          ? ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: Colors.white,
                shadowColor: Colors.transparent,
                elevation: 0,
                minimumSize: Size(0, height),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                shape: const StadiumBorder(),
              ),
              onPressed: onPressed,
              icon: icon!,
              label: Text(label, style: textStyle),
            )
          : ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: Colors.white,
                shadowColor: Colors.transparent,
                elevation: 0,
                minimumSize: Size(0, height),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                shape: const StadiumBorder(),
              ),
              onPressed: onPressed,
              child: Text(label, style: textStyle),
            ),
    );
  }
}

/// 3D clay soft-lavender outlined pill button (wraps [OutlinedButton] for accessibility & semantics).
class _ClayLavenderOutlinePillButton extends StatelessWidget {
  final double height;
  final bool isDark;
  final VoidCallback onPressed;
  final Widget icon;
  final String label;

  const _ClayLavenderOutlinePillButton({
    required this.height,
    required this.isDark,
    required this.onPressed,
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [
                  Color(0xFF3A2D57),
                  Color(0xFF2D2244),
                ]
              : const [
                  Color(0xFFF6F3FF),
                  Color(0xFFE7E0FA),
                  Color(0xFFDCD2F5),
                ],
        ),
        boxShadow: isDark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x285B459E),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.transparent,
          foregroundColor: isDark ? Colors.white : const Color(0xFF2B214A),
          side: BorderSide(
            color: isDark ? const Color(0xFF8B73DA) : const Color(0xFF5E44B8),
            width: 1.6,
          ),
          minimumSize: Size(0, height),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: const StadiumBorder(),
        ),
        onPressed: onPressed,
        icon: icon,
        label: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: isDark ? Colors.white : const Color(0xFF2B214A),
          ),
        ),
      ),
    );
  }
}

/// Corner sparkles and clay dots decorating the Import Audiobooks backdrop.
class _ImportScreenBackdropSparkles extends StatelessWidget {
  const _ImportScreenBackdropSparkles();

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Top-right sparkle cluster
        const Positioned(
          top: 42,
          right: 68,
          child: _ClayDot(size: 5, color: Color(0xFF6B55B5)),
        ),
        const Positioned(
          top: 58,
          right: 34,
          child: ClaySparkle(
            size: 22,
            color: Color(0xFFF0805C),
            rotation: 0.08,
          ),
        ),
        const Positioned(
          top: 66,
          right: 70,
          child: ClaySparkle(
            size: 13,
            color: Color(0xFFF5C65D),
            rotation: -0.1,
          ),
        ),
        const Positioned(
          top: 78,
          right: 26,
          child: _ClayDot(size: 4, color: Color(0xFFEA8262)),
        ),

        // Soft translucent sparkle at bottom-right
        Positioned(
          bottom: 52,
          right: 54,
          child: ClaySparkle(
            size: 38,
            color: Colors.white.withValues(alpha: 0.45),
          ),
        ),
      ],
    );
  }
}

/// Bottom-left sparkle cluster anchored beneath the source card.
class _CardBottomLeftSparkles extends StatelessWidget {
  const _CardBottomLeftSparkles();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 72,
      height: 44,
      child: Stack(
        children: [
          Positioned(
            left: 2,
            top: 4,
            child: ClaySparkle(
              size: 14,
              color: Color(0xFFF6C65C),
              rotation: -0.1,
            ),
          ),
          Positioned(
            left: 26,
            top: 8,
            child: ClaySparkle(
              size: 20,
              color: Color(0xFFB5A4E6),
              rotation: 0.05,
            ),
          ),
          Positioned(
            left: 10,
            top: 24,
            child: ClaySparkle(
              size: 10,
              color: Color(0xFFEB8262),
              rotation: 0.12,
            ),
          ),
          Positioned(
            left: 26,
            top: 2,
            child: _ClayDot(size: 4, color: Color(0xFFC5B8EB)),
          ),
        ],
      ),
    );
  }
}

class _ClayDot extends StatelessWidget {
  final double size;
  final Color color;

  const _ClayDot({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.35),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
    );
  }
}

/// Custom beamed eighth-note icon matching the ♫ music note glyph in the design.
class _DoubleNotePainter extends CustomPainter {
  final Color color;

  const _DoubleNotePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.11
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Top slanted beam
    final beam = Path()
      ..moveTo(w * 0.36, h * 0.22)
      ..lineTo(w * 0.84, h * 0.12)
      ..lineTo(w * 0.84, h * 0.27)
      ..lineTo(w * 0.36, h * 0.37)
      ..close();
    canvas.drawPath(beam, fillPaint);

    // Two stems
    canvas.drawLine(
      Offset(w * 0.39, h * 0.30),
      Offset(w * 0.39, h * 0.77),
      strokePaint,
    );
    canvas.drawLine(
      Offset(w * 0.81, h * 0.20),
      Offset(w * 0.81, h * 0.68),
      strokePaint,
    );

    // Two noteheads (tilted ovals)
    canvas.save();
    canvas.translate(w * 0.28, h * 0.78);
    canvas.rotate(-0.35);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: w * 0.28, height: h * 0.20),
      fillPaint,
    );
    canvas.restore();

    canvas.save();
    canvas.translate(w * 0.70, h * 0.69);
    canvas.rotate(-0.35);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: w * 0.28, height: h * 0.20),
      fillPaint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DoubleNotePainter oldDelegate) =>
      oldDelegate.color != color;
}
