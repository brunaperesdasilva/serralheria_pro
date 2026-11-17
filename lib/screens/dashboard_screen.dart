import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_card.dart';
import '../core/app_colors.dart';
import '../core/formatters.dart';
import '../core/sync_status.dart';
import '../core/widgets/company_avatar.dart';
import '../data/app_data.dart';
import '../models/budget.dart';
import '../models/material_item.dart';
import '../models/schedule_item.dart';
import 'profile_screen.dart';

/// Tela "Início": resumo do negócio com cabeçalho na cor da marca,
/// faturamento do mês, indicadores, atalhos de cadastro e próximo compromisso.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    this.revision = 0,
    required this.onNavigate,
    required this.onCreate,
  });

  final int revision;

  /// Troca para a aba [index] (0 Início, 1 Clientes, 2 Orçamentos,
  /// 3 Estoque, 4 Agenda).
  final ValueChanged<int> onNavigate;

  /// Troca para a aba [index] já abrindo o formulário de cadastro.
  final ValueChanged<int> onCreate;

  static const _headerColor = AppColors.primary;
  static const _headerColorDark = Color(0xFF5E1218);

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final topInset = MediaQuery.paddingOf(context).top;

    final previousMonth = DateTime(now.year, now.month - 1);
    final approvedThisMonth = _approvedIn(now.year, now.month);
    final approvedLastMonth =
        _approvedIn(previousMonth.year, previousMonth.month);
    final pending = AppData.budgets
        .where((item) =>
            item.status == BudgetStatus.draft ||
            item.status == BudgetStatus.sent)
        .length;
    final servicesToday = AppData.schedules.where((item) {
      final date = item.scheduledAt;
      return date != null &&
          _sameDay(date, now) &&
          item.status != ScheduleStatus.cancelled;
    }).length;
    final expiring = AppData.budgets.where((item) {
      final days = item.validUntil.difference(now).inDays;
      return item.status != BudgetStatus.approved &&
          item.status != BudgetStatus.declined &&
          days >= 0 &&
          days <= 7;
    }).length;
    final lowStock = AppData.materials
        .where((item) => item.needsAttention)
        .toList()
      ..sort((a, b) => a.quantity.compareTo(b.quantity));
    final next = _nextSchedule(now);

    // Ícones da barra de status em branco, pois o cabeçalho é escuro.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Stack(children: [
              // Fundo do cabeçalho; o card de faturamento fica metade
              // sobre ele e metade sobre o fundo da tela.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: topInset + 168,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [_headerColor, _headerColorDark],
                    ),
                    borderRadius:
                        BorderRadius.vertical(bottom: Radius.circular(28)),
                  ),
                ),
              ),
              _content(
                padding: EdgeInsets.fromLTRB(18, topInset + 18, 18, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _header(context, now),
                    const SizedBox(height: 10),
                    const _SyncBadge(),
                    const SizedBox(height: 22),
                    _revenueCard(context, approvedThisMonth, approvedLastMonth,
                        previousMonth),
                  ],
                ),
              ),
            ]),
            _content(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    _MiniMetric(
                      icon: Icons.pending_actions_outlined,
                      color: AppColors.warning,
                      value: '$pending',
                      label: 'Pendentes',
                      onTap: () => onNavigate(2),
                    ),
                    const SizedBox(width: 10),
                    _MiniMetric(
                      icon: Icons.handyman_outlined,
                      color: const Color(0xFF3568A8),
                      value: '$servicesToday',
                      label: 'Serviços hoje',
                      onTap: () => onNavigate(4),
                    ),
                    const SizedBox(width: 10),
                    _MiniMetric(
                      icon: Icons.warning_amber_outlined,
                      color: AppColors.danger,
                      value: '${lowStock.length}',
                      label: 'Estoque baixo',
                      onTap: () => onNavigate(3),
                    ),
                  ]),
                  const SizedBox(height: 24),
                  _sectionHeader(context, 'Criar novo'),
                  const SizedBox(height: 12),
                  Row(children: [
                    _CreateAction(
                      icon: Icons.note_add_outlined,
                      label: 'Orçamento',
                      highlighted: true,
                      onTap: () => onCreate(2),
                    ),
                    _CreateAction(
                      icon: Icons.person_add_alt_outlined,
                      label: 'Cliente',
                      onTap: () => onCreate(1),
                    ),
                    _CreateAction(
                      icon: Icons.edit_calendar_outlined,
                      label: 'Agendar',
                      onTap: () => onCreate(4),
                    ),
                    _CreateAction(
                      icon: Icons.inventory_2_outlined,
                      label: 'Material',
                      onTap: () => onCreate(3),
                    ),
                  ]),
                  const SizedBox(height: 24),
                  _sectionHeader(context, 'Próximo compromisso',
                      action: 'Ver agenda', onTap: () => onNavigate(4)),
                  const SizedBox(height: 10),
                  _nextScheduleCard(next, now),
                  const SizedBox(height: 24),
                  _sectionHeader(context, 'Atenção necessária',
                      action: lowStock.isEmpty ? null : 'Ver estoque',
                      onTap: lowStock.isEmpty ? null : () => onNavigate(3)),
                  const SizedBox(height: 10),
                  _attentionCard(lowStock, expiring),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Centraliza o conteúdo e limita a largura em telas grandes (tablets).
  Widget _content({required EdgeInsets padding, required Widget child}) =>
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Padding(padding: padding, child: child),
        ),
      );

  Widget _header(BuildContext context, DateTime now) {
    final profile = AppData.companyProfile;
    final company =
        profile.companyName.isEmpty ? 'Serralheria Pro' : profile.companyName;
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_longDate(now),
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.82), fontSize: 13)),
          const SizedBox(height: 3),
          Text('${_greeting(now)}, $company',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  height: 1.2)),
        ]),
      ),
      const SizedBox(width: 12),
      Semantics(
        button: true,
        label: 'Abrir perfil da empresa',
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const ProfileScreen())),
          child: CompanyAvatar(
            radius: 22,
            logoBase64: profile.logoBase64,
            fallback: _initials(company),
          ),
        ),
      ),
    ]);
  }

  Widget _revenueCard(BuildContext context, double current, double previous,
      DateTime previousMonth) {
    final approvedCount = AppData.budgets
        .where((item) =>
            item.status == BudgetStatus.approved &&
            _sameMonth(item.createdAt, DateTime.now()))
        .length;
    // A comparação só aparece quando houve faturamento no mês anterior.
    final variation =
        previous > 0 ? ((current - previous) / previous * 100).round() : null;

    return GestureDetector(
      onTap: () => onNavigate(2),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Faturamento do mês',
              style: TextStyle(fontSize: 13, color: AppColors.darkGray)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(_currency(current),
                style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary)),
          ),
          const SizedBox(height: 4),
          Text.rich(TextSpan(
            style: const TextStyle(fontSize: 12, color: AppColors.darkGray),
            children: [
              TextSpan(
                  text: approvedCount == 1
                      ? '1 orçamento aprovado'
                      : '$approvedCount orçamentos aprovados'),
              if (variation != null)
                TextSpan(
                  text: ' · ${variation >= 0 ? '↑' : '↓'} ${variation.abs()}% '
                      'vs. ${_months[previousMonth.month - 1]}',
                  style: TextStyle(
                      color:
                          variation >= 0 ? AppColors.success : AppColors.danger,
                      fontWeight: FontWeight.w600),
                ),
            ],
          )),
        ]),
      ),
    );
  }

  Widget _nextScheduleCard(ScheduleItem? item, DateTime now) {
    if (item == null) {
      return _emptyCard(
          Icons.event_available_outlined, 'Nenhum compromisso agendado.');
    }
    final date = item.scheduledAt!;
    final tomorrow = now.add(const Duration(days: 1));
    final dayLabel = _sameDay(date, now)
        ? 'HOJE'
        : _sameDay(date, tomorrow)
            ? 'AMANHÃ'
            : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}';
    final details = [
      item.serviceDescription,
      if (item.address.trim().isNotEmpty) item.address.trim(),
    ].join(' · ');

    return InkWell(
      onTap: () => onNavigate(4),
      borderRadius: BorderRadius.circular(20),
      child: AppCard(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Container(
            width: 64,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(children: [
              Text(dayLabel,
                  style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5)),
              const SizedBox(height: 2),
              Text(item.time,
                  style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 16,
                      fontWeight: FontWeight.w800)),
            ]),
          ),
          const SizedBox(width: 14),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.clientName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: AppColors.graphite)),
              const SizedBox(height: 3),
              Text(details,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12.5, color: AppColors.darkGray)),
            ]),
          ),
          const Icon(Icons.chevron_right, color: AppColors.mediumGray),
        ]),
      ),
    );
  }

  Widget _attentionCard(List<MaterialItem> lowStock, int expiring) {
    if (lowStock.isEmpty && expiring == 0) {
      return _emptyCard(Icons.check_circle_outline,
          'Tudo certo. Nenhuma pendência importante agora.',
          color: AppColors.success);
    }
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(children: [
        if (expiring > 0)
          _alertRow(
              Icons.schedule_outlined,
              '$expiring orçamento${expiring == 1 ? '' : 's'} perto da validade',
              AppColors.warning,
              () => onNavigate(2)),
        if (expiring > 0 && lowStock.isNotEmpty) const Divider(height: 20),
        if (lowStock.isNotEmpty)
          _alertRow(
              Icons.inventory_2_outlined,
              lowStock.length == 1
                  ? '${lowStock.first.name} precisa de reposição'
                  : '${lowStock.length} materiais precisam de reposição',
              AppColors.danger,
              () => onNavigate(3)),
      ]),
    );
  }

  Widget _alertRow(
          IconData icon, String text, Color color, VoidCallback onTap) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1), shape: BoxShape.circle),
              child: Icon(icon, color: color, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
            const Icon(Icons.chevron_right, color: AppColors.mediumGray),
          ]),
        ),
      );

  Widget _emptyCard(IconData icon, String text,
          {Color color = AppColors.mediumGray}) =>
      AppCard(
        padding: const EdgeInsets.all(18),
        child: Row(children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
              child: Text(text,
                  style: const TextStyle(color: AppColors.darkGray))),
        ]),
      );

  Widget _sectionHeader(BuildContext context, String title,
          {String? action, VoidCallback? onTap}) =>
      Row(children: [
        Expanded(
            child: Text(title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700, color: AppColors.graphite))),
        if (action != null) TextButton(onPressed: onTap, child: Text(action)),
      ]);

  // ---------- Cálculos ----------

  double _approvedIn(int year, int month) => AppData.budgets
      .where((item) =>
          item.status == BudgetStatus.approved &&
          item.createdAt.year == year &&
          item.createdAt.month == month)
      .fold<double>(0, (total, item) => total + item.finalValue);

  /// Próximo compromisso a partir de agora que não foi concluído nem cancelado.
  ScheduleItem? _nextSchedule(DateTime now) {
    final upcoming = AppData.schedules.where((item) {
      final date = item.scheduledAt;
      return date != null &&
          !date.isBefore(now.subtract(const Duration(minutes: 30))) &&
          item.status != ScheduleStatus.cancelled &&
          item.status != ScheduleStatus.completed;
    }).toList()
      ..sort((a, b) => a.scheduledAt!.compareTo(b.scheduledAt!));
    return upcoming.isEmpty ? null : upcoming.first;
  }

  // ---------- Formatação ----------

  static const _weekdays = [
    'Segunda-feira',
    'Terça-feira',
    'Quarta-feira',
    'Quinta-feira',
    'Sexta-feira',
    'Sábado',
    'Domingo',
  ];

  static const _months = [
    'janeiro',
    'fevereiro',
    'março',
    'abril',
    'maio',
    'junho',
    'julho',
    'agosto',
    'setembro',
    'outubro',
    'novembro',
    'dezembro',
  ];

  String _longDate(DateTime value) =>
      '${_weekdays[value.weekday - 1]}, ${value.day} de ${_months[value.month - 1]}';

  String _greeting(DateTime value) => value.hour < 12
      ? 'Bom dia'
      : value.hour < 18
          ? 'Boa tarde'
          : 'Boa noite';

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _sameMonth(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month;

  String _currency(double value) => Formatters.currency(value);

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    return parts.length > 1
        ? '${parts.first[0]}${parts[1][0]}'.toUpperCase()
        : parts.first[0].toUpperCase();
  }
}

