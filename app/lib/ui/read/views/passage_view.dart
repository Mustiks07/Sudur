import 'package:contracts/contracts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mushaf_view/mushaf_view.dart';
import 'package:sudur/data/models/reading_models.dart';
import 'package:sudur/l10n/app_localizations.dart';
import 'package:sudur/ui/core/theme/app_tokens.dart';

// Views of a passage shared by reading, review and self-check.

/// Temporary plain text view from the canon, for places without page
/// layout (ADR 0002): words in reading order, hidden ones drawn with a
/// transparent colour so nothing moves when they appear.
final class PassageTextView extends StatelessWidget {
  /// Creates the view.
  const new({
    required this.passage,
    required this.states,
    this.letterHints = const {},
    super.key,
  });

  /// The passage.

  final ReadingPassage passage;

  /// State of each word; a word without one is drawn normally.
  final Map<WordKey, MushafWordState> states;

  /// Hidden words whose first letter was given as a hint (ЭЧ-04).
  final Set<WordKey> letterHints;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ListView(
      key: const ValueKey('read-text-view'),
      padding: const EdgeInsets.all(AppSpacing.large),
      children: [
        Text(
          l10n.readTextView,
          style: theme.textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.medium),
        for (final ayah in passage.ayahs)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.medium),
            child: Wrap(
              textDirection: TextDirection.rtl,
              spacing: AppSpacing.small,
              runSpacing: AppSpacing.small,
              children: [
                for (final word in ayah.words)
                  if (letterHints.contains(word.key))
                    // First letter of the canonical word, the rest still
                    // transparent: the layout does not move. A screen
                    // reader gets the shown letter only (review N33.3).
                    Semantics(
                      container: true,
                      label: word.text.characters.first,
                      excludeSemantics: true,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: word.text.characters.first,
                              style: TextStyle(
                                color: theme.colorScheme.secondary,
                              ),
                            ),
                            TextSpan(
                              text: word.text.characters.skip(1).string,
                              style: const TextStyle(color: Colors.transparent),
                            ),
                          ],
                        ),
                        key: ValueKey('read-word-${word.key}'),
                        textDirection: TextDirection.rtl,
                        style: theme.textTheme.headlineSmall,
                      ),
                    )
                  else
                    // A hidden word stays hidden from a screen reader too.
                    ExcludeSemantics(
                      excluding: states[word.key] == MushafWordState.hidden,
                      child: Text(
                        word.text,
                        key: ValueKey('read-word-${word.key}'),
                        textDirection: TextDirection.rtl,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: _colorOf(theme.colorScheme, states[word.key]),
                          decoration:
                              states[word.key] == MushafWordState.current
                              ? TextDecoration.underline
                              : null,
                        ),
                      ),
                    ),
                Text(
                  '(${ayah.ayah})',
                  style: theme.textTheme.bodyMedium,
                  textDirection: TextDirection.ltr,
                ),
              ],
            ),
          ),
      ],
    );
  }

  static Color _colorOf(ColorScheme colors, MushafWordState? state) =>
      switch (state) {
        MushafWordState.hidden => Colors.transparent,
        MushafWordState.current => colors.primary,
        MushafWordState.possibleError => colors.tertiary,
        MushafWordState.error => colors.error,
        MushafWordState.corrected => colors.secondary,
        MushafWordState.notHeard => colors.outline,
        MushafWordState.revealedByHint => colors.secondary,
        MushafWordState.correct ||
        MushafWordState.normal ||
        null => colors.onSurface,
      };
}

/// The passage on its mushaf pages; words outside it stay visible.
final class PassagePagesView extends StatelessWidget {
  /// Creates the view.
  const new({required this.passage, required this.states, super.key});

  /// The passage.

  final ReadingPassage passage;

  /// State of each word; a word without one is drawn normally.
  final Map<WordKey, MushafWordState> states;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Checked by the caller: this view is used only with pages.
    final pages = passage.pages!;
    // Words outside the passage stay visible on its pages.
    final keys = <WordKey>[
      for (final page in pages)
        for (final line in page.lines)
          for (final fragment in line.fragments) ?fragment.wordKey,
    ];
    final shown = <WordKey, MushafWordState>{
      for (final key in keys) key: states[key] ?? MushafWordState.normal,
    };
    final first = pages.indexWhere(
      (page) => page.lines.any(
        (line) => line.fragments.any((f) => f.wordKey == passage.from),
      ),
    );
    return PageView(
      controller: PageController(initialPage: first < 0 ? 0 : first),
      children: [
        for (final page in pages)
          RepaintBoundary(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.medium,
              ),
              child: MushafPage(
                data: page,
                fontFamily: passage.fontFamilies[page.pageNumber] ?? '',
                wordStates: shown,
                // An ayah with a hidden word is not read out (N33.3).
                semanticsLabelBuilder: (ayah) => ayah.textHidden
                    ? l10n.mushafAyahHiddenSemantics(ayah.surah, ayah.ayah)
                    : l10n.mushafAyahSemantics(
                        ayah.surah,
                        ayah.ayah,
                        ayah.canonicalText,
                      ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Over a mushaf page the word cannot be cut: the first letters given as
/// hints are shown above the page, from the canonical words.
final class PassageLetterHints extends StatelessWidget {
  /// Creates the row.
  const new({required this.passage, required this.words, super.key});

  /// The passage.
  final ReadingPassage passage;

  /// Words whose first letter is given.
  final Set<WordKey> words;

  @override
  Widget build(BuildContext context) => Padding(
    key: const ValueKey('read-letter-hints'),
    padding: const EdgeInsets.all(AppSpacing.small),
    child: Wrap(
      spacing: AppSpacing.small,
      children: [
        for (final ayah in passage.ayahs)
          for (final word in ayah.words)
            if (words.contains(word.key))
              Chip(
                label: Text(
                  word.text.characters.first,
                  textDirection: TextDirection.rtl,
                ),
              ),
      ],
    ),
  );
}
