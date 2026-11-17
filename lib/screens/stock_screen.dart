import 'package:flutter/material.dart';

import '../core/app_card.dart';
import '../core/app_colors.dart';
import '../core/errors/error_message.dart';
import '../core/formatters.dart';
import '../core/input_formatters.dart';
import '../core/widgets/app_state_view.dart';
import '../core/widgets/app_dialogs.dart';
import '../core/widgets/form_widgets.dart';
import '../data/app_data.dart';
import '../models/budget.dart';
import '../models/material_item.dart';
import '../models/stock_movement.dart';

/// Filtros da lista: todos, precisa repor (baixo ou em falta), só baixo,
/// só em falta.
enum _StockFilter { all, attention, low, out }

class StockScreen extends StatefulWidget {
  const StockScreen({
    super.key,
    this.onBack,
    this.openFormOnStart = false,
    this.onFormOpened,
  });
  final VoidCallback? onBack;

  /// Quando verdadeiro, abre o formulário de novo material ao exibir a tela.
  final bool openFormOnStart;
  final VoidCallback? onFormOpened;

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  final _searchController = TextEditingController();
  _StockFilter _filter = _StockFilter.all;

  @override
  void initState() {
    super.initState();
    if (widget.openFormOnStart) {
      // Espera o primeiro quadro ser desenhado para poder abrir o formulário.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.onFormOpened?.call();
        _openMaterialForm();
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _currency(double value) => Formatters.currency(value);
  String _dateTime(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year} '
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  /// Abre o formulário de material (novo ou edição).
  Future<void> _openMaterialForm({MaterialItem? material}) async {
    final saved = await showFormSheet<bool>(
      context: context,
      builder: (_) => _MaterialFormSheet(material: material),
    );
    if (saved == true && mounted) {
      _message(material == null
          ? 'Material cadastrado com sucesso!'
          : 'Material atualizado com sucesso!');
    }
  }

  /// Abre a movimentação já com o tipo escolhido pelo botão do card
  /// ("Entrada" ou "Saída"); ainda dá para trocar dentro do formulário.
  Future<void> _openMovement(MaterialItem material,
      {StockMovementType initialType = StockMovementType.entry}) async {
    final saved = await showFormSheet<bool>(
      context: context,
      builder: (_) =>
          _MovementSheet(material: material, initialType: initialType),
    );
    if (saved == true && mounted) _message('Movimentação registrada.');
  }

  void _showHistory({MaterialItem? material}) {
    final movements = AppData.stockMovements
        .where((value) => material == null || value.materialId == material.id)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .75,
        builder: (context, controller) => Column(children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
                material == null
                    ? 'Histórico de movimentações'
                    : 'Histórico - ${material.name}',
                style: Theme.of(context).textTheme.titleLarge),
          ),
          Expanded(
            child: movements.isEmpty
                ? const Center(child: Text('Nenhuma movimentação registrada.'))
                : ListView.builder(
                    controller: controller,
                    itemCount: movements.length,
                    itemBuilder: (context, index) {
                      final movement = movements[index];
                      final entry = movement.type == StockMovementType.entry;
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: (entry ? Colors.green : Colors.red)
                              .withValues(alpha: .12),
                          child: Icon(entry ? Icons.add : Icons.remove,
                              color: entry ? Colors.green : Colors.red),
                        ),
                        title: Text(
                            '${entry ? 'Entrada' : 'Saída'} de ${movement.quantity} - ${movement.materialName}'),
                        subtitle: Text(
                            '${movement.reason}\n${_dateTime(movement.createdAt)} • ${movement.previousQuantity} → ${movement.newQuantity}${movement.budgetId == null ? '' : ' • Orçamento #${movement.budgetId}'}'),
                        isThreeLine: true,
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }

  Future<void> _confirmDelete(MaterialItem item) async {
    final confirmed = await AppDialogs.confirmDelete(
      context,
      title: 'Excluir material',
      message: 'Excluir ${item.name}? O histórico será preservado.',
    );
    if (confirmed) await AppData.deleteMaterial(item.id!);
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final all = AppData.materials;
    final query = _searchController.text.trim().toLowerCase();
    final materials = all.where((item) {
      final matchesSearch = item.name.toLowerCase().contains(query);
      final matchesFilter = switch (_filter) {
        _StockFilter.all => true,
        _StockFilter.attention => item.needsAttention,
        _StockFilter.low => item.isLowStock,
        _StockFilter.out => item.isOutOfStock,
      };
      return matchesSearch && matchesFilter;
    }).toList()
      // Primeiro o que está em falta, depois o que está baixo, depois o resto;
      // dentro de cada grupo, em ordem alfabética.
      ..sort((a, b) {
        final byUrgency = _urgency(a).compareTo(_urgency(b));
        return byUrgency != 0
            ? byUrgency
            : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    final totalValue = all.fold<double>(
        0, (sum, item) => sum + item.quantity * item.costPrice);
    final attentionCount = all.where((item) => item.needsAttention).length;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: widget.onBack == null
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back), onPressed: widget.onBack),
        title: const Text('Estoque'),
        actions: [
          IconButton(
              tooltip: 'Histórico',
              onPressed: _showHistory,
              icon: const Icon(Icons.history)),
        ],
      ),
      // Sem materiais cadastrados (e sem busca), o botão "Adicionar material"
      // aparece no centro da tela; nesse caso o botão flutuante fica oculto.
      floatingActionButton: all.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _openMaterialForm,
              icon: const Icon(Icons.add),
              label: const Text('Material'),
            ),
      body: all.isEmpty
          ? AppStateView.empty(
              title: 'Nenhum material cadastrado',
              message: 'Adicione materiais para controlar o estoque.',
              actionLabel: 'Adicionar material',
              onAction: _openMaterialForm,
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 90),
              children: [
                Row(children: [
                  _StockSummaryTile(
                    flex: 13,
                    label: 'Valor em estoque',
                    value: _currency(totalValue),
                    background: AppColors.primary.withValues(alpha: 0.08),
                    labelColor: AppColors.primary,
                    valueColor: const Color(0xFF5E1218),
                  ),
                  const SizedBox(width: 8),
                  _StockSummaryTile(
                    flex: 10,
                    label: 'Materiais',
                    value: '${all.length}',
                    background: const Color(0xFFF4F4F5),
                    labelColor: AppColors.darkGray,
                    valueColor: AppColors.graphite,
                  ),
                  const SizedBox(width: 8),
                  _StockSummaryTile(
                    flex: 10,
                    label: 'Repor',
                    value: '$attentionCount',
                    background: const Color(0xFFFCEBEB),
                    labelColor: const Color(0xFFA32D2D),
                    valueColor: const Color(0xFF791F1F),
                    onTap: () =>
                        setState(() => _filter = _StockFilter.attention),
                  ),
                ]),
                const SizedBox(height: 12),
                TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Buscar material',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Limpar busca',
                            icon: const Icon(Icons.close),
                            onPressed: () =>
                                setState(() => _searchController.clear()),
                          ),
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    _filterChip('Todos', _StockFilter.all, all.length),
                    _filterChip(
                        'Repor', _StockFilter.attention, attentionCount),
                    _filterChip('Baixo', _StockFilter.low,
                        all.where((item) => item.isLowStock).length),
                    _filterChip('Em falta', _StockFilter.out,
                        all.where((item) => item.isOutOfStock).length),
                  ]),
                ),
                const SizedBox(height: 14),
                if (materials.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Text(
                      'Nenhum material encontrado. Tente alterar a busca ou os filtros.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.darkGray),
                    ),
                  )
                else
                  ...materials.map((item) => StockCard(
                        item: item,
                        currency: _currency,
                        onEntry: () => _openMovement(item),
                        onExit: () => _openMovement(item,
                            initialType: StockMovementType.exit),
                        onHistory: () => _showHistory(material: item),
                        onEdit: () => _openMaterialForm(material: item),
                        onDelete: () => _confirmDelete(item),
                      )),
              ],
            ),
    );
  }

  /// 0 = em falta, 1 = baixo, 2 = ok (usado na ordenação).
  int _urgency(MaterialItem item) => item.isOutOfStock
      ? 0
      : item.isLowStock
          ? 1
          : 2;

  Widget _filterChip(String label, _StockFilter filter, int count) {
    final selected = _filter == filter;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text('$label $count'),
        selected: selected,
        showCheckmark: false,
        labelStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: selected ? AppColors.primary : AppColors.graphite,
        ),
        side: BorderSide(
            color: selected ? AppColors.primary : AppColors.lightGray),
        onSelected: (_) => setState(() => _filter = filter),
      ),
    );
  }
}

