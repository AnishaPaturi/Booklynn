import 'package:flutter/material.dart';
import 'clay_components.dart';

/// Lightweight static placeholders avoid animation work during startup.
class LibraryLoadingSkeleton extends StatelessWidget {
  const LibraryLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tint = ClayColors.primaryPurple.withOpacity(dark ? .24 : .12);
    return Semantics(
      label: 'Loading books',
      liveRegion: true,
      child: ExcludeSemantics(
        child: GridView.builder(
          padding: const EdgeInsets.all(20),
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 150,
            mainAxisSpacing: 20,
            crossAxisSpacing: 16,
            childAspectRatio: .60,
          ),
          itemCount: 8,
          itemBuilder: (context, index) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: tint,
                    borderRadius: BorderRadius.circular(12),
                    border: Border(
                      left: BorderSide(
                        color: ClayColors.primaryPurple.withOpacity(.22),
                        width: 5,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Container(height: 10, decoration: BoxDecoration(
                color: tint, borderRadius: BorderRadius.circular(5))),
              const SizedBox(height: 6),
              FractionallySizedBox(widthFactor: .65, child: Container(
                height: 8, decoration: BoxDecoration(
                  color: tint, borderRadius: BorderRadius.circular(4)))),
            ],
          ),
        ),
      ),
    );
  }
}
