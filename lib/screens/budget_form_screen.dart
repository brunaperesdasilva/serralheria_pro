import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_card.dart';
import '../core/app_colors.dart';
import '../core/errors/error_message.dart';
import '../core/formatters.dart';
import '../core/input_formatters.dart';
import '../core/widgets/form_widgets.dart';
import '../data/app_data.dart';
import '../domain/services/budget_calculator.dart';
import '../domain/services/margin_suggestion_service.dart';
import '../models/budget.dart';
import '../models/client.dart';
import '../models/material_item.dart';
import 'client_picker_sheet.dart';

/// Formulário de orçamento em tela cheia, dividido em 4 seções
/// (Cliente, Itens, Valores, Detalhes) e com o total fixo no rodapé.
///
/// Fecha devolvendo `true` quando o orçamento foi salvo.
class BudgetFormScreen extends StatefulWidget {
  const BudgetFormScreen({super.key, this.budget, this.initialClientId});

  /// Orçamento em edição; nulo quando é um orçamento novo.
  final Budget? budget;

  /// Cliente que já vem selecionado num orçamento novo.
  final int? initialClientId;

  @override
  State<BudgetFormScreen> createState() => _BudgetFormScreenState();
}

class _BudgetFormScreenState extends State<BudgetFormScreen> {
  Client? _client;
  late List<BudgetItem> _items;
  late BudgetStatus _status;
  late DateTime _validUntil;
  final _margin = TextEditingController();
  final _discount = TextEditingController();
  final _additional = TextEditingController();
  final _notes = TextEditingController();
  bool _saving = false;
  String? _error;

  bool get _editing => widget.budget != null;

  @override
  void initState() {
    super.initState();
    final budget = widget.budget;
    final wantedId = budget?.clientId ?? widget.initialClientId;
    _client = AppData.clients
            .where((client) => wantedId != null && client.id == wantedId)
            .firstOrNull ??
        (budget == null
            ? null
            : AppData.clients
                .where((client) => client.name == budget.clientName)
                .firstOrNull);
    _items = List.of(budget?.items ?? const <BudgetItem>[]);
    _status = budget?.status ?? BudgetStatus.draft;
    _validUntil = budget?.validUntil ?? _today().add(const Duration(days: 15));
    _margin.text = budget == null ? '' : _formatNumber(budget.profitMargin);
    _discount.text = (budget?.discount ?? 0) > 0
        ? CurrencyInputFormatter.format(budget!.discount)
        : '';
    _additional.text = (budget?.additionalValue ?? 0) > 0
        ? CurrencyInputFormatter.format(budget!.additionalValue)
        : '';
    _notes.text = budget?.notes ?? '';
    // Recalcula o total sempre que margem, desconto ou adicional mudam.
    for (final controller in [_margin, _discount, _additional]) {
      controller.addListener(_refresh);
    }
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _margin.dispose();
    _discount.dispose();
    _additional.dispose();
    _notes.dispose();
    super.dispose();
  }

