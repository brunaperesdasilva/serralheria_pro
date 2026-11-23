import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_card.dart';
import '../core/app_colors.dart';
import '../core/errors/error_message.dart';
import '../core/formatters.dart';
import '../core/widgets/app_state_view.dart';
import '../core/widgets/app_dialogs.dart';
import '../core/widgets/form_widgets.dart';
import '../data/app_data.dart';
import '../domain/services/budget_share_service.dart';
import '../models/budget.dart';
import '../models/client.dart';
import '../models/schedule_item.dart';
import 'client_picker_sheet.dart';

/// Visões da agenda: próximos (agendados e em andamento), concluídos e todos.
enum _ScheduleView { upcoming, completed, all }

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({
    super.key,
    this.onBack,
    this.openFormOnStart = false,
    this.onFormOpened,
  });
  final VoidCallback? onBack;

  /// Quando verdadeiro, abre o formulário de novo agendamento ao exibir a tela.
  final bool openFormOnStart;
  final VoidCallback? onFormOpened;

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  _ScheduleView _view = _ScheduleView.upcoming;

  /// Segunda-feira da semana mostrada na faixa de dias.
  DateTime _weekStart = _mondayOf(DateTime.now());

  /// Dia tocado na faixa (nulo = mostra todos os dias).
  DateTime? _selectedDay;

  @override
  void initState() {
    super.initState();
    if (widget.openFormOnStart) {
      // Espera o primeiro quadro ser desenhado para poder abrir o formulário.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.onFormOpened?.call();
        _openForm();
      });
    }
  }

  /// Abre o formulário de agendamento (novo ou edição/reagendamento).
  Future<void> _openForm({ScheduleItem? item}) async {
    if (AppData.clients.isEmpty) {
      _message('Cadastre um cliente antes de criar um agendamento.');
      return;
    }
    final saved = await showFormSheet<ScheduleItem>(
      context: context,
      builder: (_) => _ScheduleFormSheet(item: item),
    );
    if (saved == null || !mounted) return;
    // Leva a agenda até o dia salvo, para o compromisso ficar visível.
    final at = saved.scheduledAt;
    setState(() {
      _view = saved.status == ScheduleStatus.completed ||
              saved.status == ScheduleStatus.cancelled
          ? _ScheduleView.all
          : _ScheduleView.upcoming;
      _selectedDay = at == null ? null : _dayOf(at);
      if (at != null) _weekStart = _mondayOf(at);
    });
    _message(item == null
        ? 'Compromisso agendado com sucesso!'
        : 'Compromisso atualizado com sucesso!');
  }

  /// Muda só o estado do compromisso (Iniciar, Concluir, Cancelar) e salva.
  Future<void> _changeStatus(ScheduleItem item, ScheduleStatus status) async {
    try {
      await AppData.updateSchedule(ScheduleItem(
        id: item.id,
        clientId: item.clientId,
        clientName: item.clientName,
        serviceDescription: item.serviceDescription,
        date: item.date,
        time: item.time,
        status: status,
        address: item.address,
        notes: item.notes,
        budgetId: item.budgetId,
      ));
      if (mounted) _message('Compromisso marcado como "${status.label}".');
    } catch (error) {
      if (mounted) _message(ErrorMessage.from(error));
    }
  }

  Future<void> _confirmDelete(ScheduleItem item) async {
    final confirmed = await AppDialogs.confirmDelete(
      context,
      title: 'Excluir agendamento',
      message: 'Excluir o compromisso de ${item.clientName}?',
    );
    if (confirmed) await AppData.deleteSchedule(item.id!);
  }

  /// Abre o endereço do serviço no Google Maps (app ou navegador).
  Future<void> _openMap(ScheduleItem item) async {
    final address = item.address.trim();
    if (address.isEmpty) {
      _message('Este compromisso não tem endereço cadastrado.');
      return;
    }
    final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query='
        '${Uri.encodeComponent(address)}');
    if (!await _launch(uri) && mounted) {
      _message('Não foi possível abrir o mapa.');
    }
  }

  /// Abre a conversa com o cliente do compromisso no WhatsApp.
  Future<void> _openWhatsApp(ScheduleItem item) async {
    final client =
        AppData.clients.where((value) => value.id == item.clientId).firstOrNull;
    final phone = client == null
        ? null
        : BudgetShareService.normalizedPhone(client.phone);
    if (phone == null) {
      _message('O cliente não tem um telefone válido cadastrado.');
      return;
    }
    if (!await _launch(Uri.parse('https://wa.me/$phone')) && mounted) {
      _message('Não foi possível abrir o WhatsApp.');
    }
  }

  Future<bool> _launch(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  // ---------- Datas ----------

  static DateTime _dayOf(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static DateTime _mondayOf(DateTime value) =>
      _dayOf(value).subtract(Duration(days: value.weekday - 1));

  static const _weekdayShort = [
    'Seg',
    'Ter',
    'Qua',
    'Qui',
    'Sex',
    'Sáb',
    'Dom'
  ];
  static const _weekdayLong = [
    'segunda',
    'terça',
    'quarta',
    'quinta',
    'sexta',
    'sábado',
    'domingo',
  ];
  static const _months = [
    'Janeiro',
    'Fevereiro',
    'Março',
    'Abril',
    'Maio',
    'Junho',
    'Julho',
    'Agosto',
    'Setembro',
    'Outubro',
    'Novembro',
    'Dezembro',
  ];

  /// Título do grupo: "Hoje · segunda, 16/11", "Amanhã · terça, 17/11",
  /// "Sexta, 13/11 · atrasado".
  String _groupTitle(DateTime? day, DateTime today) {
    if (day == null) return 'Sem data definida';
    final dayMonth =
        '${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}';
    final weekday = _weekdayLong[day.weekday - 1];
    if (day == today) return 'Hoje · $weekday, $dayMonth';
    if (day == today.add(const Duration(days: 1))) {
      return 'Amanhã · $weekday, $dayMonth';
    }
    final capitalized = '${weekday[0].toUpperCase()}${weekday.substring(1)}';
    final late = day.isBefore(today) && _view == _ScheduleView.upcoming;
    return '$capitalized, $dayMonth${late ? ' · atrasado' : ''}';
  }

  String _monthLabel() {
    final end = _weekStart.add(const Duration(days: 6));
    final start = _months[_weekStart.month - 1];
    if (end.month == _weekStart.month) return start;
    return '${start.substring(0, 3)}/${_months[end.month - 1].substring(0, 3)}';
  }

  @override
  Widget build(BuildContext context) {
    final today = _dayOf(DateTime.now());
    final all = AppData.schedules;

    final items = all.where((item) {
      final matchesView = switch (_view) {
        _ScheduleView.upcoming => item.status == ScheduleStatus.scheduled ||
            item.status == ScheduleStatus.inProgress,
        _ScheduleView.completed => item.status == ScheduleStatus.completed,
        _ScheduleView.all => true,
      };
      final at = item.scheduledAt;
      final matchesDay =
          _selectedDay == null || (at != null && _dayOf(at) == _selectedDay);
      return matchesView && matchesDay;
    }).toList()
      ..sort((a, b) {
        final aDate = a.scheduledAt ?? DateTime(2100);
        final bDate = b.scheduledAt ?? DateTime(2100);
        // Concluídos: os mais recentes primeiro; demais: em ordem cronológica.
        return _view == _ScheduleView.completed
            ? bDate.compareTo(aDate)
            : aDate.compareTo(bDate);
      });

    // Agrupa por dia, mantendo a ordem da lista.
    final groups = <DateTime?, List<ScheduleItem>>{};
    for (final item in items) {
      final at = item.scheduledAt;
      groups.putIfAbsent(at == null ? null : _dayOf(at), () => []).add(item);
    }

    // Dias da semana visível que têm algum compromisso não cancelado.
    final busyDays = all
        .where((item) =>
            item.scheduledAt != null && item.status != ScheduleStatus.cancelled)
        .map((item) => _dayOf(item.scheduledAt!))
        .toSet();
    final upcomingCount = all
        .where((item) =>
            item.status == ScheduleStatus.scheduled ||
            item.status == ScheduleStatus.inProgress)
        .length;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: widget.onBack == null
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back), onPressed: widget.onBack),
        title: const Text('Agenda'),
        actions: [
          TextButton(
            onPressed: () => setState(() {
              _weekStart = _mondayOf(DateTime.now());
              _selectedDay = null;
            }),
            child: Text(_monthLabel()),
          ),
          const SizedBox(width: 8),
        ],
      ),
      // Com a agenda vazia, o botão "Novo agendamento" já aparece no centro
      // da tela; o botão flutuante só é exibido quando há compromissos.
      floatingActionButton: all.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _openForm,
              icon: const Icon(Icons.add),
              label: const Text('Agendar'),
            ),
      body: all.isEmpty
          ? AppStateView.empty(
              title: 'Nenhum compromisso agendado',
              message: 'Organize seus serviços, visitas e prazos aqui.',
              actionLabel: 'Novo agendamento',
              onAction: _openForm,
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
              children: [
                _weekStrip(today, busyDays),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    _viewChip(
                        'Próximos $upcomingCount', _ScheduleView.upcoming),
                    _viewChip('Concluídos', _ScheduleView.completed),
                    _viewChip('Todos', _ScheduleView.all),
                  ]),
                ),
                const SizedBox(height: 8),
                if (items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Text(
                      _selectedDay == null
                          ? 'Nenhum compromisso neste filtro.'
                          : 'Nenhum compromisso neste dia. Toque no dia de novo para ver todos.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.darkGray),
                    ),
                  )
                else
                  for (final entry in groups.entries) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                      child: Text(
                        _groupTitle(entry.key, today),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: entry.key != null &&
                                  entry.key!.isBefore(today) &&
                                  _view == _ScheduleView.upcoming
                              ? AppColors.danger
                              : AppColors.darkGray,
                        ),
                      ),
                    ),
                    ...entry.value.map((item) => ScheduleCard(
                          item: item,
                          onEdit: () => _openForm(item: item),
                          onDelete: () => _confirmDelete(item),
                          onStatusChanged: (status) =>
                              _changeStatus(item, status),
                          onMap: () => _openMap(item),
                          onWhatsApp: () => _openWhatsApp(item),
                        )),
                  ],
              ],
            ),
    );
  }

  /// Faixa com os 7 dias da semana; o ponto indica dia com compromisso.
  Widget _weekStrip(DateTime today, Set<DateTime> busyDays) => AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Row(children: [
          IconButton(
            tooltip: 'Semana anterior',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.chevron_left),
            onPressed: () => setState(() {
              _weekStart = _weekStart.subtract(const Duration(days: 7));
              _selectedDay = null;
            }),
          ),
          for (var i = 0; i < 7; i++)
            Expanded(
                child: _dayCell(
                    _weekStart.add(Duration(days: i)), today, busyDays)),
          IconButton(
            tooltip: 'Próxima semana',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.chevron_right),
            onPressed: () => setState(() {
              _weekStart = _weekStart.add(const Duration(days: 7));
              _selectedDay = null;
            }),
          ),
        ]),
      );

  Widget _dayCell(DateTime day, DateTime today, Set<DateTime> busyDays) {
    final selected = _selectedDay == day;
    final isToday = day == today;
    final foreground = selected ? Colors.white : AppColors.graphite;
    return Semantics(
      button: true,
      selected: selected,
      label: '${_weekdayLong[day.weekday - 1]}, dia ${day.day}'
          '${busyDays.contains(day) ? ', com compromisso' : ''}',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        // Tocar no dia filtra; tocar de novo volta a mostrar todos.
        onTap: () => setState(() => _selectedDay = selected ? null : day),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : null,
            borderRadius: BorderRadius.circular(12),
            border: isToday && !selected
                ? Border.all(color: AppColors.primary, width: 1.2)
                : null,
          ),
          child: Column(children: [
            Text(_weekdayShort[day.weekday - 1],
                style: TextStyle(
                    fontSize: 10.5,
                    color: selected ? Colors.white : AppColors.darkGray)),
            const SizedBox(height: 2),
            Text('${day.day}',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: foreground)),
            const SizedBox(height: 3),
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: busyDays.contains(day)
                    ? (selected ? Colors.white : AppColors.primary)
                    : Colors.transparent,
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _viewChip(String label, _ScheduleView view) {
    final selected = _view == view;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        labelStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: selected ? AppColors.primary : AppColors.graphite,
        ),
        side: BorderSide(
            color: selected ? AppColors.primary : AppColors.lightGray),
        onSelected: (_) => setState(() => _view = view),
      ),
    );
  }
}

