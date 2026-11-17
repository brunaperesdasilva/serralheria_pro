import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_colors.dart';

/// Campo de quantidade inteira com botões − e + (também aceita digitar).
class IntStepperField extends StatelessWidget {
  const IntStepperField({
    super.key,
    required this.controller,
    required this.label,
    this.validator,
    this.helperText,
    this.min = 0,
  });

  final TextEditingController controller;
  final String label;
  final FormFieldValidator<String>? validator;
  final String? helperText;
  final int min;

  int get _value => int.tryParse(controller.text) ?? 0;

  void _step(int delta) {
    final next = (_value + delta) < min ? min : _value + delta;
    controller.text = '$next';
  }

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        validator: validator,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        decoration: InputDecoration(
          labelText: label,
          helperText: helperText,
          helperMaxLines: 2,
          prefixIcon: IconButton(
            tooltip: 'Diminuir',
            icon: const Icon(Icons.remove),
            onPressed: () => _step(-1),
          ),
          suffixIcon: IconButton(
            tooltip: 'Aumentar',
            icon: const Icon(Icons.add),
            onPressed: () => _step(1),
          ),
        ),
      );
}

/// Caixa cinza de prévia ("Saldo 3 → 13", "R$ 135,00 em estoque"...).
class FormPreviewBox extends StatelessWidget {
  const FormPreviewBox({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(14),
        ),
        child: child,
      );
}

/// Abre um formulário curto no painel que sobe de baixo, com o visual padrão
/// do app (cantos arredondados, fundo branco, ajuste ao teclado).
Future<T?> showFormSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: builder,
    );

/// Cabeçalho padrão dos formulários em painel: alça, ícone, título,
/// subtítulo e botão de fechar.
class FormSheetHeader extends StatelessWidget {
  const FormSheetHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Column(children: [
        // Alça: indica que o painel pode ser arrastado para baixo.
        Container(
          width: 40,
          height: 4,
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: AppColors.lightGray,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.graphite)),
              if (subtitle != null)
                Text(subtitle!,
                    style: const TextStyle(
                        fontSize: 12.5, color: AppColors.darkGray)),
            ]),
          ),
          IconButton.filledTonal(
            tooltip: 'Fechar',
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xFFF4F4F5),
              foregroundColor: AppColors.graphite,
            ),
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close, size: 20),
          ),
        ]),
      ]);
}

/// Título de seção dentro de um formulário ("Contato", "Endereço"...).
class FormSectionTitle extends StatelessWidget {
  const FormSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 18, 2, 10),
        child: Text(text,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.primary)),
      );
}

/// Aviso de erro exibido dentro do formulário (no lugar de um SnackBar, que
/// ficaria escondido atrás do painel).
class FormErrorBanner extends StatelessWidget {
  const FormErrorBanner(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFCEBEB),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          const Icon(Icons.error_outline, color: AppColors.danger, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message,
                style: const TextStyle(color: Color(0xFF791F1F), fontSize: 13)),
          ),
        ]),
      );
}

/// Botão principal de salvar: mostra "carregando" e fica bloqueado enquanto
/// salva, evitando cadastros duplicados por toque duplo.
class FormSaveButton extends StatelessWidget {
  const FormSaveButton({
    super.key,
    required this.label,
    required this.saving,
    required this.onPressed,
    this.icon = Icons.check,
  });

  final String label;
  final bool saving;
  final VoidCallback onPressed;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18),
        child: ElevatedButton.icon(
          onPressed: saving ? null : onPressed,
          icon: saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(icon),
          label: Text(saving ? 'Salvando...' : label),
        ),
      );
}
