import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../../core/sync/providers/sync_providers.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../../../shared/utils/book_file_navigation.dart';
import '../../domain/models/download_task.dart';
import '../../services/download_manager.dart';
import '../../services/downloads_scanner_service.dart';

class DownloadsScreen extends ConsumerStatefulWidget {
  final bool autoScanOnMount;

  const DownloadsScreen({
    super.key,
    this.autoScanOnMount = true,
  });

  @override
  ConsumerState<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends ConsumerState<DownloadsScreen> with WidgetsBindingObserver {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounceTimer;
  String _searchQuery = '';
  String _formatFilter = 'All';
  bool _hasInitialScanned = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.autoScanOnMount) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_hasInitialScanned && mounted) {
          _hasInitialScanned = true;
          _triggerScan();
        }
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.autoScanOnMount &&
        ModalRoute.of(context)?.isCurrent == true) {
      _triggerScan();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounceTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String val) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() {
          _searchQuery = val.trim();
        });
      }
    });
  }

  Future<void> _triggerScan() async {
    final scanner = ref.read(downloadsScannerServiceProvider);
    await scanner.scanDownloadsFolder();
  }

  void _showRemovalDialog(DownloadTask task) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFFFAF6EE),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.9), width: 1.2),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.delete_outline_rounded,
                color: Colors.redAccent,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Remove Download',
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF472B7A),
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Choose how to remove "${task.bookTitle}":',
              style: GoogleFonts.inter(
                fontSize: 14,
                color: ClayColors.textDark,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF3EEFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: ClayColors.clayBorder),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: ClayColors.deepPurple,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Removing from Downloads will NOT remove this book from your main library or delete your reading progress and bookmarks.',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        height: 1.35,
                        color: ClayColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.playlist_remove_rounded,
                  color: ClayColors.deepPurple),
              title: Text(
                'Remove from Downloads only',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: ClayColors.textDark,
                ),
              ),
              subtitle: Text(
                'Keep original physical file on your device storage',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: ClayColors.textMuted,
                ),
              ),
              onTap: () async {
                Navigator.pop(ctx);
                final manager = ref.read(downloadManagerProvider);
                await manager.removeDownload(task.fileId,
                    deletePhysicalFile: false);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Removed "${task.bookTitle}" from Downloads list'),
                    ),
                  );
                }
              },
            ),
            const Divider(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.delete_forever_rounded,
                  color: Colors.redAccent),
              title: Text(
                'Delete file from device storage',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Colors.redAccent,
                ),
              ),
              subtitle: Text(
                'Permanently delete the local copy to free storage space',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: ClayColors.textMuted,
                ),
              ),
              onTap: () async {
                Navigator.pop(ctx);
                final manager = ref.read(downloadManagerProvider);
                final success = await manager.removeDownload(task.fileId,
                    deletePhysicalFile: true);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        success
                            ? 'Deleted "${task.bookTitle}" file from storage'
                            : 'Could not delete file: permission or storage error',
                      ),
                      backgroundColor:
                          success ? ClayColors.deepPurple : Colors.redAccent,
                    ),
                  );
                }
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancel',
              style: GoogleFonts.inter(
                color: ClayColors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final manager = ref.watch(downloadManagerProvider);
    final scanner = ref.watch(downloadsScannerServiceProvider);
    final sortOption = ref.watch(downloadsSortOptionProvider);

    final activeTasks = manager.getActiveDownloads();
    final recentlyDownloaded = manager.getRecentlyDownloadedBooks(
      limit: 15,
      sort: sortOption,
    );
    final allDownloads = manager.getAllDownloadsFiltered(
      sort: sortOption,
      searchQuery: _searchQuery,
      formatFilter: _formatFilter,
    );

    final scanResult = scanner.lastResult;
    final totalBytes = manager.calculateTotalStorageBytes();
    final totalFormatted = _formatBytes(totalBytes);

    return Scaffold(
      backgroundColor: const Color(0xFFF3EEFC),
      body: Stack(
        children: [
          // Soft pastel lavender gradient canvas
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFF5F0FD),
                    Color(0xFFEEE6FB),
                    Color(0xFFEBE2F9),
                  ],
                ),
              ),
            ),
          ),

          // Decorative floating sparkles
          const Positioned.fill(
            child: IgnorePointer(
              child: _DownloadsDecorations(),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // 3D Clay Top App Bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
                  child: Row(
                    children: [
                      _ClayCircleNavButton(
                        icon: Icons.arrow_back_rounded,
                        tooltip: 'Back',
                        onTap: () => context.canPop()
                            ? context.pop()
                            : context.go('/library'),
                      ),
                      const SizedBox(width: 14),
                      Text(
                        'Downloads',
                        style: GoogleFonts.inter(
                          color: const Color(0xFF4C307F),
                          fontWeight: FontWeight.w900,
                          fontSize: 22,
                          letterSpacing: -0.3,
                          shadows: [
                            Shadow(
                              color: const Color(0xFF3E266B).withValues(alpha: 0.18),
                              offset: const Offset(0, 2),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      _ClaySquircleActionButton(
                        isLoading: scanner.isScanning,
                        icon: Icons.refresh_rounded,
                        tooltip: 'Scan Downloads Folder',
                        onTap: scanner.isScanning ? null : _triggerScan,
                      ),
                    ],
                  ),
                ),

                // Scrollable Body
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _triggerScan,
                    color: ClayColors.deepPurple,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 850),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Top summary banner
                              _buildSummaryBanner(
                                totalBooks: allDownloads.length,
                                storageFormatted: totalFormatted,
                                activeCount: activeTasks.length,
                              ),
                              const SizedBox(height: 18),

                              // Permission / Access error banner if present
                              if (scanResult != null &&
                                  scanResult.isPermissionDenied)
                                _buildPermissionDeniedCard(scanResult),

                              // 1. ACTIVE DOWNLOADS SECTION
                              if (activeTasks.isNotEmpty) ...[
                                _buildSectionHeader(
                                  title: 'Active Downloads',
                                  badge: '${activeTasks.length}',
                                  badgeColor: ClayColors.amber,
                                ),
                                const SizedBox(height: 8),
                                ...activeTasks.map(
                                    (t) => _buildActiveDownloadCard(t, manager)),
                                const SizedBox(height: 22),
                              ],

                              // 2. RECENTLY DOWNLOADED SECTION
                              _buildSectionHeader(
                                title: 'Recently Downloaded',
                                subtitle: 'Books downloaded through the app',
                                badge: recentlyDownloaded.isNotEmpty
                                    ? '${recentlyDownloaded.length}'
                                    : null,
                                badgeColor: const Color(0xFFDDD4F4),
                              ),
                              const SizedBox(height: 12),
                              if (recentlyDownloaded.isEmpty)
                                _buildRecentlyEmptyState()
                              else
                                _buildRecentlyDownloadedList(recentlyDownloaded),
                              const SizedBox(height: 24),

                              // 3. ALL DOWNLOADS SECTION
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: _buildSectionHeader(
                                      title: 'All Downloads',
                                      subtitle:
                                          'Downloaded and discovered books on device',
                                      badge: '${allDownloads.length}',
                                      badgeColor: const Color(0xFFDDD4F4),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _buildSortDropdown(sortOption),
                                ],
                              ),
                              const SizedBox(height: 14),

                              // Search bar and Format Filters
                              _buildSearchAndFilters(),
                              const SizedBox(height: 18),

                              if (allDownloads.isEmpty)
                                _buildAllDownloadsEmptyState(scanner.isScanning)
                              else
                                ...allDownloads.map(_buildDownloadItemTile),
                              const SizedBox(height: 16),
                            ],
                          ),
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
    );
  }

  Widget _buildSummaryBanner({
    required int totalBooks,
    required String storageFormatted,
    required int activeCount,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFCFAFE),
            Color(0xFFEEE8F9),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.94),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8C7AB8).withValues(alpha: 0.24),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.8),
            blurRadius: 3,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: Row(
        children: [
          // 3D Lilac Squircle Folder Icon
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFE3D8FA),
                  Color(0xFFC5B4EE),
                ],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.75),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF8C7AB8).withValues(alpha: 0.28),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Center(
              child: Icon(
                Icons.folder_special_rounded,
                color: Color(0xFF9E6B4F),
                size: 26,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$totalBooks Available Offline',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: const Color(0xFF1F1633),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  '$storageFormatted storage used on device',
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF3E3552),
                  ),
                ),
              ],
            ),
          ),
          if (activeCount > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: ClayColors.amber.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 10,
                    height: 10,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: ClayColors.amberDark,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$activeCount downloading',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF8D5E12),
                    ),
                  ),
                ],
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.only(right: 6, top: 14),
              child: _FourPointStar(size: 10, color: Color(0xFFB7A6DF)),
            ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader({
    required String title,
    String? subtitle,
    String? badge,
    Color? badgeColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: GoogleFonts.inter(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF1E1532),
                letterSpacing: -0.2,
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor ?? const Color(0xFFDDD4F4),
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF8C7AB8).withValues(alpha: 0.2),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  badge,
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF472B7A),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: GoogleFonts.inter(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF3D3450),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPermissionDeniedCard(DownloadsScanResult result) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4F2),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFFD1C7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.folder_off_rounded, color: Colors.redAccent, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Storage Access Required',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: ClayColors.textDark,
                  ),
                ),
                Text(
                  'Allow storage access to discover books stored in your Downloads directory.',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: ClayColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: ClayColors.deepPurple,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            onPressed: _triggerScan,
            child: const Text('Grant',
                style: TextStyle(color: Colors.white, fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveDownloadCard(DownloadTask task, DownloadManager manager) {
    final percent = (task.progress * 100).toInt();
    final downloadedMB = (task.downloadedBytes / (1024 * 1024)).toStringAsFixed(1);
    final totalMB = task.totalBytes > 0
        ? (task.totalBytes / (1024 * 1024)).toStringAsFixed(1)
        : '?';

    final isPaused = task.isPaused;
    final isFailed = task.isFailed;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFCFAFE),
            Color(0xFFF0EBF9),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8C7AB8).withValues(alpha: 0.2),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: ClayColors.deepPurple.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  task.format.toUpperCase(),
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: ClayColors.deepPurple,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  task.bookTitle,
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: ClayColors.textDark,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isFailed)
                IconButton(
                  icon: const Icon(Icons.refresh_rounded, color: Colors.redAccent),
                  tooltip: 'Retry',
                  onPressed: () => manager.resumeDownload(task.fileId),
                )
              else if (isPaused)
                IconButton(
                  icon: const Icon(Icons.play_arrow_rounded,
                      color: ClayColors.deepPurple),
                  tooltip: 'Resume',
                  onPressed: () => manager.resumeDownload(task.fileId),
                )
              else
                IconButton(
                  icon: const Icon(Icons.pause_rounded,
                      color: ClayColors.deepPurple),
                  tooltip: 'Pause',
                  onPressed: () => manager.pauseDownload(task.fileId),
                ),
              IconButton(
                icon: const Icon(Icons.close_rounded, color: ClayColors.textMuted),
                tooltip: 'Cancel',
                onPressed: () => manager.cancelDownload(task.fileId),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: task.totalBytes > 0 ? task.progress : null,
              minHeight: 6,
              backgroundColor: const Color(0xFFE7DFF6),
              valueColor: AlwaysStoppedAnimation<Color>(
                isFailed
                    ? Colors.redAccent
                    : isPaused
                        ? ClayColors.amberDark
                        : ClayColors.deepPurple,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isFailed
                    ? 'Download failed'
                    : isPaused
                        ? 'Paused'
                        : '$percent% ($downloadedMB MB of $totalMB MB)',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: isFailed ? Colors.redAccent : ClayColors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (task.errorMessage != null && isFailed)
                Expanded(
                  child: Text(
                    task.errorMessage!,
                    style: GoogleFonts.inter(fontSize: 10, color: Colors.redAccent),
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRecentlyEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFEFCFF),
            Color(0xFFF1ECF9),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.94),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8C7AB8).withValues(alpha: 0.24),
            blurRadius: 18,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(
            Icons.history_rounded,
            size: 46,
            color: const Color(0xFFEBB694),
            shadows: [
              Shadow(
                color: const Color(0xFFBA7C56).withValues(alpha: 0.35),
                offset: const Offset(0, 3),
                blurRadius: 5,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'No recently downloaded books',
            style: GoogleFonts.inter(
              fontWeight: FontWeight.w800,
              fontSize: 14.5,
              color: const Color(0xFF1B142C),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Books you download through the app will appear here with cover and timestamp',
            style: GoogleFonts.inter(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF342C47),
              height: 1.35,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildRecentlyDownloadedList(List<DownloadTask> tasks) {
    return SizedBox(
      height: 150,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: tasks.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final task = tasks[index];
          final dateStr = task.downloadedAt != null
              ? DateFormat.MMMd().add_jm().format(task.downloadedAt!)
              : 'Recently';

          return GestureDetector(
            onTap: () => openDownloadedBook(context, task),
            child: Container(
              width: 224,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFFEFCFF),
                    Color(0xFFF0EBF9),
                  ],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.92),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF8C7AB8).withValues(alpha: 0.2),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 84,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF8463D6), Color(0xFF5634A6)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF5634A6).withValues(alpha: 0.28),
                          blurRadius: 6,
                          offset: const Offset(1, 3),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        task.format.toUpperCase(),
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          task.bookTitle,
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: ClayColors.textDark,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (task.author != null && task.author!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            task.author!,
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: ClayColors.textMuted,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(Icons.access_time_rounded,
                                size: 12, color: ClayColors.deepPurple),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                dateStr,
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: ClayColors.deepPurple,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSortDropdown(DownloadsSortOption current) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFFFFFF),
            Color(0xFFEDE6FA),
            Color(0xFFDDD2F3),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.94),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8C7AB8).withValues(alpha: 0.24),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<DownloadsSortOption>(
          value: current,
          dropdownColor: const Color(0xFFFAF7FF),
          borderRadius: BorderRadius.circular(16),
          icon: const Padding(
            padding: EdgeInsets.only(left: 4),
            child: Icon(Icons.sort_rounded, size: 18, color: Color(0xFF281A45)),
          ),
          style: GoogleFonts.inter(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1E1532),
          ),
          onChanged: (val) {
            if (val != null) {
              ref.read(downloadsSortOptionProvider.notifier).state = val;
            }
          },
          items: const [
            DropdownMenuItem(
              value: DownloadsSortOption.newestFirst,
              child: Text('Newest First'),
            ),
            DropdownMenuItem(
              value: DownloadsSortOption.oldestFirst,
              child: Text('Oldest First'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchAndFilters() {
    return Column(
      children: [
        // 3D Clay Search Pill
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFFEFCFF),
                Color(0xFFEDE6F8),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.94),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF8C7AB8).withValues(alpha: 0.24),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            style: GoogleFonts.inter(fontSize: 13.5, color: const Color(0xFF1E1532)),
            decoration: InputDecoration(
              hintText: 'Search downloads by title or author...',
              hintStyle: GoogleFonts.inter(
                fontSize: 13.5,
                color: const Color(0xFF473E5C),
                fontWeight: FontWeight.w500,
              ),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: Color(0xFF6B6082),
                size: 21,
              ),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        _onSearchChanged('');
                      },
                    )
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 13),
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 3D Clay Format Filter Pills
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: ['All', 'EPUB', 'PDF', 'DOCX', 'TXT', 'Audio'].map((f) {
              final selected = _formatFilter == f;
              return Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Semantics(
                  button: true,
                  selected: selected,
                  label: f,
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _formatFilter = f;
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: selected
                              ? const [
                                  Color(0xFF4F3486),
                                  Color(0xFF331F5D),
                                ]
                              : const [
                                  Color(0xFFFEFCFF),
                                  Color(0xFFF0E9F8),
                                  Color(0xFFE3DAF3),
                                ],
                        ),
                        border: Border.all(
                          color: selected
                              ? Colors.white.withValues(alpha: 0.25)
                              : Colors.white.withValues(alpha: 0.94),
                          width: 1.1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: selected
                                ? const Color(0xFF331F5D).withValues(alpha: 0.36)
                                : const Color(0xFF8C7AB8).withValues(alpha: 0.22),
                            blurRadius: 10,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (selected) ...[
                            const Icon(
                              Icons.check_rounded,
                              size: 15,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                          ],
                          Text(
                            f,
                            style: GoogleFonts.inter(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: selected
                                  ? Colors.white
                                  : const Color(0xFF281E3E),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildDownloadItemTile(DownloadTask task) {
    final formatUpper = task.format.toUpperCase();
    final isAudio =
        formatUpper == 'MP3' || formatUpper == 'M4B' || formatUpper == 'M4A';

    final effectiveDate = task.effectiveTimestamp;
    final dateStr = effectiveDate != null
        ? DateFormat.yMMMd().format(effectiveDate)
        : null;

    final isDiscovered = task.isDiscovered;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFEFCFF),
            Color(0xFFF1ECF9),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.92), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8C7AB8).withValues(alpha: 0.2),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          onTap: () => openDownloadedBook(context, task),
          leading: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: isAudio
                  ? ClayColors.amber.withValues(alpha: 0.25)
                  : ClayColors.softLilac.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(
              child: Icon(
                isAudio ? Icons.headphones_rounded : Icons.auto_stories_rounded,
                color: isAudio ? ClayColors.amberDark : ClayColors.deepPurple,
                size: 22,
              ),
            ),
          ),
          title: Text(
            task.bookTitle,
            style: GoogleFonts.inter(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: ClayColors.textDark,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (task.author != null && task.author!.isNotEmpty)
                Text(
                  task.author!,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: ClayColors.textMuted,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: ClayColors.clayBorder.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      task.format.toUpperCase(),
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: ClayColors.textDark,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: isDiscovered
                          ? ClayColors.mint.withValues(alpha: 0.3)
                          : ClayColors.softLilac.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isDiscovered ? 'Downloads Folder' : 'Downloaded',
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: isDiscovered
                            ? const Color(0xFF2B7A66)
                            : ClayColors.deepPurple,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    task.formattedSize,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: ClayColors.textMuted,
                    ),
                  ),
                  if (dateStr != null) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '• $dateStr',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: ClayColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          trailing: IconButton(
            icon: const Icon(Icons.more_vert_rounded, color: ClayColors.textMuted),
            tooltip: 'Options',
            onPressed: () => _showRemovalDialog(task),
          ),
        ),
      ),
    );
  }

  Widget _buildAllDownloadsEmptyState(bool isScanning) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 28, 22, 26),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFF6F2FD),
            Color(0xFFECE4F8),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.85),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8C7AB8).withValues(alpha: 0.16),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          if (isScanning)
            const Icon(
              Icons.sync_rounded,
              size: 50,
              color: ClayColors.deepPurple,
            )
          else
            const _ClayDisabledDocIcon(),
          const SizedBox(height: 16),
          Text(
            isScanning
                ? 'Scanning Downloads folder...'
                : 'No downloaded books found',
            style: GoogleFonts.inter(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: const Color(0xFF1C142D),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isScanning
                ? 'Looking for supported ebooks and audiobooks on your device.'
                : 'Books downloaded from the library or placed in your device Downloads folder will appear here.',
            style: GoogleFonts.inter(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF342C47),
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
          if (!isScanning) ...[
            const SizedBox(height: 22),
            GestureDetector(
              onTap: _triggerScan,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 13),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFF6B53CE),
                      Color(0xFF4D38AE),
                    ],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.28),
                    width: 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF4D38AE).withValues(alpha: 0.42),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.refresh_rounded,
                      color: Colors.white,
                      size: 19,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Scan Downloads Folder',
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

