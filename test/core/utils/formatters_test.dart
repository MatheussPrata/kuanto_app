import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/core/utils/formatters.dart';

void main() {
  group('FormHelper.parseCurrency', () {
    test('parses Brazilian formatted string with thousand separators', () {
      expect(FormHelper.parseCurrency('R\$ 1.234,56'), 1234.56);
    });

    test('parses Brazilian formatted string without currency symbol', () {
      expect(FormHelper.parseCurrency('1.234,56'), 1234.56);
    });

    test('parses simple decimal with comma', () {
      expect(FormHelper.parseCurrency('1234,56'), 1234.56);
    });

    test('parses zero value', () {
      expect(FormHelper.parseCurrency('0,00'), 0.0);
    });

    test('parses zero with currency symbol', () {
      expect(FormHelper.parseCurrency('R\$ 0,00'), 0.0);
    });

    test('parses value with only thousands', () {
      expect(FormHelper.parseCurrency('R\$ 1.000,00'), 1000.0);
    });

    test('parses value with multiple thousands', () {
      expect(FormHelper.parseCurrency('R\$ 1.234.567,89'), 1234567.89);
    });

    test('parses negative value', () {
      expect(FormHelper.parseCurrency('-R\$ 1.234,56'), -1234.56);
    });

    test('returns 0 for invalid input', () {
      expect(FormHelper.parseCurrency('invalid'), 0.0);
    });

    test('returns 0 for empty string', () {
      expect(FormHelper.parseCurrency(''), 0.0);
    });

    test('returns 0 for null-like string', () {
      expect(FormHelper.parseCurrency('R\$'), 0.0);
    });
  });

  group('FormHelper.parseBRL', () {
    test('parses Brazilian formatted string to cents-based double', () {
      expect(FormHelper.parseBRL('R\$ 1.234,56'), 1234.56);
    });

    test('parses string with only digits', () {
      expect(FormHelper.parseBRL('123456'), 1234.56);
    });

    test('parses zero value', () {
      expect(FormHelper.parseBRL('0'), 0.0);
    });

    test('returns 0 for empty string', () {
      expect(FormHelper.parseBRL(''), 0.0);
    });

    test('returns 0 for non-numeric string', () {
      expect(FormHelper.parseBRL('abc'), 0.0);
    });
  });

  group('FormHelper.formatBRL', () {
    test('formats double as Brazilian currency', () {
      // NumberFormat adds a non-breaking space after the currency symbol
      expect(FormHelper.formatBRL(1234.56), contains('1.234,56'));
      expect(FormHelper.formatBRL(1234.56), startsWith('R\$'));
    });

    test('formats zero', () {
      expect(FormHelper.formatBRL(0.0), contains('0,00'));
      expect(FormHelper.formatBRL(0.0), startsWith('R\$'));
    });

    test('formats large value', () {
      expect(FormHelper.formatBRL(1234567.89), contains('1.234.567,89'));
      expect(FormHelper.formatBRL(1234567.89), startsWith('R\$'));
    });

    test('formats value with cents', () {
      expect(FormHelper.formatBRL(100.50), contains('100,50'));
      expect(FormHelper.formatBRL(100.50), startsWith('R\$'));
    });
  });

  group('DateFormatter.formatIsoDateTime', () {
    test('formats DateTime to ISO 8601 UTC with Z suffix', () {
      // Use UTC DateTime directly to avoid timezone issues
      final date = DateTime.utc(2024, 1, 15, 10, 30, 45, 123);
      final formatted = DateFormatter.formatIsoDateTime(date);
      expect(formatted, '2024-01-15T10:30:45.123Z');
    });

    test('converts to UTC before formatting', () {
      // Create a date in UTC and verify it's formatted as UTC
      final date = DateTime.utc(2024, 6, 15, 12, 0, 0);
      final formatted = DateFormatter.formatIsoDateTime(date);
      // The formatted string should end with Z (UTC)
      expect(formatted.endsWith('Z'), true);
      // Should contain T separator
      expect(formatted.contains('T'), true);
    });

    test('formatIsoDateTime is consistent with parseIsoDate roundtrip', () {
      // Use UTC DateTime for predictable roundtrip
      final original = DateTime.utc(2024, 3, 20, 8, 15, 30, 500);
      final formatted = DateFormatter.formatIsoDateTime(original);
      final parsed = DateFormatter.parseIsoDate(formatted);
      expect(parsed, isNotNull);
      // Both should be the same UTC time
      expect(parsed!.toUtc(), original.toUtc());
    });
  });

  group('DateFormatter.parseIsoDate', () {
    test('parses ISO 8601 datetime with milliseconds', () {
      final parsed = DateFormatter.parseIsoDate('2024-01-15T10:30:45.123Z');
      expect(parsed, isNotNull);
      expect(parsed!.year, 2024);
      expect(parsed.month, 1);
      expect(parsed.day, 15);
      expect(parsed.hour, 10);
      expect(parsed.minute, 30);
      expect(parsed.second, 45);
      expect(parsed.millisecond, 123);
    });

    test('parses ISO 8601 date only', () {
      final parsed = DateFormatter.parseIsoDate('2024-01-15');
      expect(parsed, isNotNull);
      expect(parsed!.year, 2024);
      expect(parsed.month, 1);
      expect(parsed.day, 15);
    });

    test('returns null for invalid string', () {
      expect(DateFormatter.parseIsoDate('invalid'), null);
    });

    test('returns null for empty string', () {
      expect(DateFormatter.parseIsoDate(''), null);
    });

    test('returns null for null input', () {
      expect(DateFormatter.parseIsoDate(null), null);
    });
  });
}