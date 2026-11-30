import 'package:flutter_test/flutter_test.dart';
import 'package:sudur/ui/more/view_models/report_view_model.dart';

import '../../../test_helpers/fake_app_user_repository.dart';
import '../../read/read_test_helpers.dart';

void main() {
  test('with diagnostics the file goes; without, only the text and no file '
      '(review F40.1)', () async {
    final user = FakeAppUserRepository();
    final device = FakeDevice();
    final viewModel = ReportViewModel(user, device, failure: 'StateError');
    expect(viewModel.withDiagnostics, isTrue);
    await viewModel.send('text');
    expect(user.reports, [true]);
    expect(user.reportedFailures, ['StateError']);

    viewModel.setWithDiagnostics(value: false);
    await viewModel.send('text');
    expect(user.reports, [true], reason: 'no diagnostics file at all');
    expect(device.shared, ['text']);
    expect(viewModel.failed, isFalse);
  });
}
