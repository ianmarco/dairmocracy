// Ordem "natural" de nomes: ArCondicionado_2 vem antes de ArCondicionado_10. Dart puro.

/// Compara dois nomes tratando sequências de dígitos como números e ignorando maiúsculas.
int compareNatural(String a, String b) {
  final ta = _tokens(a);
  final tb = _tokens(b);
  final shared = ta.length < tb.length ? ta.length : tb.length;
  for (var i = 0; i < shared; i++) {
    final x = ta[i];
    final y = tb[i];
    var result = 0;
    if (_isDigits(x) && _isDigits(y)) {
      final xs = x.replaceFirst(RegExp(r'^0+(?=\d)'), '');
      final ys = y.replaceFirst(RegExp(r'^0+(?=\d)'), '');
      result = xs.length != ys.length
          ? xs.length.compareTo(ys.length)
          : xs.compareTo(ys);
      if (result == 0) result = x.length.compareTo(y.length);
    } else {
      result = x.toLowerCase().compareTo(y.toLowerCase());
    }
    if (result != 0) return result;
  }
  final byCount = ta.length.compareTo(tb.length);
  return byCount != 0 ? byCount : a.compareTo(b);
}

List<String> _tokens(String s) =>
    RegExp(r'\d+|\D+').allMatches(s).map((m) => m.group(0)!).toList();

bool _isDigits(String s) =>
    s.isNotEmpty && s.codeUnitAt(0) >= 48 && s.codeUnitAt(0) <= 57;
