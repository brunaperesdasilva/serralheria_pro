import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../core/app_card.dart';
import '../core/app_colors.dart';
import '../core/errors/error_message.dart';
import '../core/formatters.dart';
import '../core/widgets/app_state_view.dart';
import '../core/widgets/app_dialogs.dart';
import '../data/app_data.dart';
import '../domain/services/budget_pdf_service.dart';
import '../domain/services/budget_share_service.dart';
import '../models/budget.dart';
import 'budget_form_screen.dart';

class BudgetsScreen extends StatefulWidget {
  const BudgetsScreen({
    super.key,
    this.onBack,
    this.openFormOnStart = false,
    this.onFormOpened,
    this.initialClientId,
  });
  final VoidCallback? onBack;

  /// Quando verdadeiro, abre o formulário de novo orçamento ao exibir a tela.
  final bool openFormOnStart;
  final VoidCallback? onFormOpened;

  /// Cliente que já vem selecionado no formulário aberto por [openFormOnStart]
  /// (botão "Orçamento" do card de cliente).
  final int? initialClientId;

  @override
  State<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends State<BudgetsScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.openFormOnStart) {
      // Espera o primeiro quadro ser desenhado para poder abrir o formulário.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final clientId = widget.initialClientId;
        widget.onFormOpened?.call();
        _openForm(clientId: clientId);
      });
    }
  }

  String _currency(double value) => Formatters.currency(value);

  /// Filtro por estado selecionado nos chips do topo (nulo = todos).
  BudgetStatus? _statusFilter;

  String _date(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';

  /// Abre o formulário de orçamento em tela cheia (novo ou edição).
  Future<void> _openForm({Budget? budget, int? clientId}) async {
    if (AppData.clients.isEmpty) {
      _message('Cadastre um cliente antes de criar um orçamento.');
      return;
    }
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) =>
            BudgetFormScreen(budget: budget, initialClientId: clientId),
      ),
    );
    if (saved == true && mounted) {
      _message(budget == null
          ? 'Orçamento criado com sucesso!'
          : 'Orçamento atualizado com sucesso!');
    }
  }

  Future<void> _duplicate(Budget source) async {
    await AppData.addBudget(Budget(
      clientId: source.clientId,
      clientName: source.clientName,
      serviceDescription: source.serviceDescription,
      baseValue: source.baseValue,
      profitMargin: source.profitMargin,
      finalValue: source.finalValue,
      items:
          source.items.map((item) => BudgetItem.fromMap(item.toMap())).toList(),
      discount: source.discount,
      additionalValue: source.additionalValue,
      status: BudgetStatus.draft,
      validUntil: DateTime.now().add(const Duration(days: 15)),
      notes: source.notes,
    ));
    if (mounted) _message('Orçamento duplicado como rascunho.');
  }

  Future<void> _previewPdf(Budget budget) async {
    try {
      // Orçamentos antigos recebem número na primeira vez que geram o PDF.
      budget = await AppData.ensureBudgetNumber(budget);
      final client = AppData.clients
          .where((value) => value.id == budget.clientId)
          .firstOrNull;
      final bytes = await BudgetPdfService.generate(
        budget: budget,
        company: AppData.companyProfile,
        client: client,
      );
      await Printing.layoutPdf(
        name: BudgetPdfService.fileName(budget),
        onLayout: (_) async => bytes,
      );
    } catch (_) {
      if (mounted) _message('Não foi possível gerar o PDF. Tente novamente.');
    }
  }

  /// Gera o PDF e abre o compartilhamento do celular (WhatsApp, e-mail...).
  /// Se o orçamento ainda é rascunho, pergunta se deve marcá-lo como enviado.
  Future<void> _send(Budget budget) async {
    budget = await AppData.ensureBudgetNumber(budget);
    if (!mounted) return;
    final client = AppData.clients
        .where((value) => value.id == budget.clientId)
        .firstOrNull;
    if (client == null) {
      _message('Cliente do orçamento não foi encontrado.');
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    try {
      await BudgetShareService.sharePdf(
        budget: budget,
        company: AppData.companyProfile,
        client: client,
        sharePositionOrigin:
            box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (_) {
      if (mounted) _message('Não foi possível compartilhar o PDF.');
      return;
    }
    if (!mounted || budget.status != BudgetStatus.draft) return;
    final markAsSent = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.send_outlined, color: AppColors.primary),
        title: const Text('Orçamento enviado?'),
        content: Text(
            'Deseja marcar o orçamento de ${budget.clientName} como "Enviado"?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Agora não')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Marcar como enviado')),
        ],
      ),
    );
    if (markAsSent == true) await _changeStatus(budget, BudgetStatus.sent);
  }

  /// Muda só o estado do orçamento (Enviado, Aprovado, Recusado...) e salva.
  Future<void> _changeStatus(Budget budget, BudgetStatus status) async {
    // Trabalha numa cópia para não alterar a lista local se o salvamento falhar.
    final updated = Budget.fromMap(budget.toMap())..status = status;
    try {
      await AppData.updateBudget(updated);
      if (mounted) _message('Orçamento marcado como "${status.label}".');
    } catch (error) {
      if (mounted) _message(ErrorMessage.from(error));
    }
  }

  Future<void> _confirmDelete(Budget budget) async {
    final confirmed = await AppDialogs.confirmDelete(
      context,
      title: 'Excluir orçamento',
      message: 'Deseja excluir o orçamento de ${budget.clientName}?',
    );
    if (confirmed) await AppData.deleteBudget(budget.id!);
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final budgets = [...AppData.budgets]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final visible = _statusFilter == null
        ? budgets
        : budgets.where((budget) => budget.status == _statusFilter).toList();
    final open = budgets
        .where((budget) =>
            budget.status == BudgetStatus.draft ||
            budget.status == BudgetStatus.sent)
        .toList();
    final approved = budgets
        .where((budget) => budget.status == BudgetStatus.approved)
        .toList();
    double sum(List<Budget> values) =>
        values.fold<double>(0, (total, budget) => total + budget.finalValue);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: widget.onBack == null
            ? null
            : IconButton(
                onPressed: widget.onBack, icon: const Icon(Icons.arrow_back)),
        title: const Text('Orçamentos'),
      ),
      // Com a lista vazia, o botão "Novo orçamento" já aparece no centro da
      // tela; o botão flutuante só é exibido quando há orçamentos.
      floatingActionButton: budgets.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _openForm,
              icon: const Icon(Icons.add),
              label: const Text('Novo orçamento'),
            ),
      body: budgets.isEmpty
          ? AppStateView.empty(
              title: 'Nenhum orçamento cadastrado',
              message: 'Crie o primeiro orçamento para começar.',
              actionLabel: 'Novo orçamento',
              onAction: _openForm,
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 90),
              children: [
                Row(children: [
                  _SummaryTile(
                    label: 'Em aberto (${open.length})',
                    value: _currency(sum(open)),
                    background: const Color(0xFFFAEEDA),
                    labelColor: const Color(0xFF854F0B),
                    valueColor: const Color(0xFF633806),
                  ),
                  const SizedBox(width: 10),
                  _SummaryTile(
                    label: 'Aprovados (${approved.length})',
                    value: _currency(sum(approved)),
                    background: const Color(0xFFEAF3DE),
                    labelColor: const Color(0xFF3B6D11),
                    valueColor: const Color(0xFF27500A),
                  ),
                ]),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    _filterChip('Todos', null, budgets.length),
                    for (final status in BudgetStatus.values)
                      _filterChip(status.label, status,
                          budgets.where((b) => b.status == status).length),
                  ]),
                ),
                const SizedBox(height: 14),
                if (visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Text(
                      'Nenhum orçamento "${_statusFilter?.label ?? ''}".',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.darkGray),
                    ),
                  )
                else
                  ...visible.map((budget) => BudgetCard(
                        budget: budget,
                        currency: _currency,
                        date: _date,
                        onEdit: () => _openForm(budget: budget),
                        onDuplicate: () => _duplicate(budget),
                        onPdf: () => _previewPdf(budget),
                        onSend: () => _send(budget),
                        onStatusChange: (status) =>
                            _changeStatus(budget, status),
                        onDelete: () => _confirmDelete(budget),
                      )),
              ],
            ),
    );
  }

  Widget _filterChip(String label, BudgetStatus? status, int count) {
    final selected = _statusFilter == status;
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
        onSelected: (_) => setState(() => _statusFilter = status),
      ),
    );
  }
}

