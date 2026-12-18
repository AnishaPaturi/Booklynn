import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class LibraryToolbar extends StatelessWidget {
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final VoidCallback onCreateShelfTap;
  final VoidCallback? onManageTap;
  final VoidCallback? onAddBookTap;
  final String? title;
  final String? subtitle;

  const LibraryToolbar({
    super.key,
    required this.searchController,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onCreateShelfTap,
    this.onManageTap,
    this.onAddBookTap,
    this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final hasTitle = title != null && title!.trim().isNotEmpty;
    final hasSubtitle = subtitle != null && subtitle!.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasTitle) ...[
          Text(
            title!,
            style: GoogleFonts.inter(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1E1532),
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 2),
        ],
        if (hasSubtitle) ...[
          Text(
            subtitle!,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 12.5,
              color: const Color(0xFF3D3450),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),
        ],

        // 3D Clay Action Pills Row
        Row(
          children: [
            if (onManageTap != null) ...[
              Flexible(
                  child: GestureDetector(
                onTap: onManageTap,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFFFFFFFF),
                        Color(0xFFEDE6FA),
                        Color(0xFFE0D5F5),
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
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.tune_rounded,
                            size: 16,
                            color: Color(0xFF472B7A),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Manage',
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF281A45),
                            ),
                          ),
                        ],
                      )),
                ),
              )),
              const SizedBox(width: 6),
            ],
            if (onAddBookTap != null) ...[
              Flexible(
                  child: _ClayPlumActionPill(
                label: 'Add Books',
                onTap: onAddBookTap!,
              )),
              const SizedBox(width: 6),
            ],
            Flexible(
                child: _ClayPlumActionPill(
              label: 'New Shelf',
              onTap: onCreateShelfTap,
            )),
          ],
        ),
        const SizedBox(height: 14),

        // 3D Clay Search Pill
        Container(
          height: 46,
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
                color: const Color(0xFF8C7AB8).withValues(alpha: 0.22),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: TextField(
            controller: searchController,
            onChanged: onSearchChanged,
            style: GoogleFonts.inter(
              fontSize: 13.5,
              color: const Color(0xFF1E1532),
            ),
            decoration: InputDecoration(
              hintText: 'Search shelves or titles...',
              hintStyle: GoogleFonts.inter(
                fontSize: 13.5,
                color: const Color(0xFF473E5C),
                fontWeight: FontWeight.w500,
              ),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: Color(0xFF6B6082),
                size: 20,
              ),
              suffixIcon: searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: Color(0xFF6B6082),
                      ),
                      onPressed: onClearSearch,
                    )
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 11),
            ),
          ),
        ),
      ],
    );
  }
}

class _ClayPlumActionPill extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _ClayPlumActionPill({
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF5A3F97),
              Color(0xFF392366),
            ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.26),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF392366).withValues(alpha: 0.36),
              blurRadius: 12,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.add_rounded, size: 17, color: Colors.white),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            )),
      ),
    );
  }
}