class _ClayCircleNavButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _ClayCircleNavButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFFFFFFF),
                Color(0xFFF2ECFC),
                Color(0xFFE1D6F6),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.92),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF8C7AB8).withValues(alpha: 0.25),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Icon(icon, color: const Color(0xFF472B7A), size: 20),
        ),
      ),
    );
  }
}

class _ClaySquircleActionButton extends StatelessWidget {
  final bool isLoading;
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  const _ClaySquircleActionButton({
    required this.isLoading,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFFFFFFF),
                Color(0xFFF2ECFC),
                Color(0xFFE1D6F6),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.92),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF8C7AB8).withValues(alpha: 0.25),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Center(
            child: isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: ClayColors.deepPurple,
                    ),
                  )
                : Icon(icon, color: const Color(0xFF472B7A), size: 20),
          ),
        ),
      ),
    );
  }
}

class _ClayDisabledDocIcon extends StatelessWidget {
  const _ClayDisabledDocIcon();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 58,
      height: 58,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            Icons.description_outlined,
            size: 50,
            color: const Color(0xFF8D859B),
            shadows: [
              Shadow(
                color: Colors.black.withValues(alpha: 0.14),
                offset: const Offset(0, 4),
                blurRadius: 6,
              ),
            ],
          ),
          Transform.rotate(
            angle: 0.78,
            child: Container(
              width: 54,
              height: 5.5,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFFF4C5A3),
                    Color(0xFFDF9F78),
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.2),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DownloadsDecorations extends StatelessWidget {
  const _DownloadsDecorations();

  @override
  Widget build(BuildContext context) {
    return const Stack(
      children: [
        Positioned(
          top: 98,
          right: 76,
          child: _FourPointStar(size: 13, color: Color(0xFFE97D6B)),
        ),
        Positioned(
          top: 108,
          right: 12,
          child: _FourPointStar(size: 13, color: Color(0xFFF6CB46)),
        ),
        Positioned(
          top: 446,
          left: 10,
          child: _FourPointStar(size: 11, color: Color(0xFFE97D6B)),
        ),
        Positioned(
          top: 460,
          right: 14,
          child: _FourPointStar(size: 14, color: Color(0xFFF6CB46)),
        ),
        Positioned(
          top: 660,
          left: 12,
          child: _FourPointStar(size: 10, color: Color(0xFFE97D6B)),
        ),
        Positioned(
          top: 664,
          right: 14,
          child: _FourPointStar(size: 13, color: Color(0xFFF6CB46)),
        ),
      ],
    );
  }
}

class _FourPointStar extends StatelessWidget {
  final double size;
  final Color color;

  const _FourPointStar({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _FourPointStarPainter(color: color),
    );
  }
}

class _FourPointStarPainter extends CustomPainter {
  final Color color;

  _FourPointStarPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final path = Path()
      ..moveTo(cx, 0)
      ..quadraticBezierTo(cx, cy, size.width, cy)
      ..quadraticBezierTo(cx, cy, cx, size.height)
      ..quadraticBezierTo(cx, cy, 0, cy)
      ..quadraticBezierTo(cx, cy, cx, 0)
      ..close();

    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _FourPointStarPainter oldDelegate) =>
      oldDelegate.color != color;
}