/// Bloco de resumo do topo (Em aberto / Aprovados).
class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.label,
    required this.value,
    required this.background,
    required this.labelColor,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color background;
  final Color labelColor;
  final Color valueColor;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(16),
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style: TextStyle(
                    fontSize: 12,
                    color: labelColor,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value,
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: valueColor)),
            ),
          ]),
        ),
      );
}

class BudgetCard extends StatelessWidget {
  const BudgetCard({
    super.key,
    required this.budget,
    required this.currency,
    required this.date,
    required this.onEdit,
    required this.onDuplicate,
    required this.onPdf,
    required this.onSend,
    required this.onStatusChange,
    required this.onDelete,
  });

  final Budget budget;
  final String Function(double) currency;
  final String Function(DateTime) date;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback onPdf;
  final VoidCallback onSend;
  final ValueChanged<BudgetStatus> onStatusChange;
  final VoidCallback onDelete;

  /// Cores (fundo, texto) da etiqueta de cada estado.
  static (Color, Color) statusColors(BudgetStatus status) => switch (status) {
        BudgetStatus.draft => (
            const Color(0xFFF1EFE8),
            const Color(0xFF444441)
          ),
        BudgetStatus.sent => (const Color(0xFFE6F1FB), const Color(0xFF0C447C)),
        BudgetStatus.approved => (
            const Color(0xFFEAF3DE),
            const Color(0xFF27500A)
          ),
        BudgetStatus.declined => (
            const Color(0xFFFCEBEB),
            const Color(0xFF791F1F)
          ),
      };

