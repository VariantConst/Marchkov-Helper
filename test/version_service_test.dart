import 'package:flutter_test/flutter_test.dart';
import 'package:marchkov_helper/services/version_service.dart';

void main() {
  test('3.2.0 is offered to 3.1.9 but not to 3.2.0', () {
    final latest = VersionService.androidVersion({
      'tag_name': 'v3.2.0',
      'draft': false,
      'prerelease': false,
      'assets': [
        {'name': 'marchkov-helper-v3.2.0.apk', 'state': 'uploaded'}
      ],
    });
    expect(VersionService.isNewer(latest!, '3.1.9'), isTrue);
    expect(VersionService.isNewer(latest, '3.2.0'), isFalse);
  });

  test('an older or equal version never prompts an update', () {
    expect(VersionService.isNewer('2.3.5', '3.1.8'), isFalse);
    expect(VersionService.isNewer('3.1.9', '3.1.9'), isFalse);
    expect(VersionService.isNewer('3.1.10', '3.1.9'), isTrue);
    expect(VersionService.isNewer('3.1.9', '3.1.10'), isFalse);
  });

  test('only a published stable release with a matching APK is usable', () {
    final release = {
      'tag_name': 'v3.1.9',
      'draft': false,
      'prerelease': false,
      'assets': [
        {'name': 'marchkov-helper-v3.1.9.apk', 'state': 'uploaded'}
      ]
    };
    expect(VersionService.androidVersion(release), '3.1.9');
    for (final change in [
      {'draft': true},
      {'prerelease': true},
      {'tag_name': 'v3.1.8'},
      {'tag_name': 'v3.1.9-beta'},
      {'assets': []},
      {
        'assets': [
          {'name': 'marchkov-helper-v3.1.9.apk', 'state': 'new'}
        ]
      },
    ]) {
      expect(VersionService.androidVersion({...release, ...change}), isNull);
    }
  });
}
