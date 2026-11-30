import 'package:flutter/foundation.dart';

/// Tells every screen that the user's data was replaced as a whole — by an
/// import or by «Удалить всё» — so that none keeps showing old units, plans
/// or progress (review F29.4).
final class UserDataChanges extends ChangeNotifier {
  /// Announces that the stored data is now different.
  void replaced() => notifyListeners();
}
