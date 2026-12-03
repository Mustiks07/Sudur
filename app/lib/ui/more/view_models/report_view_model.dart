import 'package:contracts/contracts.dart';
import 'package:flutter/foundation.dart';
import 'package:sudur/data/repositories/app_user_repository.dart';
import 'package:sudur/data/services/device_service.dart';

// The class names keep the view model easy to scan.
// ignore_for_file: unnecessary_type_name_in_constructor

/// «Сообщить о проблеме» (docs/tz 13.14, Б-02).
final class ReportViewModel extends ChangeNotifier {
  /// Creates the view model.
  ReportViewModel(this._repository, this._device, {this.failure});

  final AppUserRepository _repository;
  final DeviceService _device;

  /// Technical reason of the error screen the report was opened from.
  final String? failure;

  /// Whether the diagnostics file is attached.
  bool get withDiagnostics => _withDiagnostics;
  var _withDiagnostics = true;

  /// Whether the last sending failed.
  bool get failed => _failed;
  var _failed = false;

  /// Turns the diagnostics on or off.
  void setWithDiagnostics({required bool value}) {
    _withDiagnostics = value;
    notifyListeners();
  }

  /// Opens the share sheet with the report: with diagnostics, the file of
  /// counts; without, only [text] — no file at all (review F40.1).
  Future<void> send(String text) async {
    if (_withDiagnostics) {
      final sent = await _repository.reportProblem(
        withDiagnostics: true,
        failure: failure,
      );
      _failed = sent is Error<void>;
    } else {
      await _device.shareText(text);
      _failed = false;
    }
    notifyListeners();
  }
}
