import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';

class HeroReadingBanner extends ConsumerWidget {
  final DateTime? currentTime;
  final String? customUserName;

  const HeroReadingBanner({
    super.key,
    this.currentTime,
    this.customUserName,
  });

  /// Computes time-based greeting:
  /// 5:00 - 11:59 -> "Good morning"
  /// 12:00 - 16:59 -> "Good afternoon"
  /// 17:00 - 4:59 -> "Good evening"
  static String getGreeting([DateTime? time]) {
    final hour = (time ?? DateTime.now()).hour;
    if (hour >= 5 && hour < 12) {
      return 'Good morning';
    } else if (hour >= 12 && hour < 17) {
      return 'Good afternoon';
    } else {
      return 'Good evening';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resolvedDisplayName = ref.watch(userDisplayNameProvider);
    final userName =
        (customUserName != null && customUserName!.trim().isNotEmpty)
            ? customUserName!.trim()
            : resolvedDisplayName;

    final greeting = getGreeting(currentTime);
    final bannerAsset = ref.watch(userBannerAssetProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final bannerWidth = constraints.maxWidth;
        final pixelRatio = MediaQuery.devicePixelRatioOf(context);
        final decodeWidth = bannerWidth.isFinite
            ? (bannerWidth * pixelRatio).ceil().clamp(1, 4096).toInt()
            : null;
        final titleFontSize = (bannerWidth * 0.046).clamp(14.0, 34.0);
        final subtitleFontSize = (bannerWidth * 0.030).clamp(10.0, 20.0);
        final starSize = (bannerWidth * 0.045).clamp(14.0, 24.0);
        final spacing = (bannerWidth * 0.012).clamp(2.0, 6.0);

        return Align(
          alignment: Alignment.topCenter,
          heightFactor: 1,
          child: GestureDetector(
            onTap: () {
              final router = GoRouter.maybeOf(context);
              if (router == null) return;
              final books = ref.read(booksProvider).valueOrNull ?? [];
              final activeBook = books
                  .where((b) => b.status == ReadingStatus.currentlyReading)
                  .firstOrNull;
              if (activeBook != null) {
                router.push('/book/${activeBook.id}');
              } else {
                router.go('/reading');
              }
            },
            child: Container(
              width: bannerWidth,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.55),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF7B63B5).withValues(alpha: 0.34),
                    blurRadius: 22,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Image.asset(
                    bannerAsset,
                    fit: BoxFit.fitWidth,
                    cacheWidth: decodeWidth,
                    filterQuality: FilterQuality.medium,
                    excludeFromSemantics: true,
                    width: double.infinity,
                  ),

                  // Dynamic Greeting & Subtitle
                  Positioned(
                    left: bannerWidth * 0.40,
                    right: bannerWidth * 0.19,
                    top: 0,
                    bottom: bannerWidth * 0.04,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '$greeting, $userName!',
                                    style: TextStyle(
                                      color: const Color(0xFF23173D),
                                      fontSize: titleFontSize,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.3,
                                    ),
                                    maxLines: 1,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Image.asset(
                                'assets/images/dashboard/star_mascot.png',
                                width: starSize,
                                height: starSize,
                                cacheWidth: (starSize * pixelRatio).ceil(),
                                errorBuilder: (_, __, ___) => const Text(
                                  '⭐',
                                  style: TextStyle(fontSize: 16),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: spacing),
                          Text(
                            DateFormat('EEEE, d MMMM y')
                                .format(currentTime ?? DateTime.now()),
                            style: TextStyle(
                              color: const Color(0xFF47376B),
                              fontSize:
                                  (subtitleFontSize * 0.95).clamp(9.5, 16.0),
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          SizedBox(height: spacing * 0.5),
                          Text(
                            "Let's read some books today!",
                            style: TextStyle(
                              color: const Color(0xFF2D204B),
                              fontSize: subtitleFontSize,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
