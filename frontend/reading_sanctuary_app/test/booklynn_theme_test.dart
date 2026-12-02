import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:reading_sanctuary_app/app/theme/app_theme.dart';
import 'package:reading_sanctuary_app/core/widgets/clay_components.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('shared theme uses the Booklynn palette and rounded display font', () {
    final theme = AppTheme.parchment();
    expect(theme.scaffoldBackgroundColor, ClayColors.background);
    expect(theme.colorScheme.primary, ClayColors.royalLilac);
    expect(theme.colorScheme.onSurface, ClayColors.blackberrySlate);
    expect(theme.textTheme.titleLarge?.fontFamily, 'Nunito');
    expect(theme.cardTheme.elevation, greaterThan(0));
    expect(theme.filledButtonTheme.style?.shape?.resolve({}),
        isA<StadiumBorder>());
    expect(theme.bottomSheetTheme.showDragHandle, isTrue);
  });

  testWidgets('shared theme keeps the primary action and modal interactive',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.parchment(),
      home: Scaffold(
        body: Builder(
            builder: (context) => ClayCard(
                  child: FilledButton(
                    onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      builder: (menu) => Padding(
                        padding: const EdgeInsets.all(16),
                        child: ChoiceChip(
                          label: const Text('Selected duration'),
                          selected: true,
                          onSelected: (_) => Navigator.pop(menu),
                        ),
                      ),
                    ),
                    child: const Text('Open choices'),
                  ),
                )),
      ),
    ));
    await tester.tap(find.text('Open choices'));
    await tester.pumpAndSettle();
    expect(find.text('Selected duration'), findsOneWidget);
    await tester.tap(find.text('Selected duration'));
    await tester.pumpAndSettle();
    expect(find.text('Selected duration'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