class ScheduleCard extends StatelessWidget {
  const ScheduleCard({
    super.key,
    required this.item,
    required this.onEdit,
    required this.onDelete,
    required this.onStatusChanged,
    required this.onMap,
    required this.onWhatsApp,
  });

  final ScheduleItem item;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<ScheduleStatus> onStatusChanged;
  final VoidCallback onMap;
  final VoidCallback onWhatsApp;

  /// Cores (fundo, texto) da etiqueta de cada estado.
  static (Color, Color) statusColors(ScheduleStatus status) => switch (status) {
        ScheduleStatus.scheduled => (
            const Color(0xFFE6F1FB),
            const Color(0xFF0C447C)
          ),
        ScheduleStatus.inProgress => (
            const Color(0xFFFAEEDA),
            const Color(0xFF633806)
          ),
        ScheduleStatus.completed => (
            const Color(0xFFEAF3DE),
            const Color(0xFF27500A)
          ),
        ScheduleStatus.cancelled => (
            const Color(0xFFF1EFE8),
            const Color(0xFF444441)
          ),
      };

  @override
  Widget build(BuildContext context) {
    final (statusBg, statusFg) = statusColors(item.status);
    final details = [
      item.serviceDescription.trim(),
      if (item.address.trim().isNotEmpty) item.address.trim(),
    ].where((value) => value.isNotEmpty).join(' · ');
    final budget = item.budgetId == null
        ? null
        : AppData.budgets
            .where((value) => value.id == item.budgetId)
            .firstOrNull;
    final finished = item.status == ScheduleStatus.completed ||
        item.status == ScheduleStatus.cancelled;

    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 58,
          height: 58,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(item.time,
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Text(item.clientName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.graphite)),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                    color: statusBg, borderRadius: BorderRadius.circular(12)),
                child: Text(item.status.label,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: statusFg)),
              ),
            ]),
            if (details.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(details,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12.5, color: AppColors.darkGray)),
            ],
            if (item.notes.trim().isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(item.notes.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12,
                      fontStyle: FontStyle.italic,
                      color: AppColors.darkGray)),
            ],
            if (item.budgetId != null) ...[
              const SizedBox(height: 4),
              Row(children: [
                const Icon(Icons.request_quote_outlined,
                    size: 15, color: AppColors.primary),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    // Mostra o estado e o valor do orçamento, e não o número
                    // interno (que é um identificador muito longo).
                    budget == null
                        ? 'Orçamento vinculado'
                        : 'Orçamento ${budget.status.label.toLowerCase()} · '
                            '${Formatters.currency(budget.finalValue)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary),
                  ),
                ),
              ]),
            ],
            const SizedBox(height: 10),
            Row(children: [
              if (item.status == ScheduleStatus.scheduled)
                _ScheduleButton(
                  icon: Icons.play_arrow_rounded,
                  label: 'Iniciar',
                  primary: true,
                  onTap: () => onStatusChanged(ScheduleStatus.inProgress),
                )
              else if (item.status == ScheduleStatus.inProgress)
                _ScheduleButton(
                  icon: Icons.check,
                  label: 'Concluir',
                  background: const Color(0xFFEAF3DE),
                  foreground: const Color(0xFF27500A),
                  onTap: () => onStatusChanged(ScheduleStatus.completed),
                ),
              if (!finished) const SizedBox(width: 6),
              _ScheduleButton(
                icon: Icons.map_outlined,
                label: 'Mapa',
                onTap: item.address.trim().isEmpty ? null : onMap,
              ),
              const SizedBox(width: 6),
              Material(
                color: const Color(0xFFF4F4F5),
                borderRadius: BorderRadius.circular(12),
                child: PopupMenuButton<String>(
                  tooltip: 'Mais opções',
                  icon: const Icon(Icons.more_vert, color: AppColors.graphite),
                  onSelected: (value) => switch (value) {
                    'edit' => onEdit(),
                    'whatsapp' => onWhatsApp(),
                    'cancel' => onStatusChanged(ScheduleStatus.cancelled),
                    'reopen' => onStatusChanged(ScheduleStatus.scheduled),
                    _ => onDelete(),
                  },
                  itemBuilder: (context) => [
                    _menuItem('edit', Icons.event_repeat, 'Editar / reagendar'),
                    _menuItem(
                        'whatsapp', Icons.chat_outlined, 'WhatsApp do cliente'),
                    if (!finished)
                      _menuItem('cancel', Icons.event_busy_outlined,
                          'Cancelar compromisso'),
                    if (finished)
                      _menuItem('reopen', Icons.undo_outlined,
                          'Voltar para agendado'),
                    _menuItem('delete', Icons.delete_outline, 'Excluir',
                        color: AppColors.danger),
                  ],
                ),
              ),
            ]),
          ]),
        ),
      ]),
    );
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

