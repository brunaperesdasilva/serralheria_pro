import 'package:flutter/services.dart';

/// Máscara de dinheiro: o usuário digita só números e eles entram pelos
/// centavos, como numa maquininha de cartão: 1 → 0,01 · 180000 → 1.800,00.
/// Use com `prefixText: 'R\$ '` no campo.
class CurrencyInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 11) digits = digits.substring(0, 11);
    final text = digits.isEmpty ? '' : format(int.parse(digits) / 100);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// 1800.5 → "1.800,50" (sem o "R$").
  static String format(double value) {
    final parts = value.abs().toStringAsFixed(2).split('.');
    final digits = parts[0];
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
      buffer.write(digits[i]);
    }
    return '$buffer,${parts[1]}';
  }

  /// "1.800,50" → 1800.5 (texto vazio vira 0).
  static double parse(String text) {
    final digits = text.replaceAll(RegExp(r'\D'), '');
    return digits.isEmpty ? 0 : int.parse(digits) / 100;
  }
}

/// Máscara de telefone brasileiro aplicada enquanto o usuário digita.
///
/// O usuário digita só números e o campo mostra:
/// - celular (11 dígitos): (51) 99999-1234
/// - fixo (10 dígitos):    (51) 3333-4444
class PhoneInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 11) digits = digits.substring(0, 11);

    final text = format(digits);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// Formata uma sequência de dígitos (usado também para preencher o campo
  /// ao editar um cliente cujo telefone foi salvo sem formatação).
  static String format(String digits) {
    final buffer = StringBuffer();
    // O hífen fica depois do 5º número do celular ou do 4º do fixo.
    final dashAt = digits.length == 11 ? 7 : 6;
    for (var i = 0; i < digits.length; i++) {
      if (i == 0) buffer.write('(');
      if (i == 2) buffer.write(') ');
      if (i == dashAt) buffer.write('-');
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }
}

/// Máscara de CNPJ aplicada enquanto o usuário digita.
/// O usuário digita só números e o campo mostra: 12.345.678/0001-90
class CnpjInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 14) digits = digits.substring(0, 14);
    final text = format(digits);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// Formata os dígitos; usado também ao abrir um CNPJ salvo sem formatação.
  static String format(String digits) {
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i == 2 || i == 5) buffer.write('.');
      if (i == 8) buffer.write('/');
      if (i == 12) buffer.write('-');
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }
}
