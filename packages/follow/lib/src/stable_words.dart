import 'package:contracts/contracts.dart';
import 'package:quran_text/quran_text.dart';

/// A recognized word with its search key and, when the model gives token
/// times, the time its first token started (ms from session start; review
/// AUD-04). `null` means the time is not known.
typedef Token = ({String text, SearchKey key, int? atMs});

/// Turns partial and final recognition results into new stable words
/// (docs/tz СЛ-08, 10.4 «Устойчивая часть»).
///
/// A word of a partial result is stable when the last
/// `stableConfirmations` partial results of the segment agree on it; every
/// word of the final result is stable. Each stable word is returned once.
///
/// Partial results of a long segment may cover only its end (docs/tz 10.3).
/// Such results are stitched to the words already taken by their overlap.
final class StableWords {
  /// Creates a tracker.
  StableWords({required Normalizer normalizer, required int confirmations})
      : _normalizer = normalizer,
        _confirmations = confirmations;

  final Normalizer _normalizer;
  final int _confirmations;

  int? _segmentId;
  int _segmentStartMs = 0;

  // End of the audio the segment's earlier results covered: with token
  // times, a word nearer to it than to the taken word of the same text was
  // not heard before, whatever its text (reviews N43.1, T43.1).
  int? _coveredEndMs;
  bool _segmentClosed = false;
  final List<Token> _taken = [];
  final List<({List<Token> tokens, int startMs})> _partials = [];

  /// Returns tokens of [result] that became stable and were not returned
  /// before.
  List<Token> accept(RecognitionResult result) {
    if (result.segmentId != _segmentId) {
      _segmentId = result.segmentId;
      _segmentStartMs = result.audioStartMs;
      _segmentClosed = false;
      _coveredEndMs = null;
      _taken.clear();
      _partials.clear();
    }
    if (_segmentClosed) return const [];

    final tokens = tokenize(result.text, tokens: result.tokens);
    final slid = result.audioStartMs > _segmentStartMs;
    final covered = _coveredEndMs;
    if (covered == null || result.audioEndMs > covered) {
      _coveredEndMs = result.audioEndMs;
    }
    if (result.isFinal) {
      _segmentClosed = true;
      return _take(tokens, slid: slid, coveredEndMs: covered);
    }

    _partials.add((tokens: tokens, startMs: result.audioStartMs));
    if (_partials.length > _confirmations) _partials.removeAt(0);
    if (_partials.length < _confirmations) return const [];

    var stableLength = tokens.length;
    for (final other in _partials.take(_partials.length - 1)) {
      final agreed = _agreedPrefix(
        other.tokens,
        tokens,
        sameWindow: other.startMs == result.audioStartMs,
      );
      if (agreed < stableLength) stableLength = agreed;
    }
    return _take(
      tokens.sublist(0, stableLength),
      slid: slid,
      coveredEndMs: covered,
    );
  }

  /// Splits recognized text by the model's separator, keeping each
  /// non-empty token as recognized next to its key. With the model's
  /// [tokens], every word gets the start time of its first token.
  List<Token> tokenize(String text, {List<AsrToken> tokens = const []}) {
    final parts = [
      for (final part in text.split(_normalizer.wordSeparator))
        if (_normalizer.keyOf(part) case final key when !key.isEmpty)
          (text: part, key: key),
    ];
    final times = _wordTimes(tokens, parts.length);
    return [
      for (final (i, part) in parts.indexed)
        (text: part.text, key: part.key, atMs: times?[i]),
    ];
  }

  /// Start time of every word from the tokens: one token per word, or the
  /// tokens joined and cut at the separator. `null` when they do not give
  /// exactly [count] words, so no time is guessed.
  List<int?>? _wordTimes(List<AsrToken> tokens, int count) {
    if (tokens.isEmpty || tokens.every((t) => t.startMs == null)) return null;
    final separator = _normalizer.wordSeparator;
    final wordTokens = [
      for (final t in tokens)
        if (t.text.replaceAll(separator, '').trim().isNotEmpty) t,
    ];
    // A word-level model: one token per word.
    if (tokens.length == count && wordTokens.length == count) {
      return [for (final t in wordTokens) t.startMs];
    }
    final starts = <int?>[];
    var inWord = false;
    for (final t in tokens) {
      final text = t.text;
      if (text.startsWith(separator) || text.trim().isEmpty) inWord = false;
      final content = text.replaceAll(separator, '').trim();
      if (content.isEmpty) continue;
      if (!inWord) starts.add(t.startMs);
      inWord = !text.endsWith(separator);
    }
    return starts.length == count ? starts : null;
  }

