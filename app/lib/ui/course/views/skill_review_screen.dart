import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sudur/data/models/reading_models.dart';
import 'package:sudur/l10n/app_localizations.dart';
import 'package:sudur/ui/core/theme/app_tokens.dart';
import 'package:sudur/ui/course/view_models/skill_review_view_model.dart';

// Keep the constructor spelling consistent with the rest of the application.
// ignore_for_file: unnecessary_type_name_in_constructor

/// «Повторение навыка» from «Сегодня» (УЧ-05): returns `true` once the
/// answer is written, so the step of «Сегодня» is done.
final class SkillReviewScreen extends StatefulWidget {
  /// Creates the screen.
  const SkillReviewScreen({super.key});

  @override
  State<SkillReviewScreen> createState() => _SkillReviewScreenState();
}

final class _SkillReviewScreenState extends State<SkillReviewScreen> {
  late final SkillReviewViewModel _viewModel = context
      .read<SkillReviewViewModel>();
  var _closed = false;

  @override
  void initState() {
    super.initState();
    _viewModel.addListener(_onChange);
  }

  void _onChange() {
    if (_viewModel.done && !_closed && mounted) {
      _closed = true;
      Navigator.of(context).pop(true);
    }
  }

  @override
  void dispose() {
    _viewModel.removeListener(_onChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text(l10n.skillReviewTitle)),
        body: Padding(
          padding: const EdgeInsets.all(AppSpacing.large),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(l10n.skillReviewPrompt, textAlign: TextAlign.center),
              const SizedBox(height: AppSpacing.large),
              if (_viewModel.failed)
                Text(
                  l10n.selfSaveFailed,
                  key: const ValueKey('skill-save-failed'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (_viewModel.saving)
                const CircularProgressIndicator()
              else
                for (final (key, answer, label) in [
                  (
                    'skill-remembered',
                    SelfCheckAnswer.remembered,
                    l10n.selfRemembered,
                  ),
                  (
                    'skill-difficulty',
                    SelfCheckAnswer.withDifficulty,
                    l10n.selfDifficulty,
                  ),
                  (
                    'skill-forgotten',
                    SelfCheckAnswer.forgotten,
                    l10n.selfForgot,
                  ),
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.small),
                    child: FilledButton.tonal(
                      key: ValueKey(key),
                      onPressed: () => _viewModel.answer(answer),
                      child: Text(label),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
