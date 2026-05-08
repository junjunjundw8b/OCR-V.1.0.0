import 'package:flutter_test/flutter_test.dart';
import 'package:monitoring_ocr/services/measurement_model.dart';

void main() {
  group('TemperatureStabilizer', () {
    test('accepts one-decimal readings from 28.0 to 45.0', () {
      final stabilizer = TemperatureStabilizer();

      expect(stabilizer.update('28.0'), 28.0);
      expect(stabilizer.format(stabilizer.current!), '28.0');

      stabilizer.reset();
      expect(stabilizer.update('34.7'), 34.7);
      expect(stabilizer.format(stabilizer.current!), '34.7');

      stabilizer.reset();
      expect(stabilizer.update('45.0'), 45.0);
      expect(stabilizer.format(stabilizer.current!), '45.0');
    });

    test('rejects values outside 28.0 to 45.0', () {
      final stabilizer = TemperatureStabilizer();

      expect(stabilizer.update('27.9'), isNull);
      expect(stabilizer.update('45.1'), isNull);
    });

    test('keeps the previous value when OCR disappears', () {
      final stabilizer = TemperatureStabilizer();

      stabilizer.update('34.7');

      expect(stabilizer.update(null), 34.7);
      expect(stabilizer.update(''), 34.7);
    });

    test('repairs a missing decimal point', () {
      final stabilizer = TemperatureStabilizer();

      expect(stabilizer.update('347'), 34.7);
      expect(stabilizer.update('34 7'), 34.7);
    });

    test('repairs a missing tens digit from the previous value', () {
      final stabilizer = TemperatureStabilizer();

      stabilizer.update('34.7');

      expect(stabilizer.update('4.7'), 34.7);
    });

    test('rejects a one-off jump but accepts a repeated new value', () {
      final stabilizer = TemperatureStabilizer();

      stabilizer.update('34.7');

      expect(stabilizer.update('36.2'), 34.7);
      expect(stabilizer.update('36.2'), 36.2);
    });
  });
}
