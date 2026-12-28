import 'package:intl/intl.dart';

class MoneyCents {
  const MoneyCents._();

  static final NumberFormat _brlFormat = NumberFormat.currency(
    locale: 'pt_BR',
    symbol: 'R\$ ',
    decimalDigits: 2,
  );

  static int fromDouble(double value) {
    return (value * 100).round();
  }

  static double toDouble(int cents) {
    return cents / 100.0;
  }

  static int addCents(int a, int b) => a + b;

  static int subtractCents(int a, int b) => a - b;

  static List<int> splitInstallments(int totalCents, int count) {
    if (count <= 0) {
      throw ArgumentError.value(count, 'count', 'Must be greater than zero');
    }
    final base = totalCents ~/ count;
    final remainder = totalCents % count;
    return List<int>.generate(
      count,
      (index) => index < remainder ? base + 1 : base,
    );
  }

  static String formatBrl(int cents) {
    return _brlFormat.format(toDouble(cents));
  }
}
