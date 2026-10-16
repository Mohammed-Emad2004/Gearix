String formatEgp(num value, {bool decimals = false}) {
  final fixed = value.toStringAsFixed(decimals ? 2 : 0);
  final parts = fixed.split('.');
  final digits = parts.first;
  final formatted = StringBuffer();
  for (var index = 0; index < digits.length; index++) {
    if (index > 0 && (digits.length - index) % 3 == 0) formatted.write(',');
    formatted.write(digits[index]);
  }
  if (parts.length == 2) formatted.write('.${parts.last}');
  return 'EGP $formatted';
}
