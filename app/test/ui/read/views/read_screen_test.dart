import 'package:contracts/contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sudur/data/models/reading_models.dart';
import 'package:sudur/l10n/app_localizations.dart';
import 'package:sudur/ui/read/view_models/read_view_model.dart';
import 'package:sudur/ui/read/views/read_screen.dart';

import '../../../test_helpers/fake_app_user_repository.dart';
import '../../reading/test_helpers.dart';
import '../read_test_helpers.dart';

void main() {
  late FakeReadingRepository reading;
  late FakeAppUserRepository user;
  late ManualPrototypeSessionFactory sessions;

  setUp(() {
    reading = FakeReadingRepository();
    user = FakeAppUserRepository();
    sessions = ManualPrototypeSessionFactory();
  });

  Future<ReadViewModel> pump(WidgetTester tester, {bool? popped}) async {
    final viewModel = ReadViewModel(
      reading: reading,
      user: user,
      sessionFactory: sessions,
      device: FakeDevice(),
    );
    await viewModel.open(from: w1, to: w3, stepId: 'step-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => FilledButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<Object?>(
                builder: (_) => ChangeNotifierProvider.value(
                  value: viewModel,
                  child: const ReadScreen(),
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return viewModel;
  }

  testWidgets('a passage without layout is shown as text; hidden words keep '
      'their place', (tester) async {
    await pump(tester);

    expect(find.byKey(const ValueKey('read-text-view')), findsOneWidget);
    expect(find.text('Сура 2, аяты 255–255'), findsOneWidget);
    final hidden = tester.widget<Text>(find.text('test-2'));
    expect(hidden.style?.color, Colors.transparent);
    expect(find.text('Начинайте читать'), findsOneWidget);
    expect(find.byKey(const ValueKey('read-mode')), findsOneWidget);
  });

  testWidgets('QA7 / AUD-01: a model not evaluated offers no strict '
      'behavior and no hidden text, and says mistakes are not marked', (
    tester,
  ) async {
    reading.release = ReleaseGate.closed;
    await pump(tester);

    expect(find.byKey(const ValueKey('read-mode')), findsNothing);
    expect(find.text('Строгий режим'), findsNothing);
    expect(find.byKey(const ValueKey('read-experiment')), findsNothing);
    expect(
      find.text(
        'Ошибки пока не отмечаются: проверка ошибок ещё не прошла оценку. '
        'Проверьте себя сами.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('QA7 / AUD-01: the development build marks the experiment', (
    tester,
  ) async {
    reading.release = const ReleaseGate(
      mode: ReleaseMode.d,
      experimental: true,
    );
    await pump(tester);

    expect(find.byKey(const ValueKey('read-experiment')), findsOneWidget);
    expect(find.byKey(const ValueKey('read-mode')), findsOneWidget);
  });

  testWidgets('review lists events; I disagree marks one disputed', (
    tester,
  ) async {
    final viewModel = await pump(tester);
    await tester.tap(find.byKey(const ValueKey('read-start')));
    await tester.pumpAndSettle();
    sessions.session.emit(
      check('c1', w2, kind: CheckKind.omission, state: CheckState.confirmed),
    );
    await tester.tap(find.byKey(const ValueKey('read-finish')));
    await tester.pump();
    sessions.session.emit(finishedEvent());
    await tester.pumpAndSettle();

    expect(viewModel.clean, isFalse);
    expect(find.byKey(const ValueKey('review-clean')), findsNothing);
    expect(
      find.text('2:255:2 · пропущено слово · подтверждено'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('review-event-c1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('review-dispute-c1')));
    await tester.pumpAndSettle();

    expect(user.disputed, [('stored-c1', 'unit-1')]);
    expect(find.text('2:255:2 · пропущено слово · оспорено'), findsOneWidget);
  });

  testWidgets('AUD-13: the reader reaching a hidden word neither shows it '
      'nor reads it out to a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    final viewModel = await pump(tester);
    await viewModel.start();
    sessions.session.emit(at(w2));
    await tester.pump();
    final hidden = tester.widget<Text>(find.text('test-2'));
    expect(hidden.style?.color, Colors.transparent);
    expect(find.bySemanticsLabel(RegExp('test-2')), findsNothing);
    expect(find.bySemanticsLabel(RegExp('test-1')), findsWidgets);
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
    viewModel.dispose();
  });

  testWidgets('N33.3: a first-letter hint gives a screen reader the shown '
      'letter only, not the whole word', (tester) async {
    final semantics = tester.ensureSemantics();
    final viewModel = await pump(tester);
    await viewModel.start();
    sessions.session.emit(
      const HintGiven(
        sessionId: 's',
        atMs: 10,
        kind: HintKind.firstLetter,
        wordKey: w2,
      ),
    );
    await tester.pump();
    expect(find.bySemanticsLabel(RegExp('test-2')), findsNothing);
    expect(find.bySemanticsLabel('t'), findsOneWidget);
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
    viewModel.dispose();
  });

  testWidgets('modelMissing offers download and reading without voice', (
    tester,
  ) async {
    reading.voice = false;
    await pump(tester);

    expect(find.text('Модель не скачана'), findsOneWidget);
    expect(find.text('Без голоса'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('read-download')));
    await tester.pumpAndSettle();
    expect(find.text('Начинайте читать'), findsOneWidget);
  });

  testWidgets('pause dims the page; finish writes and returns', (tester) async {
    final viewModel = await pump(tester);
    await tester.tap(find.byKey(const ValueKey('read-start')));
    await tester.pumpAndSettle();
    expect(viewModel.state, ReadState.listening);

    await viewModel.pause();
    await tester.pump();
    expect(find.text('Пауза'), findsWidgets);
    await viewModel.resume();
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('read-finish')));
    await tester.pump();
    sessions.session.emit(finishedEvent());
    await tester.pumpAndSettle();

    expect(user.readings, hasLength(1));
    expect(find.byKey(const ValueKey('review')), findsOneWidget);
    expect(find.byKey(const ValueKey('review-clean')), findsOneWidget);
    expect(find.text('Самостоятельно: 3'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('review-next')));
    await tester.pumpAndSettle();
    expect(find.byType(ReadScreen), findsNothing, reason: 'returned to Today');
  });

  testWidgets('T48.2: a model not evaluated gives a neutral review and no '
      'verdict to the step', (tester) async {
    reading.release = ReleaseGate.closed;
    final viewModel = await pump(tester);
    await tester.tap(find.byKey(const ValueKey('read-start')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('read-finish')));
    await tester.pump();
    sessions.session.emit(finishedEvent());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('review-clean')), findsNothing);
    expect(find.byKey(const ValueKey('review-not-rated')), findsOneWidget);
    expect(viewModel.outcome, ReadOutcome.voiceUnchecked);
  });
}
