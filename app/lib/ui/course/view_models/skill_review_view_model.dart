import 'package:contracts/contracts.dart';
import 'package:flutter/foundation.dart';
import 'package:sudur/data/models/reading_models.dart';
import 'package:sudur/data/repositories/app_user_repository.dart';

// The class names keep the view model easy to scan.
// ignore_for_file: unnecessary_type_name_in_constructor

/// A skill of the course due today (УЧ-05): the person says how it went
/// and the skill unit is rated in the plan (3.4). A mini-check with tasks
/// needs lesson content that is not written yet (TODO_CONTENT).
final class SkillReviewViewModel extends ChangeNotifier {
  /// Creates the view model for the skill unit [unitId].
  SkillReviewViewModel(
    this._repository,
    this.unitId, {
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    _startedAt = _now();
  }

  final AppUserRepository _repository;
  final DateTime Function() _now;
  late final DateTime _startedAt;

  /// The skill unit reviewed.
  final String unitId;

  /// The answer is being written.
  bool get saving => _saving;
  var _saving = false;

  /// Written: the screen returns to «Сегодня».
  bool get done => _done;
  var _done = false;

  /// The answer could not be written; it may be given again.
  bool get failed => _failed;
  var _failed = false;

  /// «Вспомнил / С трудом / Не вспомнил».
  Future<void> answer(SelfCheckAnswer answer) async {
    if (_saving || _done) return;
    _saving = true;
    _failed = false;
    notifyListeners();
    final written = await _repository.recordSkillReview(
      unitId,
      answer,
      startedAt: _startedAt,
    );
    _saving = false;
    _done = written is Ok<void>;
    _failed = !_done;
    notifyListeners();
  }
}
