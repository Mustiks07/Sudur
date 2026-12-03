import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mushaf_view/mushaf_view.dart';
import 'package:sudur/l10n/app_localizations.dart';
import 'package:sudur/ui/read/views/passage_view.dart';

import '../read_test_helpers.dart';

void main() {
  testWidgets('DEC01 QA3 first-letter hint does not speak the whole word', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ru'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: PassageTextView(
              passage: testPassage(),
              states: {
                w1: MushafWordState.hidden,
                w2: MushafWordState.hidden,
                w3: MushafWordState.hidden,
              },
              letterHints: {w2},
            ),
          ),
        ),
      );
      await tester.pump();
      final node = tester.getSemantics(find.byKey(ValueKey('read-word-$w2')));
      expect(node.toStringDeep(), isNot(contains('test-2')));
    } finally {
      semantics.dispose();
    }
  });
}
