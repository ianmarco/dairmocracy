/// Formata °C para exibição em português: 22.5 -> "22,5".
String formatC(double celsius) =>
    celsius.toStringAsFixed(1).replaceAll('.', ',');