  /// Takes the stable words that are new. When a later result revised a
  /// word already taken (a final result replaces `x` with `b`), the words
  /// from the first change on are taken again, so no heard word is lost
  /// (review AUD-02); what was heard is never replaced by what was
  /// expected.
  List<Token> _take(
    List<Token> stable, {
    required bool slid,
    required int? coveredEndMs,
  }) {
    if (!slid) {
      final common =
          _taken.length < stable.length ? _taken.length : stable.length;
      for (var i = 0; i < common; i++) {
        if (_taken[i].key != stable[i].key) return _revise(stable, i);
      }
    }
    final start = slid ? _overlapEnd(stable, coveredEndMs) : _taken.length;
    if (start >= stable.length) return const [];
    final fresh = stable.sublist(start);
    _taken.addAll(fresh);
    return fresh;
  }

  /// [stable] changed a word already taken at [from]: its tail is aligned
  /// with the taken tail (longest common subsequence), and only its words
  /// with no taken partner are new — a revision never doubles a word that
  /// was already heard, and never drops one that is new.
  List<Token> _revise(List<Token> stable, int from) {
    final old = _taken.sublist(from);
    final now = stable.sublist(from);
    final lcs = List.generate(
      old.length + 1,
      (_) => List<int>.filled(now.length + 1, 0),
    );
    for (var i = old.length - 1; i >= 0; i--) {
      for (var j = now.length - 1; j >= 0; j--) {
        lcs[i][j] = old[i].key == now[j].key
            ? lcs[i + 1][j + 1] + 1
            : (lcs[i + 1][j] > lcs[i][j + 1] ? lcs[i + 1][j] : lcs[i][j + 1]);
      }
    }
    final fresh = <Token>[];
    var i = 0;
    var j = 0;
    while (j < now.length) {
      if (i < old.length && old[i].key == now[j].key) {
        i++;
        j++;
      } else if (i < old.length && lcs[i + 1][j] >= lcs[i][j + 1]) {
        i++;
      } else {
        fresh.add(now[j]);
        j++;
      }
    }
    _taken
      ..removeRange(from, _taken.length)
      ..addAll(now);
    return fresh;
  }

  /// Index in [stable] right after the longest tail of the taken words that
  /// starts [stable]. With no overlap at all every word is new.
  ///
  /// The overlap is a matter of the same sound, not only of the same
  /// letters (reviews N43.1, T43.1): a word of [stable] pairs with a taken
  /// word only when its own start time lies in that word's acoustic range —
  /// nearer to it than to the taken words around it, and nearer to it than
  /// to [coveredEndMs], the end of all audio heard before. A word that
  /// starts later, even inside the overlap, was absent from the earlier
  /// hypothesis and is a new occurrence. Without times on either side the
  /// letters decide, as before. This is the interim rule until the stable
  /// occurrence ids of ADR 0008.
  int _overlapEnd(List<Token> stable, int? coveredEndMs) {
    bool sameSound(int takenIndex, Token token) {
      final at = token.atMs;
      final was = _taken[takenIndex].atMs;
      if (at == null || was == null) {
        return at == null || coveredEndMs == null || at < coveredEndMs;
      }
      final before = takenIndex > 0 ? _taken[takenIndex - 1].atMs : null;
      final after = takenIndex + 1 < _taken.length
          ? _taken[takenIndex + 1].atMs
          : coveredEndMs;
      // Midpoints, compared doubled to stay in integers.
      if (before != null && 2 * at < before + was) return false;
      if (after != null && 2 * at >= was + after) return false;
      return true;
    }

    final longest =
        _taken.length < stable.length ? _taken.length : stable.length;
    for (var k = longest; k > 0; k--) {
      var same = true;
      for (var t = 0; t < k && same; t++) {
        final takenIndex = _taken.length - k + t;
        same = _taken[takenIndex].key == stable[t].key &&
            sameSound(takenIndex, stable[t]);
      }
      if (same) return k;
    }
    return 0;
  }

  /// Number of leading words of [current] that [previous] also has. For
  /// results of the same audio window this is the common prefix; when the
  /// window slid, the start of [current] is first aligned somewhere inside
  /// [previous], because the window dropped words at the front.
  static int _agreedPrefix(
    List<Token> previous,
    List<Token> current, {
    required bool sameWindow,
  }) {
    var best = 0;
    final offsets = sameWindow ? 1 : previous.length;
    for (var offset = 0; offset < offsets; offset++) {
      var n = 0;
      while (offset + n < previous.length &&
          n < current.length &&
          previous[offset + n].key == current[n].key) {
        n++;
      }
      if (n > best) best = n;
    }
    return best;
  }
}