/// Bloco do resumo do topo (Valor em estoque / Materiais / Repor).
class _StockSummaryTile extends StatelessWidget {
  const _StockSummaryTile({
    required this.flex,
    required this.label,
    required this.value,
    required this.background,
    required this.labelColor,
    required this.valueColor,
    this.onTap,
  });

  final int flex;
  final String label;
  final String value;
  final Color background;
  final Color labelColor;
  final Color valueColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Expanded(
        flex: flex,
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11.5,
                            color: labelColor,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(value,
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: valueColor)),
                    ),
                  ]),
            ),
          ),
        ),
      );
}

class StockCard extends StatelessWidget {
  const StockCard({
    super.key,
    required this.item,
    required this.currency,
    required this.onEntry,
    required this.onExit,
    required this.onHistory,
    required this.onEdit,
    required this.onDelete,
  });
  final MaterialItem item;
  final String Function(double) currency;
  final VoidCallback onEntry;
  final VoidCallback onExit;
  final VoidCallback onHistory;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    // (fundo da etiqueta, texto da etiqueta, cor da barra, rótulo)
    final (badgeBg, badgeFg, barColor, label) = item.isOutOfStock
        ? (
            const Color(0xFFFCEBEB),
            const Color(0xFF791F1F),
            AppColors.danger,
            'Em falta'
          )
        : item.isLowStock
            ? (
                const Color(0xFFFAEEDA),
                const Color(0xFF633806),
                const Color(0xFFEF9F27),
                'Baixo'
              )
            : (
                const Color(0xFFEAF3DE),
                const Color(0xFF27500A),
                const Color(0xFF639922),
                'Ok'
              );
    // A barra fica cheia quando o saldo chega ao dobro do mínimo.
    final reference = item.minimumQuantity <= 0 ? 1 : item.minimumQuantity * 2;
    final level = (item.quantity / reference).clamp(0.0, 1.0);