  static DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  /// 15.0 → "15"; 12.5 → "12,5".
  static String _formatNumber(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toString().replaceAll('.', ',');

  double get _marginPercent =>
      double.tryParse(_margin.text.replaceAll(',', '.').trim()) ?? 0;

  BudgetCalculation get _calculation => BudgetCalculator.calculate(
        itemValues: _items.map((item) => item.total),
        profitMarginPercent: _marginPercent < 0 ? 0 : _marginPercent,
        discount: CurrencyInputFormatter.parse(_discount.text),
        additionalValue: CurrencyInputFormatter.parse(_additional.text),
      );

  MarginSuggestion? get _suggestion => MarginSuggestionService.suggest(
        // O próprio orçamento em edição não entra no histórico.
        AppData.budgets.where((budget) => budget.id != widget.budget?.id),
        serviceDescription: _items.isEmpty ? null : _items.first.description,
      );

  Future<void> _pickClient() async {
    final client = await showFormSheet<Client>(
      context: context,
      builder: (_) => const ClientPickerSheet(),
    );
    if (client != null) setState(() => _client = client);
  }

  /// Abre o painel de item: novo (com o tipo escolhido) ou edição.
  Future<void> _editItem({int? index, BudgetItemType? type}) async {
    final current = index == null ? null : _items[index];
    final result = await showFormSheet<_ItemSheetResult>(
      context: context,
      builder: (_) => _BudgetItemSheet(
        item: current,
        type: current?.type ?? type ?? BudgetItemType.service,
      ),
    );
    if (result == null) return;
    setState(() {
      if (result.removed && index != null) {
        _items.removeAt(index);
      } else if (result.item != null) {
        if (index == null) {
          _items.add(result.item!);
        } else {
          _items[index] = result.item!;
        }
      }
    });
  }

  Future<void> _pickDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _validUntil.isBefore(_today()) ? _today() : _validUntil,
      firstDate: _today(),
      lastDate: _today().add(const Duration(days: 730)),
    );
    if (selected != null) setState(() => _validUntil = selected);
  }

  Future<void> _save() async {
    String? problem;
    if (_client == null) {
      problem = 'Selecione o cliente do orçamento.';
    } else if (_items.isEmpty) {
      problem = 'Adicione pelo menos um item (serviço ou material).';
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }

    final calculation = _calculation;
    final value = Budget(
      id: widget.budget?.id,
      clientId: _client!.id,
      clientName: _client!.name,
      serviceDescription: _items.map((item) => item.description).join(', '),
      baseValue: calculation.subtotal,
      profitMargin: _marginPercent < 0 ? 0 : _marginPercent,
      finalValue: calculation.total,
      items: _items,
      discount: calculation.discount,
      additionalValue: calculation.additionalValue,
      status: _status,
      createdAt: widget.budget?.createdAt,
      validUntil: _validUntil,
      notes: _notes.text.trim(),
      // Na edição mantém o número; num orçamento novo ele é gerado ao salvar.
      number: widget.budget?.number,
    );

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_editing) {
        await AppData.updateBudget(value);
      } else {
        await AppData.addBudget(value);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = ErrorMessage.from(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final calculation = _calculation;
    final suggestion = _suggestion;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Fechar',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(_editing ? 'Editar orçamento' : 'Novo orçamento'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
        children: [
          const _NumberedSection(number: 1, title: 'Cliente'),
          _clientCard(),
          const _NumberedSection(number: 2, title: 'Itens'),
          ...List.generate(_items.length, (index) => _itemCard(index)),
          Row(children: [
            Expanded(
              child: _AddItemButton(
                icon: Icons.handyman_outlined,
                label: 'Serviço',
                onTap: () => _editItem(type: BudgetItemType.service),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _AddItemButton(
                icon: Icons.inventory_2_outlined,
                label: 'Material',
                onTap: () => _editItem(type: BudgetItemType.material),
              ),
            ),
          ]),
          const _NumberedSection(number: 3, title: 'Valores'),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: TextField(
                controller: _margin,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9,]')),
                ],
                decoration: const InputDecoration(
                  labelText: 'Margem de lucro',
                  hintText: '0',
                  suffixText: '%',
                ),
              ),
            ),
            if (suggestion != null) ...[
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: ActionChip(
                  avatar: const Icon(Icons.auto_awesome,
                      size: 16, color: AppColors.primary),
                  label: Text(
                      'Sugerido ${_formatNumber(double.parse(suggestion.suggestedMargin.toStringAsFixed(1)))}%'),
                  labelStyle: const TextStyle(
                      color: AppColors.primary, fontWeight: FontWeight.w700),
                  backgroundColor: AppColors.primary.withValues(alpha: 0.08),
                  side: const BorderSide(color: AppColors.primary),
                  onPressed: () => _margin.text = _formatNumber(double.parse(
                      suggestion.suggestedMargin.toStringAsFixed(1))),
                ),
              ),
            ],
          ]),
          if (suggestion != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
              child: Text(
                '${suggestion.basis}: ${suggestion.sampleSize} orçamento(s) aprovado(s). '
                'É só uma referência; você pode usar qualquer margem.',
                style: const TextStyle(fontSize: 12, color: AppColors.darkGray),
              ),
            ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _moneyField(_discount, 'Desconto')),
            const SizedBox(width: 10),
            Expanded(child: _moneyField(_additional, 'Adicional')),
          ]),
          const SizedBox(height: 12),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Column(children: [
              _line('Subtotal dos itens', calculation.subtotal),
              _line('Lucro (${_formatNumber(_marginPercent)}%)',
                  calculation.profit),
              if (calculation.discount > 0)
                _line('Desconto', -calculation.discount),
              if (calculation.additionalValue > 0)
                _line('Adicional', calculation.additionalValue),
            ]),
          ),
          const _NumberedSection(number: 4, title: 'Detalhes'),
          const Text('Validade',
              style: TextStyle(fontSize: 13, color: AppColors.darkGray)),
          const SizedBox(height: 6),
          _validityChips(),
          const SizedBox(height: 4),
          Text('Válido até ${Formatters.date(_validUntil)}',
              style: const TextStyle(fontSize: 12, color: AppColors.darkGray)),
          const SizedBox(height: 14),
          const Text('Estado',
              style: TextStyle(fontSize: 13, color: AppColors.darkGray)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: BudgetStatus.values
                .map((status) => _choice(
                      label: status.label,
                      selected: _status == status,
                      onTap: () => setState(() => _status = status),
                    ))
                .toList(),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _notes,
            minLines: 2,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Observações',
              hintText: 'Ex.: prazo de entrega de 10 dias; 50% de entrada',
              alignLabelWithHint: true,
            ),
          ),
          if (_error != null) FormErrorBanner(_error!),
        ],
      ),
      bottomNavigationBar: _footer(calculation),
    );
  }

  Widget _clientCard() {
    final client = _client;
    if (client == null) {
      return _AddItemButton(
        icon: Icons.person_search_outlined,
        label: 'Selecionar cliente',
        onTap: _pickClient,
      );
    }
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      child: Row(children: [
        CircleAvatar(
          radius: 20,
          backgroundColor: AppColors.primary.withValues(alpha: 0.09),
          child: Text(_initials(client.name),
              style: const TextStyle(
                  color: AppColors.primary, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(client.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, color: AppColors.graphite)),
            Text(Formatters.phone(client.phone),
                style:
                    const TextStyle(fontSize: 12.5, color: AppColors.darkGray)),
          ]),
        ),
        TextButton(onPressed: _pickClient, child: const Text('Trocar')),
      ]),
    );
  }

  Widget _itemCard(int index) {
    final item = _items[index];
    final material = item.type == BudgetItemType.material;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _editItem(index: index),
        child: AppCard(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Icon(
                material ? Icons.inventory_2_outlined : Icons.handyman_outlined,
                color: AppColors.primary,
                size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.graphite)),
                    Text(
                        '${material ? 'Material' : 'Serviço'} · '
                        '${_formatNumber(item.quantity)} × ${Formatters.currency(item.unitValue)}',
                        style: const TextStyle(
                            fontSize: 12.5, color: AppColors.darkGray)),
                  ]),
            ),
            const SizedBox(width: 8),
            Text(Formatters.currency(item.total),
                style: const TextStyle(
                    fontWeight: FontWeight.w700, color: AppColors.graphite)),
          ]),
        ),
      ),
    );
  }

  Widget _moneyField(TextEditingController controller, String label) =>
      TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [CurrencyInputFormatter()],
        decoration: InputDecoration(
          labelText: label,
          hintText: '0,00',
          prefixText: 'R\$ ',
        ),
      );

  Widget _validityChips() {
    final today = _today();
    final shortcuts = [7, 15, 30];
    final matchesShortcut =
        shortcuts.any((days) => _validUntil == today.add(Duration(days: days)));
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final days in shortcuts)
        _choice(
          label: '$days dias',
          selected: _validUntil == today.add(Duration(days: days)),
          onTap: () =>
              setState(() => _validUntil = today.add(Duration(days: days))),
        ),
      _choice(
        label: matchesShortcut ? 'Outra data' : Formatters.date(_validUntil),
        icon: Icons.calendar_month_outlined,
        selected: !matchesShortcut,
        onTap: _pickDate,
      ),
    ]);
  }

  Widget _choice({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    IconData? icon,
  }) =>
      ChoiceChip(
        avatar: icon == null
            ? null
            : Icon(icon,
                size: 16,
                color: selected ? AppColors.primary : AppColors.graphite),
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: selected ? AppColors.primary : AppColors.graphite,
        ),
        side: BorderSide(
            color: selected ? AppColors.primary : AppColors.lightGray),
        onSelected: (_) => onTap(),
      );

  Widget _line(String label, double value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(
              child: Text(label,
                  style: const TextStyle(color: AppColors.darkGray))),
          Text(Formatters.currency(value),
              style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
      );

  /// Rodapé fixo com o total e o botão de salvar.
  Widget _footer(BudgetCalculation calculation) => Container(
        decoration: const BoxDecoration(
          color: AppColors.white,
          border: Border(top: BorderSide(color: AppColors.lightGray)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
            child: Row(children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        'Total · lucro ${Formatters.currency(calculation.profit)}',
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.darkGray)),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(Formatters.currency(calculation.total),
                          style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 150,
                child: ElevatedButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.check),
                  label: Text(_saving ? 'Salvando...' : 'Salvar'),
                ),
              ),
            ]),
          ),
        ),
      );
}

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty || parts.first.isEmpty) return '?';
  return parts.length > 1
      ? '${parts.first[0]}${parts.last[0]}'.toUpperCase()
      : parts.first[0].toUpperCase();
}

