import 'package:flutter_test/flutter_test.dart';
import 'package:jamify/app/version_gate.dart';

void main() {
  group('compareVersions', () {
    test('compares semver strings and ignores build metadata', () {
      expect(compareVersions('1.0.0', '1.0.0'), 0);
      expect(compareVersions('1.0.0+5', '1.0.0'), 0);
      expect(compareVersions('1.0.0', '1.0.1'), lessThan(0));
      expect(compareVersions('1.2.0', '1.10.0'), lessThan(0));
      expect(compareVersions('2.0.0', '1.9.9'), greaterThan(0));
    });
  });
}
