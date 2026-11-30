import 'package:contracts/contracts.dart';
import 'package:flutter/foundation.dart';
import 'package:lessons/lessons.dart';
import 'package:sudur/data/repositories/course_repository.dart';

// The class names keep the view models easy to scan.
// ignore_for_file: unnecessary_type_name_in_constructor

/// The course path (docs/tz 13.9).
final class CourseViewModel extends ChangeNotifier {
  /// Creates the view model.
  CourseViewModel(this._repository);

  final CourseRepository _repository;

  /// The course; `null` while loading or after an error.
  CourseData? get data => _data;
  CourseData? _data;

  /// Whether loading failed.
  bool get failed => _failed;
  var _failed = false;

  /// Loads the installed stages and the progress.
  Future<void> load() async {
    switch (await _repository.load()) {
      case Ok(:final value):
        _data = value;
        _failed = false;
      case Error():
        _failed = true;
    }
    notifyListeners();
  }
}

/// One lesson played by [LessonEngine] (docs/tz 13.10).
final class LessonViewModel extends ChangeNotifier {
  /// Creates the view model.
  LessonViewModel(this._repository, this._engine);

  final CourseRepository _repository;
  final LessonEngine _engine;
  String _contentVersion = '';

  /// The run; `null` before the start or after an error.
  LessonRun? get run => _run;
  LessonRun? _run;

  /// Result of the last answered step: feedback without penalty (13.10).
  StepResult? get lastResult => _lastResult;
  StepResult? _lastResult;

  /// Whether the lesson could not be started.
  bool get failed => _failed;
  var _failed = false;

  /// The next lesson of the course (13.9), for a lesson step of «Сегодня»
  /// (review F38.2): the one in progress, else the first available.
  Future<void> startNext(CourseData? course) async {
    final next = course?.next;
    if (course == null || next == null) {
      _failed = true;
      notifyListeners();
      return;
    }
    await start(course, next.id);
  }

  /// Starts [lessonId] of [course].
  Future<void> start(CourseData course, String lessonId) async {
    final lesson = course.lesson(lessonId);
    final state = course.states[lessonId];
    if (lesson == null || state == null) {
      _failed = true;
      notifyListeners();
      return;
    }
    final contentVersion = course.packages
        .firstWhere((p) => p.lessons.contains(lesson))
        .version;
    _contentVersion = contentVersion;
    // A lesson begun goes on from its saved step (review F38.1); if its
    // package changed since, the engine starts it over.
    final saved = course.progress[lessonId];
    final begun =
        saved != null &&
        (state == LessonState.inProgress ||
            state == LessonState.quiz ||
            state == LessonState.failed);
    final run = begun
        ? _engine.resume(lesson, saved, contentVersion: contentVersion)
        : _engine.start(lesson, state);
    switch (run) {
      case Ok(:final value):
        _run = value;
      case Error():
        _failed = true;
    }
    notifyListeners();
  }

  /// Answers the current step; progress and skills are written (11.2).
  Future<void> answer(StepAnswer answer) async {
    final run = _run;
    // One answer at a time: a second tap waits for the first (F38.3).
    if (run == null || _saving) return;
    switch (_engine.answer(run, answer)) {
      case Ok(:final value):
        _saving = true;
        _saveFailed = false;
        notifyListeners();
        final recorded = await _repository.record(
          value.events,
          _engine.progress(value.run, contentVersion: _contentVersion),
        );
        _saving = false;
        // The lesson moves on only once its progress is stored; a failed
        // write never shows «passed» or skills that were not created.
        if (recorded case Ok()) {
          _run = value.run;
          _lastResult = value.events
              .whereType<LessonStepCompleted>()
              .lastOrNull
              ?.result;
        } else {
          _saveFailed = true;
        }
      case Error():
        _failed = true;
    }
    notifyListeners();
  }

  /// An answer is being written.
  bool get saving => _saving;
  var _saving = false;

  /// The last answer could not be written; the step stays to answer again.
  bool get saveFailed => _saveFailed;
  var _saveFailed = false;

  /// «Повторим трудное» after a failed mini-check (13.10).
  void retry() {
    final run = _run;
    if (run == null) return;
    if (_engine.retry(run) case Ok(:final value)) {
      _run = value;
      _lastResult = null;
      notifyListeners();
    }
  }
}