/// Título de seção com número: (1) Cliente, (2) Itens...
class _NumberedSection extends StatelessWidget {
  const _NumberedSection({required this.number, required this.title});

  final int number;
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
        child: Row(children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: AppColors.primary,
            child: Text('$number',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 8),
          Text(title,
              style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.graphite)),
        ]),
      );
}

/// Botão tracejado de adicionar ("+ Serviço", "+ Material"...).
class _AddItemButton extends StatelessWidget {
  const _AddItemButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.primary),
          minimumSize: const Size(double.infinity, 48),
        ),
        onPressed: onTap,
        icon: Icon(icon, size: 20),
        label: Text(label),
      );
}

/// Resultado do painel de item: o item salvo ou a remoção.
class _ItemSheetResult {
  const _ItemSheetResult.saved(BudgetItem this.item) : removed = false;
  const _ItemSheetResult.removed()
      : item = null,
        removed = true;

  final BudgetItem? item;
  final bool removed;
}

/// Painel para criar ou editar um item do orçamento.
class _BudgetItemSheet extends StatefulWidget {
  const _BudgetItemSheet({this.item, required this.type});

  final BudgetItem? item;
  final BudgetItemType type;

  @override
  State<_BudgetItemSheet> createState() => _BudgetItemSheetState();
}