/// Selo que mostra o estado da sincronização com o Firestore.
class _SyncBadge extends StatelessWidget {
  const _SyncBadge();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<SyncStatus>(
        valueListenable: AppSync.controller.status,
        builder: (context, status, _) {
          final (label, color) = switch (status) {
            SyncStatus.synced => ('Sincronizado', const Color(0xFF97C459)),
            SyncStatus.syncing => ('Sincronizando...', const Color(0xFFFAC775)),
            SyncStatus.offline => ('Offline', const Color(0xFFD3D1C7)),
            SyncStatus.error => (
                'Erro ao sincronizar',
                const Color(0xFFF09595)
              ),
          };
          return Semantics(
            label: 'Estado da sincronização: $label',
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration:
                      BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Text(label,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500)),
              ]),
            ),
          );
        },
      );
}

/// Indicador compacto: ícone em círculo colorido, número e rótulo.
class _MiniMetric extends StatelessWidget {
  const _MiniMetric({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String value;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: AppCard(
            padding: const EdgeInsets.all(12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    shape: BoxShape.circle),
                child: Icon(icon, color: color, size: 18),
              ),
              const SizedBox(height: 8),
              Text(value,
                  style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.graphite)),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      const TextStyle(fontSize: 11, color: AppColors.darkGray)),
            ]),
          ),
        ),
      );
}

/// Atalho de cadastro: abre direto o formulário da aba correspondente.
class _CreateAction extends StatelessWidget {
  const _CreateAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Semantics(
          button: true,
          label: 'Novo: $label',
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: highlighted
                        ? AppColors.primary
                        : AppColors.primary.withValues(alpha: 0.09),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Icon(icon,
                      color: highlighted ? Colors.white : AppColors.primary,
                      size: 24),
                ),
                const SizedBox(height: 7),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11.5, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
      );
}