/// Botão do card de compromisso (Iniciar, Concluir, Mapa).
class _ScheduleButton extends StatelessWidget {
  const _ScheduleButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.background,
    this.foreground,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final bg =
        background ?? (primary ? AppColors.primary : const Color(0xFFF4F4F5));
    final fg = !enabled
        ? AppColors.mediumGray
        : foreground ?? (primary ? Colors.white : AppColors.graphite);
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
              const SizedBox(width: 5),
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

/// Formulário de agendamento. Um compromisso novo começa sempre como
/// "Agendado"; o estado muda depois pelos botões Iniciar/Concluir do card.
class _ScheduleFormSheet extends StatefulWidget {
  const _ScheduleFormSheet({this.item});

  /// Compromisso em edição; nulo quando é um agendamento novo.
  final ScheduleItem? item;

  @override
  State<_ScheduleFormSheet> createState() => _ScheduleFormSheetState();
}

class _ScheduleFormSheetState extends State<_ScheduleFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _service;
  late final TextEditingController _address;
  late final TextEditingController _notes;
  Client? _client;
  Budget? _budget;
  late DateTime _date;
  late TimeOfDay _time;
  AutovalidateMode _autovalidate = AutovalidateMode.disabled;
  bool _saving = false;
  String? _error;

  /// Horários mais usados, oferecidos como atalho.
  static const _quickTimes = [
    TimeOfDay(hour: 8, minute: 0),
    TimeOfDay(hour: 9, minute: 0),
    TimeOfDay(hour: 13, minute: 30),
  ];