class _BudgetItemSheetState extends State<_BudgetItemSheet> {
  final _formKey = GlobalKey<FormState>();
  late BudgetItemType _type;
  int? _materialId;
  late final TextEditingController _description;
  late final TextEditingController _quantity;
  late final TextEditingController _unitValue;
  AutovalidateMode _autovalidate = AutovalidateMode.disabled;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _type = widget.type;
    _materialId = item?.materialId;
    _description = TextEditingController(text: item?.description ?? '');
    _quantity = TextEditingController(
        text: _BudgetFormScreenState._formatNumber(item?.quantity ?? 1));
    _unitValue = TextEditingController(
        text:
            item == null ? '' : CurrencyInputFormatter.format(item.unitValue));
    _quantity.addListener(_refresh);
    _unitValue.addListener(_refresh);
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _description.dispose();
    _quantity.dispose();
    _unitValue.dispose();
    super.dispose();
  }

  double get _qty =>
      double.tryParse(_quantity.text.replaceAll(',', '.').trim()) ?? 0;

  MaterialItem? get _material => AppData.materials
      .where((material) => material.id == _materialId)
      .firstOrNull;

  void _step(double delta) {
    final next = (_qty + delta).clamp(0, 999999).toDouble();
    _quantity.text = _BudgetFormScreenState._formatNumber(next);
  }

  void _selectMaterial(MaterialItem? material) {
    if (material == null) return;
    setState(() {
      _materialId = material.id;
      _description.text = material.name;
      _unitValue.text = CurrencyInputFormatter.format(material.costPrice);
    });
  }

  void _save() {
    setState(() => _autovalidate = AutovalidateMode.onUserInteraction);
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop(
      context,
      _ItemSheetResult.saved(BudgetItem(
        description: _description.text.trim(),
        quantity: _qty,
        unitValue: CurrencyInputFormatter.parse(_unitValue.text),
        type: _type,
        materialId: _type == BudgetItemType.material ? _materialId : null,
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMaterial = _type == BudgetItemType.material;
    final material = _material;
    final total = _qty * CurrencyInputFormatter.parse(_unitValue.text);
    final lowStock = isMaterial && material != null && material.quantity < _qty;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Form(
          key: _formKey,
          autovalidateMode: _autovalidate,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FormSheetHeader(
                icon: isMaterial
                    ? Icons.inventory_2_outlined
                    : Icons.handyman_outlined,
                title: isMaterial ? 'Material' : 'Serviço',
                subtitle: widget.item == null ? 'Novo item' : 'Editar item',
              ),
              const SizedBox(height: 14),
              SegmentedButton<BudgetItemType>(
                segments: const [
                  ButtonSegment(
                      value: BudgetItemType.service,
                      label: Text('Serviço'),
                      icon: Icon(Icons.handyman_outlined)),
                  ButtonSegment(
                      value: BudgetItemType.material,
                      label: Text('Material'),
                      icon: Icon(Icons.inventory_2_outlined)),
                ],
                selected: {_type},
                onSelectionChanged: (value) =>
                    setState(() => _type = value.first),
              ),
              const SizedBox(height: 14),
              if (isMaterial && AppData.materials.isNotEmpty) ...[
                DropdownButtonFormField<MaterialItem>(
                  initialValue: material,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Material do estoque',
                    prefixIcon: Icon(Icons.inventory_2_outlined),
                  ),
                  items: (List.of(AppData.materials)
                        ..sort((a, b) => a.name
                            .toLowerCase()
                            .compareTo(b.name.toLowerCase())))
                      .map((item) => DropdownMenuItem(
                            value: item,
                            child: Text(
                                '${item.name} · ${item.quantity} em estoque',
                                overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: _selectMaterial,
                ),
                const SizedBox(height: 12),
              ],
              if (isMaterial && AppData.materials.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Nenhum material no estoque. Você pode digitar o material abaixo.',
                    style: TextStyle(fontSize: 12.5, color: AppColors.darkGray),
                  ),
                ),
              TextFormField(
                controller: _description,
                textCapitalization: TextCapitalization.sentences,
                validator: (value) => (value ?? '').trim().isEmpty
                    ? 'Descreva o ${isMaterial ? 'material' : 'serviço'}'
                    : null,
                decoration: InputDecoration(
                  labelText: 'Descrição *',
                  hintText: isMaterial
                      ? 'Ex.: Tubo de aço 30x30'
                      : 'Ex.: Fabricação de portão de correr',
                ),
              ),
              const SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: TextFormField(
                    controller: _quantity,
                    textAlign: TextAlign.center,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9,]')),
                    ],
                    validator: (_) => _qty <= 0 ? 'Informe a quantidade' : null,
                    decoration: InputDecoration(
                      labelText: 'Quantidade *',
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
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _unitValue,
                    keyboardType: TextInputType.number,
                    inputFormatters: [CurrencyInputFormatter()],
                    decoration: const InputDecoration(
                      labelText: 'Valor unitário',
                      hintText: '0,00',
                      prefixText: 'R\$ ',
                    ),
                  ),
                ),
              ]),
              if (lowStock)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(children: [
                    const Icon(Icons.warning_amber_rounded,
                        size: 18, color: Color(0xFF854F0B)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Estoque atual (${material.quantity}) é menor que a quantidade',
                        style: const TextStyle(
                            fontSize: 12.5, color: Color(0xFF854F0B)),
                      ),
                    ),
                  ]),
                ),
              const SizedBox(height: 14),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(children: [
                  const Expanded(
                    child: Text('Total do item',
                        style: TextStyle(color: AppColors.darkGray)),
                  ),
                  Text(Formatters.currency(total),
                      style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.graphite)),
                ]),
              ),
              const SizedBox(height: 18),
              Row(children: [
                if (widget.item != null) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger),
                      onPressed: () => Navigator.pop(
                          context, const _ItemSheetResult.removed()),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Remover'),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  // Com o botão Remover, os dois dividem a largura por igual
                  // para "Remover" não quebrar em duas linhas.
                  flex: widget.item != null ? 1 : 2,
                  child: ElevatedButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.check),
                    label: const Text('Salvar item'),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
