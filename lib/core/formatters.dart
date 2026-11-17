/// Funções de formatação usadas nas telas (padrão brasileiro).
abstract final class Formatters {
  /// Valor em reais com separador de milhar: 4850 → "R$ 4.850,00".
  static String currency(double value) {
    final negative = value < 0;
    final parts = value.abs().toStringAsFixed(2).split('.');
    final digits = parts[0];
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
      buffer.write(digits[i]);
    }
    return '${negative ? '-' : ''}R\$ $buffer,${parts[1]}';
  }

  /// Telefone no formato brasileiro, só para exibição (o valor salvo não
  /// muda): 51999991234 → (51) 99999-1234; 5133334444 → (51) 3333-4444.
  /// Se não reconhecer o formato, devolve o texto original.
  static String phone(String value) {
    var digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 13 && digits.startsWith('55')) {
      digits = digits.substring(2);
    }
    if (digits.length == 11) {
      return '(${digits.substring(0, 2)}) ${digits.substring(2, 7)}-${digits.substring(7)}';
    }
    if (digits.length == 10) {
      return '(${digits.substring(0, 2)}) ${digits.substring(2, 6)}-${digits.substring(6)}';
    }
    return value;
  }

  /// Data curta: 27/11/2026.
  static String date(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
}
