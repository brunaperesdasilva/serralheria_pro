import 'package:flutter_test/flutter_test.dart';
import 'package:serralheria_pro/core/input_formatters.dart';

void main() {
  test('máscara de CNPJ formata os dígitos e ignora o excesso', () {
    expect(CnpjInputFormatter.format('12345678000190'), '12.345.678/0001-90');
    expect(CnpjInputFormatter.format('123456'), '12.345.6');

    final result = CnpjInputFormatter().formatEditUpdate(
      TextEditingValue.empty,
      const TextEditingValue(text: '12.345.678/0001-9012'),
    );
    expect(result.text, '12.345.678/0001-90');
  });
}
