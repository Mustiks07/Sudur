import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Review F29.3 (Q21): the microphone purpose string goes through iOS
// localization. Every app language has its InfoPlist.strings in the
// Xcode project; Russian is written, the others wait for a translator
// and fall back to the Russian text of Info.plist meanwhile.
void main() {
  const languages = ['ru', 'kk', 'uz', 'en'];
  final project = File('ios/Runner.xcodeproj/project.pbxproj')
      .readAsStringSync();
  final plist = File('ios/Runner/Info.plist').readAsStringSync();

  test('Q21 / F29.3: each language has InfoPlist.strings in the project', () {
    for (final language in languages) {
      final file = File('ios/Runner/$language.lproj/InfoPlist.strings');
      expect(file.existsSync(), isTrue, reason: language);
      expect(
        project,
        contains('path = $language.lproj/InfoPlist.strings;'),
        reason: language,
      );
      expect(plist, contains('<string>$language</string>'), reason: language);
    }
    expect(project, contains('InfoPlist.strings in Resources'));
  });

  test('Q21 / F29.3: the Russian purpose string is the one of Info.plist', () {
    final match = RegExp(
      r'<key>NSMicrophoneUsageDescription</key>\s*<string>([^<]+)</string>',
    ).firstMatch(plist);
    expect(match, isNotNull);
    final ru = File('ios/Runner/ru.lproj/InfoPlist.strings').readAsStringSync();
    // group(1) exists whenever the expression matched.
    expect(
      ru,
      contains('"NSMicrophoneUsageDescription" = "${match!.group(1)}";'),
    );
    for (final language in ['kk', 'uz', 'en']) {
      expect(
        File('ios/Runner/$language.lproj/InfoPlist.strings').readAsStringSync(),
        contains('[Нужен перевод]'),
        reason: language,
      );
    }
  });
}
