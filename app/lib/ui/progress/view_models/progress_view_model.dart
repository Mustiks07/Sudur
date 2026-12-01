import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/foundation.dart';
import 'package:sudur/config/e01_config.dart';
import 'package:sudur/data/models/reading_models.dart';
import 'package:sudur/data/repositories/app_user_repository.dart';
import 'package:sudur/data/repositories/user_data_changes.dart';
import 'package:sudur/data/services/device_service.dart';
import 'package:sudur/data/services/notification_service.dart';

// The class names keep the view models easy to scan.
// ignore_for_file: unnecessary_type_name_in_constructor

/// «Прогресс» (docs/tz 13.12): memory state of every surah in the plan.
final class ProgressViewModel extends ChangeNotifier {
  /// Creates the view model.
  ProgressViewModel(this._repository, {this._changes}) {
    _changes?.addListener(_onDataReplaced);
  }

  final AppUserRepository _repository;
  final UserDataChanges? _changes;

  void _onDataReplaced() => unawaited(load());

  @override
  void dispose() {
    _changes?.removeListener(_onDataReplaced);
    super.dispose();
  }

  /// Surahs in the plan; `null` while loading.
  List<SurahProgress>? get surahs => _surahs;
  List<SurahProgress>? _surahs;

  /// Whether loading failed.
  bool get failed => _failed;
  var _failed = false;

  /// The surah [number], if it is in the plan.
  SurahProgress? surah(int number) =>
      _surahs?.where((s) => s.surah == number).firstOrNull;

  /// Loads the progress.
  Future<void> load() async {
    switch (await _repository.loadProgress()) {
      case Ok(:final value):
        _surahs = value;
        _failed = false;
      case Error():
        _failed = true;
    }
    notifyListeners();
  }
}

/// Reminder settings (docs/tz 11.8, 13.14); the repository schedules them.
final class RemindersViewModel extends ChangeNotifier {
  /// Creates the view model.
  RemindersViewModel(
    this._repository,
    this._notifications,
    this._device,
    this._config,
  );

  final AppUserRepository _repository;
  final NotificationService _notifications;
  final DeviceService _device;
  final E01Config _config;

  /// Reminder times, minutes after midnight.
  List<int> get times => _times;
  List<int> _times = const [];

  /// Whether another time can be added (at most `maxRemindersPerDay`).
  bool get canAdd => _times.length < _config.maxRemindersPerDay;

  /// How many days ahead reminders are scheduled (`reminderDaysAhead`): they
  /// are renewed when the app is opened, so the screen says so instead of
  /// promising them for ever (review N39.1).
  int get daysAhead => _config.reminderDaysAhead;

  /// Whether the phone refused to show reminders.
  bool get blocked => _blocked;
  var _blocked = false;

  /// Loads the saved times.
  Future<void> load() async {
    if (await _repository.loadReminders() case Ok(:final value)) {
      _times = value;
    }
    await _readFailing();
    notifyListeners();
  }

  /// The times are saved but the phone did not take the reminders: none
  /// will come until that changes (review F39.3).
  bool get failing => _failing;
  var _failing = false;

  Future<void> _readFailing() async {
    if (await _repository.remindersFailing() case Ok(:final value)) {
      _failing = value && _times.isNotEmpty;
    }
  }

  /// Adds a time; the phone is asked to allow reminders first.
  Future<void> add(int minuteOfDay) async {
    // An error asking counts as not allowed: the screen offers settings.
    _blocked = switch (await _notifications.requestPermission()) {
      Ok(:final value) => !value,
      Error() => true,
    };
    await _save([..._times, minuteOfDay]);
  }

  /// Removes a time; with none left reminders are off.
  Future<void> remove(int minuteOfDay) =>
      _save([..._times.where((t) => t != minuteOfDay)]);

  /// Opens the phone settings of the app to allow reminders.
  Future<void> openSettings() => _device.openAppSettings();

  Future<void> _save(List<int> times) async {
    if (await _repository.saveReminders(times) case Ok(:final value)) {
      _times = value;
    }
    await _readFailing();
    notifyListeners();
  }
}