  bool get _editing => widget.item != null;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _client = item == null
        ? null
        : AppData.clients
                .where((client) => client.id == item.clientId)
                .firstOrNull ??
            AppData.clients
                .where((client) => client.name == item.clientName)
                .firstOrNull;
    _budget = AppData.budgets
        .where(
            (budget) => item?.budgetId != null && budget.id == item!.budgetId)
        .firstOrNull;
    final scheduledAt = item?.scheduledAt;
    final tomorrow = _today().add(const Duration(days: 1));
    _date = scheduledAt == null ? tomorrow : _dayOf(scheduledAt);
    _time = scheduledAt == null
        ? const TimeOfDay(hour: 9, minute: 0)
        : TimeOfDay.fromDateTime(scheduledAt);
    _service = TextEditingController(text: item?.serviceDescription ?? '');
    _address = TextEditingController(text: item?.address ?? '');
    _notes = TextEditingController(text: item?.notes ?? '');
  }

  @override
  void dispose() {
    _service.dispose();
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }

  static DateTime _dayOf(DateTime value) =>
      DateTime(value.year, value.month, value.day);
  static DateTime _today() => _dayOf(DateTime.now());

  static String _formatDate(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
  static String _formatTime(TimeOfDay value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  Future<void> _pickClient() async {
    final client = await showFormSheet<Client>(
      context: context,
      builder: (_) => const ClientPickerSheet(),
    );
    if (client == null) return;
    setState(() {
      if (client.id != _client?.id) _budget = null;
      _client = client;
      // Sugere o endereço do cliente se o campo ainda estiver vazio.
      if (_address.text.trim().isEmpty) _address.text = client.address;
    });
  }

  void _selectBudget(Budget? budget) {
    setState(() {
      _budget = budget;
      if (budget != null && _service.text.trim().isEmpty) {
        // Usa só os itens de serviço; os materiais não descrevem o trabalho.
        final services = budget.items
            .where((item) => item.type == BudgetItemType.service)
            .map((item) => item.description.trim())
            .where((description) => description.isNotEmpty)
            .toList();
        _service.text =
            services.isEmpty ? budget.serviceDescription : services.join(', ');
      }
    });
  }

  Future<void> _pickDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1825)),
    );
    if (selected != null) setState(() => _date = selected);
  }

  Future<void> _pickTime() async {
    final selected = await showTimePicker(context: context, initialTime: _time);
    if (selected != null) setState(() => _time = selected);
  }

  Future<void> _save() async {
    setState(() {
      _autovalidate = AutovalidateMode.onUserInteraction;
      _error = _client == null ? 'Selecione o cliente do compromisso.' : null;
    });
    final valid = _formKey.currentState?.validate() ?? false;
    if (!valid || _client == null) return;

    setState(() => _saving = true);
    final value = ScheduleItem(
      id: widget.item?.id,
      clientId: _client!.id,
      clientName: _client!.name,
      serviceDescription: _service.text.trim(),
      date: _formatDate(_date),
      time: _formatTime(_time),
      // Na edição mantém o estado atual; novo começa como "Agendado".
      status: widget.item?.status ?? ScheduleStatus.scheduled,
      address: _address.text.trim(),
      notes: _notes.text.trim(),
      budgetId: _budget?.id,
    );
    try {
      if (_editing) {
        await AppData.updateSchedule(value);
      } else {
        await AppData.addSchedule(value);
      }
      if (mounted) Navigator.pop(context, value);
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
    final today = _today();
    final tomorrow = today.add(const Duration(days: 1));
    final customDate = _date != today && _date != tomorrow;
    final customTime = !_quickTimes.contains(_time);
    final clientBudgets = _client == null
        ? <Budget>[]
        : (AppData.budgets
            .where((budget) =>
                budget.clientId == _client!.id ||
                budget.clientName == _client!.name)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt)));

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
                    ? Icons.edit_calendar_outlined
                    : Icons.calendar_month_outlined,
                title: _editing ? 'Editar / reagendar' : 'Novo agendamento',
                subtitle: 'Cliente, serviço, data e hora',
              ),
              const FormSectionTitle('Quem e o quê'),
              _clientField(),
              if (clientBudgets.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<Budget?>(
                  initialValue:
                      clientBudgets.contains(_budget) ? _budget : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Orçamento (opcional)',
                    prefixIcon: Icon(Icons.request_quote_outlined),
                  ),
                  items: [
                    const DropdownMenuItem<Budget?>(
                        value: null, child: Text('Sem orçamento')),
                    ...clientBudgets.map((budget) => DropdownMenuItem<Budget?>(
                          value: budget,
                          child: Text(
                            '${budget.serviceDescription} · ${Formatters.currency(budget.finalValue)}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        )),
                  ],
                  onChanged: _selectBudget,
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _service,
                textCapitalization: TextCapitalization.sentences,
                validator: (value) => (value ?? '').trim().isEmpty
                    ? 'Informe o serviço ou compromisso'
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Serviço *',
                  hintText: 'Ex.: Instalação do portão',
                  prefixIcon: Icon(Icons.handyman_outlined),
                ),
              ),
              const FormSectionTitle('Quando'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                _choice('Hoje', _date == today,
                    () => setState(() => _date = today)),
                _choice('Amanhã', _date == tomorrow,
                    () => setState(() => _date = tomorrow)),
                _choice(customDate ? _formatDate(_date) : 'Outra data',
                    customDate, _pickDate,
                    icon: Icons.calendar_month_outlined),
              ]),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final time in _quickTimes)
                  _choice(_formatTime(time), _time == time,
                      () => setState(() => _time = time)),
                _choice(customTime ? _formatTime(_time) : 'Outro horário',
                    customTime, _pickTime,
                    icon: Icons.schedule),
              ]),
              const FormSectionTitle('Onde'),
              TextFormField(
                controller: _address,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Endereço do serviço',
                  hintText: 'Rua, número, bairro, cidade',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notes,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Observações',
                  hintText: 'Ex.: levar furadeira de impacto',
                  alignLabelWithHint: true,
                ),
              ),
              if (_error != null) FormErrorBanner(_error!),
              FormSaveButton(
                label: _editing ? 'Salvar alterações' : 'Agendar',
                saving: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _clientField() {
    final client = _client;
    return Material(
      color: const Color(0xFFFCFCFD),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: const BorderSide(color: AppColors.lightGray),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: _pickClient,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: AppColors.primary.withValues(alpha: 0.09),
              child: client == null
                  ? const Icon(Icons.person_search_outlined,
                      color: AppColors.primary, size: 20)
                  : Text(_initialsOf(client.name),
                      style: const TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                          fontSize: 13)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(client?.name ?? 'Selecionar cliente *',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight:
                          client == null ? FontWeight.w400 : FontWeight.w600,
                      color: client == null
                          ? AppColors.darkGray
                          : AppColors.graphite)),
            ),
            Text(client == null ? 'Escolher' : 'Trocar',
                style: const TextStyle(
                    color: AppColors.primary, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }

  Widget _choice(String label, bool selected, VoidCallback onTap,
          {IconData? icon}) =>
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
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: selected ? AppColors.primary : AppColors.graphite,
        ),
        side: BorderSide(
            color: selected ? AppColors.primary : AppColors.lightGray),
        onSelected: (_) => onTap(),
      );

  static String _initialsOf(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    return parts.length > 1
        ? '${parts.first[0]}${parts.last[0]}'.toUpperCase()
        : parts.first[0].toUpperCase();
  }
}
