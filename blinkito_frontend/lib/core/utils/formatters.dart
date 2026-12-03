import 'package:intl/intl.dart';

class Fmt {
  Fmt._();

  static final _rupee0 = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
  static final _rupee2 = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);
  static final _date = DateFormat('d MMM yyyy');
  static final _dateTime = DateFormat('d MMM yyyy, h:mm a');
  static final _time = DateFormat('h:mm a');

  /// ₹42 or ₹42.50 (decimals only when needed).
  static String rupees(num value) {
    final isWhole = value == value.roundToDouble();
    return (isWhole ? _rupee0 : _rupee2).format(value);
  }

  static String date(DateTime dt) => _date.format(dt.toLocal());
  static String dateTime(DateTime dt) => _dateTime.format(dt.toLocal());
  static String time(DateTime dt) => _time.format(dt.toLocal());

  /// "mm:ss" for the delivery countdown.
  static String countdown(Duration d) {
    if (d.isNegative) return '00:00';
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
  }

  static String maskPhone(String phone) =>
      phone.length == 10 ? '+91 ${phone.substring(0, 5)} ${phone.substring(5)}' : phone;
}
