import 'package:zeekr_core/zeekr_core.dart';
import 'package:test/test.dart';

void main() {
  group('zeekr_core scaffold', () {
    test('package entrypoint exports coreVersion', () {
      expect(coreVersion, '0.1.0');
    });
  });
}
