import 'package:flutter_test/flutter_test.dart';
import 'package:sudur/data/models/failure_reason.dart';

void main() {
  test('DEC01 R40 unknown exception does not export arbitrary payload', () {
    expect(
      technicalReason(StateError('private-sentinel')),
      isNot(contains('private-sentinel')),
    );
  });
}