    return AppCard(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(item.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.graphite)),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
                color: badgeBg, borderRadius: BorderRadius.circular(12)),
            child: Text(label,
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: badgeFg)),
          ),
          PopupMenuButton<String>(
            tooltip: 'Mais opções',
            icon: const Icon(Icons.more_vert, color: AppColors.darkGray),
            onSelected: (value) => switch (value) {
              'history' => onHistory(),
              'edit' => onEdit(),
              _ => onDelete(),
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'history',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.history),
                  title: Text('Histórico'),
                ),
              ),
              PopupMenuItem(
                value: 'edit',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.edit_outlined),
                  title: Text('Editar'),
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.delete_outline, color: AppColors.danger),
                  title: Text('Excluir',
                      style: TextStyle(color: AppColors.danger)),
                ),
              ),
            ],
          ),
        ]),
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 4),
            Semantics(
              label: 'Nível do estoque: ${item.quantity} de mínimo '
                  '${item.minimumQuantity}',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: level,
                  minHeight: 7,
                  color: barColor,
                  backgroundColor: const Color(0xFFF1EFE8),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: Text.rich(TextSpan(
                  style: const TextStyle(
                      fontSize: 12.5, color: AppColors.darkGray),
                  children: [
                    TextSpan(
                      text: '${item.quantity}',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: item.isOutOfStock
                              ? AppColors.danger
                              : AppColors.graphite),
                    ),
                    TextSpan(
                        text: ' em estoque · mínimo ${item.minimumQuantity}'),
                  ],
                )),
              ),
              Text('${currency(item.costPrice)} un.',
                  style: const TextStyle(
                      fontSize: 12.5, color: AppColors.darkGray)),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              _MoveButton(
                icon: Icons.add,
                label: 'Entrada',
                background: const Color(0xFFEAF3DE),
                foreground: const Color(0xFF27500A),
                onTap: onEntry,
              ),
              const SizedBox(width: 8),
              // Sem saldo não há o que retirar: o botão fica desativado.
              _MoveButton(
                icon: Icons.remove,
                label: 'Saída',
                onTap: item.quantity > 0 ? onExit : null,
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// Botão de entrada/saída do card de material.
class _MoveButton extends StatelessWidget {
  const _MoveButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.background = const Color(0xFFF4F4F5),
    this.foreground = AppColors.graphite,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final fg = enabled ? foreground : AppColors.mediumGray;
    return Expanded(
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700, color: fg)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Formulário de material. Na edição a quantidade não aparece: ela só muda
/// por Entrada/Saída, para o histórico de movimentações ficar correto.
class _MaterialFormSheet extends StatefulWidget {
  const _MaterialFormSheet({this.material});

  final MaterialItem? material;

  @override
  State<_MaterialFormSheet> createState() => _MaterialFormSheetState();
}

class _MaterialFormSheetState extends State<_MaterialFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _cost;
  late final TextEditingController _initial;
  late final TextEditingController _minimum;
  AutovalidateMode _autovalidate = AutovalidateMode.disabled;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.material != null;

  @override
  void initState() {
    super.initState();
    final material = widget.material;
    _name = TextEditingController(text: material?.name ?? '');
    _cost = TextEditingController(
        text: material == null || material.costPrice == 0
            ? ''
            : CurrencyInputFormatter.format(material.costPrice));
    _initial = TextEditingController(text: '0');
    _minimum = TextEditingController(text: '${material?.minimumQuantity ?? 0}');
    for (final controller in [_cost, _initial, _minimum]) {
      controller.addListener(_refresh);
    }
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _name.dispose();
    _cost.dispose();
    _initial.dispose();
    _minimum.dispose();
    super.dispose();
  }

  int get _quantity =>
      _editing ? widget.material!.quantity : int.tryParse(_initial.text) ?? 0;
  int get _min => int.tryParse(_minimum.text) ?? 0;

  Future<void> _save() async {
    setState(() {
      _autovalidate = AutovalidateMode.onUserInteraction;
      _error = null;
    });
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final cost = CurrencyInputFormatter.parse(_cost.text);
    try {
      if (_editing) {
        final material = widget.material!;
        await AppData.updateMaterial(MaterialItem(
          id: material.id,
          name: _name.text.trim(),
          quantity: material.quantity,
          minimumQuantity: _min,
          costPrice: cost,
        ));
      } else {
        final created = await AppData.addMaterial(MaterialItem(
          name: _name.text.trim(),
          quantity: 0,
          minimumQuantity: _min,
          costPrice: cost,
        ));
        // A quantidade inicial entra como movimentação, para aparecer no
        // histórico como "Estoque inicial".
        if (_quantity > 0) {
          await AppData.moveStock(
            material: created,
            type: StockMovementType.entry,
            quantity: _quantity,
            reason: 'Estoque inicial',
          );
        }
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
    final preview = MaterialItem(
      name: _name.text,
      quantity: _quantity,
      minimumQuantity: _min,
      costPrice: CurrencyInputFormatter.parse(_cost.text),
    );
    final (statusLabel, statusColor) = preview.isOutOfStock
        ? ('Em falta', AppColors.danger)
        : preview.isLowStock
            ? ('Baixo', const Color(0xFF854F0B))
            : ('Ok', const Color(0xFF27500A));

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
                icon: _editing
                    ? Icons.edit_note_outlined
                    : Icons.add_box_outlined,
                title: _editing ? 'Editar material' : 'Novo material',
                subtitle: 'Nome e estoque mínimo são obrigatórios',
              ),
              const FormSectionTitle('Material'),
              TextFormField(
                controller: _name,
                autofocus: !_editing,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                validator: (value) => (value ?? '').trim().isEmpty
                    ? 'Informe o nome do material'
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Nome *',
                  hintText: 'Ex.: Tubo de aço 30x30',
                  prefixIcon: Icon(Icons.category_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _cost,
                keyboardType: TextInputType.number,
                inputFormatters: [CurrencyInputFormatter()],
                decoration: const InputDecoration(
                  labelText: 'Preço de custo (por unidade)',
                  hintText: '0,00',
                  prefixText: 'R\$ ',
                  prefixIcon: Icon(Icons.payments_outlined),
                ),
              ),
              const FormSectionTitle('Quantidades'),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (!_editing) ...[
                  Expanded(
                    child: IntStepperField(
                      controller: _initial,
                      // Rótulos curtos: com os botões − e + lado a lado,
                      // textos longos ficavam cortados ("Quantidade i…").
                      label: 'Inicial',
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: IntStepperField(
                    controller: _minimum,
                    label: 'Mínimo *',
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'Informe o mínimo'
                        : null,
                  ),
                ),
              ]),
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
                child: Text(
                  'Quando o saldo chegar ao mínimo, o app avisa que é hora de repor.',
                  style: TextStyle(fontSize: 12, color: AppColors.darkGray),
                ),
              ),
              FormPreviewBox(
                child: Row(children: [
                  Text(statusLabel,
                      style: TextStyle(
                          fontWeight: FontWeight.w700, color: statusColor)),
                  Expanded(
                    child: Text(
                        ' · ${preview.quantity} de mínimo ${preview.minimumQuantity}',
                        style: const TextStyle(color: AppColors.darkGray)),
                  ),
                  Text(
                      '${Formatters.currency(preview.quantity * preview.costPrice)} em estoque',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.graphite)),
                ]),
              ),
              if (_error != null) FormErrorBanner(_error!),
              FormSaveButton(
                label: _editing ? 'Salvar alterações' : 'Salvar material',
                saving: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Formulário de entrada/saída de estoque.
class _MovementSheet extends StatefulWidget {
  const _MovementSheet({required this.material, required this.initialType});

  final MaterialItem material;
  final StockMovementType initialType;

  @override
  State<_MovementSheet> createState() => _MovementSheetState();
}

class _MovementSheetState extends State<_MovementSheet> {
  final _formKey = GlobalKey<FormState>();
  final _quantity = TextEditingController(text: '1');
  final _reason = TextEditingController();
  late StockMovementType _type;
  Budget? _budget;
  AutovalidateMode _autovalidate = AutovalidateMode.disabled;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
    _quantity.addListener(_refresh);
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _quantity.dispose();
    _reason.dispose();
    super.dispose();
  }

  bool get _entry => _type == StockMovementType.entry;
  int get _amount => int.tryParse(_quantity.text) ?? 0;

  String? _validateQuantity(String? _) {
    if (_amount <= 0) return 'Informe uma quantidade maior que zero';
    if (!_entry && _amount > widget.material.quantity) {
      return 'Saída maior que o saldo (${widget.material.quantity})';
    }
    return null;
  }

  Future<void> _save() async {
    setState(() {
      _autovalidate = AutovalidateMode.onUserInteraction;
      _error = null;
    });
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await AppData.moveStock(
        material: widget.material,
        type: _type,
        quantity: _amount,
        reason: _reason.text.trim().isEmpty
            ? (_entry ? 'Entrada de material' : 'Saída de material')
            : _reason.text.trim(),
        budgetId: _entry ? null : _budget?.id,
      );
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
    final material = widget.material;
    final next =
        _entry ? material.quantity + _amount : material.quantity - _amount;
    final nextColor = next < 0
        ? AppColors.danger
        : _entry
            ? const Color(0xFF27500A)
            : AppColors.graphite;
    final budgets = [...AppData.budgets]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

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
                icon: _entry ? Icons.add : Icons.remove,
                title: _entry ? 'Entrada de material' : 'Saída de material',
                subtitle: '${material.name} · saldo ${material.quantity}',
              ),
              const SizedBox(height: 16),
              SegmentedButton<StockMovementType>(
                segments: const [
                  ButtonSegment(
                      value: StockMovementType.entry,
                      label: Text('Entrada'),
                      icon: Icon(Icons.add)),
                  ButtonSegment(
                      value: StockMovementType.exit,
                      label: Text('Saída'),
                      icon: Icon(Icons.remove)),
                ],
                selected: {_type},
                onSelectionChanged: _saving
                    ? null
                    : (value) => setState(() => _type = value.first),
              ),
              const SizedBox(height: 16),
              IntStepperField(
                controller: _quantity,
                label: 'Quantidade *',
                validator: _validateQuantity,
                min: 1,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _reason,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Motivo',
                  hintText: _entry
                      ? 'Ex.: compra no fornecedor'
                      : 'Ex.: usado no portão do João',
                  prefixIcon: const Icon(Icons.notes_outlined),
                ),
              ),
              if (!_entry && budgets.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<Budget?>(
                  initialValue: _budget,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Usado no orçamento (opcional)',
                    prefixIcon: Icon(Icons.request_quote_outlined),
                  ),
                  items: [
                    const DropdownMenuItem<Budget?>(
                        value: null, child: Text('Sem orçamento')),
                    ...budgets.map((budget) => DropdownMenuItem<Budget?>(
                          value: budget,
                          child: Text(
                            // Nome do cliente e valor, em vez do número interno.
                            '${budget.clientName} · ${Formatters.currency(budget.finalValue)}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        )),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _budget = value),
                ),
              ],
              FormPreviewBox(
                child: Row(children: [
                  const Expanded(
                    child: Text('Saldo',
                        style: TextStyle(color: AppColors.darkGray)),
                  ),
                  Text('${material.quantity} → ',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                  Text('$next',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: nextColor)),
                ]),
              ),
              if (_error != null) FormErrorBanner(_error!),
              FormSaveButton(
                label: _entry ? 'Confirmar entrada' : 'Confirmar saída',
                saving: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
