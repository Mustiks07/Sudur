import 'package:flutter_test/flutter_test.dart';
import 'package:sudur/routing/app_router.dart';

import '../test_helpers/fake_app_user_repository.dart';

// Review N48.1: in release mode Г a review reading goes to self-check
// before any text is shown — from «Сегодня», «Повторить сейчас» and
// exercises alike; reading with support chosen on purpose stays.
void main() {
  final read = Uri.parse('/read?from=78:1:1&to=78:5:3&step=s1');

  test('N48.1: mode Г sends a review reading to self-check', () async {
    final user = FakeAppUserRepository()..voiceReview = false;
    expect(
      await readRedirect(user, read),
      '/self?from=78%3A1%3A1&to=78%3A5%3A3&step=s1',
    );
    // An exercise in «test myself» too.
    expect(
      await readRedirect(
        user,
        Uri.parse('/read?from=78:1:1&to=78:1:3&mode=test'),
      ),
      startsWith('/self?'),
    );
  });

  test('N48.1: reading with support chosen on purpose stays', () async {
    final user = FakeAppUserRepository()..voiceReview = false;
    expect(
      await readRedirect(
        user,
        Uri.parse('/read?from=78:1:1&to=78:1:3&mode=supported'),
      ),
      isNull,
    );
  });

  test('an evaluated model keeps voice review', () async {
    expect(await readRedirect(FakeAppUserRepository(), read), isNull);
  });
}