  @override
  Widget build(BuildContext context) {
    final (statusBg, statusFg) = statusColors(budget.status);
    final items = budget.items.length;
    final subtitle = [
      if (budget.code != null) 'Nº ${budget.code}',
      if (budget.serviceDescription.trim().isNotEmpty)
        budget.serviceDescription.trim(),
      '$items ${items == 1 ? 'item' : 'itens'}',
    ].join(' · ');
    final validity = _validity();

    return AppCard(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(16, 14, 6, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(budget.clientName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.graphite)),
              const SizedBox(height: 2),
              Text(subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12.5, color: AppColors.darkGray)),
            ]),
          ),
          const SizedBox(width: 8),
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(budget.status.label,
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: statusFg)),
          ),
          PopupMenuButton<String>(
            tooltip: 'Mais opções',
            icon: const Icon(Icons.more_vert, color: AppColors.darkGray),
            onSelected: (value) => switch (value) {
              'edit' => onEdit(),
              'duplicate' => onDuplicate(),
              'decline' => onStatusChange(BudgetStatus.declined),
              'draft' => onStatusChange(BudgetStatus.draft),
              _ => onDelete(),
            },
            itemBuilder: (context) => [
              _menuItem('edit', Icons.edit_outlined, 'Editar'),
              _menuItem('duplicate', Icons.copy_outlined, 'Duplicar'),
              if (budget.status != BudgetStatus.declined)
                _menuItem(
                    'decline', Icons.block_outlined, 'Marcar como recusado'),
              if (budget.status != BudgetStatus.draft)
                _menuItem('draft', Icons.undo_outlined, 'Voltar para rascunho'),
              _menuItem('delete', Icons.delete_outline, 'Excluir',
                  color: AppColors.danger),
            ],
          ),
        ]),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(currency(budget.finalValue),
                    style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary)),
              ),
            ),
            if (validity != null)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.schedule, size: 14, color: validity.$2),
                const SizedBox(width: 4),
                Text(validity.$1,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: validity.$2)),
              ]),
          ]),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: Row(children: _actions()),
        ),
      ]),
    );
  }

  /// Botões do card: o principal depende do estado do orçamento.
  List<Widget> _actions() {
    final pdf = _CardButton(
        icon: Icons.picture_as_pdf_outlined, label: 'Ver PDF', onTap: onPdf);
    return switch (budget.status) {
      BudgetStatus.draft => [
          _CardButton(
              icon: Icons.send_outlined,
              label: 'Enviar',
              primary: true,
              onTap: onSend),
          const SizedBox(width: 8),
          pdf,
        ],
      BudgetStatus.sent => [
          _CardButton(
              icon: Icons.check,
              label: 'Aprovar',
              background: const Color(0xFFEAF3DE),
              foreground: const Color(0xFF27500A),
              onTap: () => onStatusChange(BudgetStatus.approved)),
          const SizedBox(width: 8),
          pdf,
        ],
      _ => [
          pdf,
          const SizedBox(width: 8),
          _CardButton(
              icon: Icons.share_outlined, label: 'Compartilhar', onTap: onSend),
        ],
    };
  }

  /// Texto e cor da validade; só para orçamentos ainda em aberto.
  (String, Color)? _validity() {
    if (budget.status == BudgetStatus.approved ||
        budget.status == BudgetStatus.declined) {
      return null;
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final limit = DateTime(
        budget.validUntil.year, budget.validUntil.month, budget.validUntil.day);
    final days = limit.difference(today).inDays;
    if (days < 0) return ('vencido', AppColors.danger);
    if (days == 0) return ('vence hoje', const Color(0xFF854F0B));
    if (days <= 7) {
      return (
        'vence em $days ${days == 1 ? 'dia' : 'dias'}',
        const Color(0xFF854F0B)
      );
    }
    return ('válido até ${date(budget.validUntil)}', AppColors.darkGray);
  }

  PopupMenuItem<String> _menuItem(String value, IconData icon, String label,
          {Color? color}) =>
      PopupMenuItem(
        value: value,
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon, color: color),
          title: Text(label, style: TextStyle(color: color)),
        ),
      );
}

/// Botão largo usado nas ações do card de orçamento.
class _CardButton extends StatelessWidget {
  const _CardButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.background,
    this.foreground,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final bg =
        background ?? (primary ? AppColors.primary : const Color(0xFFF4F4F5));
    final fg = foreground ?? (primary ? Colors.white : AppColors.graphite);
    return Expanded(
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 6),
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700, color: fg)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
