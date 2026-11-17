import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_card.dart';
import '../core/app_colors.dart';
import '../core/errors/error_message.dart';
import '../core/formatters.dart';
import '../core/input_formatters.dart';
import '../core/validation/form_validators.dart';
import '../core/widgets/app_dialogs.dart';
import '../core/widgets/form_widgets.dart';
import '../data/app_data.dart';
import '../domain/services/budget_share_service.dart';
import '../models/budget.dart';
import '../models/client.dart';

class ClientsScreen extends StatefulWidget {
  final VoidCallback? onBack;

  /// Quando verdadeiro, abre o formulário de novo cliente ao exibir a tela.
  final bool openFormOnStart;
  final VoidCallback? onFormOpened;

  /// Abre a aba Orçamentos com o formulário já preenchido com este cliente.
  final ValueChanged<Client>? onNewBudget;

  const ClientsScreen({
    super.key,
    this.onBack,
    this.openFormOnStart = false,
    this.onFormOpened,
    this.onNewBudget,
  });

  @override
  State<ClientsScreen> createState() => _ClientsScreenState();
}

class _ClientsScreenState extends State<ClientsScreen> {
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.openFormOnStart) {
      // Espera o primeiro quadro ser desenhado para poder abrir o formulário.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.onFormOpened?.call();
        openClientForm();
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Abre o formulário de cliente (novo ou edição). A mensagem de sucesso
  /// aparece depois que o formulário fecha, para não ficar escondida atrás dele.
  Future<void> openClientForm({Client? client}) async {
    final saved = await showFormSheet<bool>(
      context: context,
      builder: (_) => _ClientFormSheet(client: client),
    );
    if (saved == true && mounted) {
      _message(client == null
          ? 'Cliente cadastrado com sucesso!'
          : 'Cliente atualizado com sucesso!');
    }
  }

  Future<void> confirmDelete(Client client) async {
    final id = client.id;
    if (id == null) {
      _message('Este cliente ainda não foi sincronizado. Tente novamente.');
      return;
    }
    final confirmed = await AppDialogs.confirmDelete(
      context,
      title: 'Excluir cliente',
      message:
          'Deseja realmente excluir ${client.name}? Os orçamentos e agendamentos existentes serão mantidos.',
    );
    if (!confirmed || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(const SnackBar(
      duration: Duration(seconds: 30),
      content: Row(children: [
        SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        SizedBox(width: 12),
        Text('Excluindo cliente...'),
      ]),
    ));

    try {
      await AppData.deleteClient(id);
      if (!mounted) return;
      messenger.hideCurrentSnackBar();
      setState(() {});
      messenger.showSnackBar(
        const SnackBar(content: Text('Cliente excluído com sucesso!')),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.hideCurrentSnackBar();
      _message('Não foi possível excluir o cliente. Verifique a conexão.');
    }
  }

  /// Abre a conversa com o cliente no WhatsApp (ou no navegador, se o
  /// aplicativo não estiver instalado).
  Future<void> _openWhatsApp(Client client) async {
    final phone = BudgetShareService.normalizedPhone(client.phone);
    if (phone == null) {
      _message('Telefone incompleto. Use DDD + número, ex.: (51) 99999-1234.');
      return;
    }
    final opened = await _launch(Uri.parse('https://wa.me/$phone'));
    if (!opened && mounted) _message('Não foi possível abrir o WhatsApp.');
  }

  /// Abre o discador do celular já com o número do cliente.
  Future<void> _call(Client client) async {
    final digits = client.phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.isEmpty) {
      _message('Este cliente não tem telefone cadastrado.');
      return;
    }
    final opened = await _launch(Uri(scheme: 'tel', path: digits));
    if (!opened && mounted) _message('Não foi possível abrir o discador.');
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

  @override
  Widget build(BuildContext context) {
    final total = AppData.clients.length;
    final query = _searchController.text.trim().toLowerCase();
    final queryDigits = query.replaceAll(RegExp(r'\D'), '');
    final clients = AppData.clients.where((client) {
      if (query.isEmpty) return true;
      final matchesName = client.name.toLowerCase().contains(query);
      final matchesPhone = queryDigits.isNotEmpty &&
          client.phone.replaceAll(RegExp(r'\D'), '').contains(queryDigits);
      return matchesName || matchesPhone;
    }).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: widget.onBack == null
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: 'Voltar',
                onPressed: widget.onBack,
              ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Clientes'),
            if (total > 0)
              Text(
                total == 1
                    ? '1 cliente cadastrado'
                    : '$total clientes cadastrados',
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: AppColors.darkGray),
              ),
          ],
        ),
      ),
      // Com a lista vazia, o botão "Cadastrar Cliente" já aparece no centro;
      // o botão flutuante só é exibido quando há clientes.
      floatingActionButton: total == 0
          ? null
          : FloatingActionButton.extended(
              onPressed: openClientForm,
              icon: const Icon(Icons.add),
              label: const Text('Novo cliente'),
            ),
      body: total == 0
          ? EmptyClientsView(onAddClient: openClientForm)
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 90),
              children: [
                TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Buscar por nome ou telefone',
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
                const SizedBox(height: 16),
                if (clients.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Text(
                      'Nenhum cliente encontrado para essa busca.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.darkGray),
                    ),
                  )
                else
                  ...clients.map((client) => ClientCard(
                        client: client,
                        onEdit: () => openClientForm(client: client),
                        onDelete: () => confirmDelete(client),
                        onWhatsApp: () => _openWhatsApp(client),
                        onCall: () => _call(client),
                        onNewBudget: widget.onNewBudget == null
                            ? null
                            : () => widget.onNewBudget!(client),
                      )),
              ],
            ),
    );
  }
}

class ClientCard extends StatelessWidget {
  final Client client;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onWhatsApp;
  final VoidCallback onCall;
  final VoidCallback? onNewBudget;

  const ClientCard({
    super.key,
    required this.client,
    required this.onEdit,
    required this.onDelete,
    required this.onWhatsApp,
    required this.onCall,
    this.onNewBudget,
  });

  /// Pares de cor (fundo, texto) para os avatares, escolhidos pelo nome.
  static const _avatarColors = [
    (Color(0xFFF5E8E9), AppColors.primary),
    (Color(0xFFE6F1FB), Color(0xFF0C447C)),
    (Color(0xFFE1F5EE), Color(0xFF085041)),
    (Color(0xFFFAEEDA), Color(0xFF633806)),
    (Color(0xFFEEEDFE), Color(0xFF3C3489)),
    (Color(0xFFFBEAF0), Color(0xFF72243E)),
  ];

  @override
  Widget build(BuildContext context) {
    final budgets = AppData.budgets
        .where((budget) => budget.clientId == client.id)
        .toList();
    final approved = budgets
        .where((budget) => budget.status == BudgetStatus.approved)
        .length;
    final (avatarBg, avatarFg) =
        _avatarColors[client.name.hashCode.abs() % _avatarColors.length];

    return AppCard(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: avatarBg,
              child: Text(_initials(client.name),
                  style: TextStyle(
                      color: avatarFg,
                      fontWeight: FontWeight.w700,
                      fontSize: 15)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(client.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.graphite)),
                  const SizedBox(height: 2),
                  Text(formatPhone(client.phone),
                      style: const TextStyle(
                          fontSize: 13, color: AppColors.darkGray)),
                ],
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Mais opções',
              icon: const Icon(Icons.more_vert, color: AppColors.darkGray),
              onSelected: (value) => value == 'edit' ? onEdit() : onDelete(),
              itemBuilder: (context) => const [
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
                    leading:
                        Icon(Icons.delete_outline, color: AppColors.danger),
                    title: Text('Excluir',
                        style: TextStyle(color: AppColors.danger)),
                  ),
                ),
              ],
            ),
          ]),
          Padding(
            padding: const EdgeInsets.only(left: 56, right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (client.address.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  InfoLine(
                      icon: Icons.location_on_outlined, text: client.address),
                ],
                if (client.email.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  InfoLine(icon: Icons.email_outlined, text: client.email),
                ],
                if (client.notes.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  InfoLine(
                      icon: Icons.sticky_note_2_outlined, text: client.notes),
                ],
                if (budgets.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    '${budgets.length} orçamento${budgets.length == 1 ? '' : 's'}'
                    '${approved > 0 ? ' · $approved aprovado${approved == 1 ? '' : 's'}' : ''}',
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(children: [
              _QuickAction(
                icon: Icons.chat_outlined,
                label: 'WhatsApp',
                background: const Color(0xFFEAF3DE),
                foreground: const Color(0xFF27500A),
                onTap: onWhatsApp,
              ),
              const SizedBox(width: 8),
              _QuickAction(
                icon: Icons.phone_outlined,
                label: 'Ligar',
                onTap: onCall,
              ),
              if (onNewBudget != null) ...[
                const SizedBox(width: 8),
                _QuickAction(
                  icon: Icons.note_add_outlined,
                  label: 'Orçamento',
                  onTap: onNewBudget!,
                ),
              ],
            ]),
          ),
        ],
      ),
    );
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    return parts.length > 1
        ? '${parts.first[0]}${parts.last[0]}'.toUpperCase()
        : parts.first[0].toUpperCase();
  }

  static String formatPhone(String value) => Formatters.phone(value);
}

/// Botão de ação rápida do card de cliente (WhatsApp, Ligar, Orçamento).
class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.background = const Color(0xFFF4F4F5),
    this.foreground = AppColors.graphite,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 17, color: foreground),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: foreground)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class InfoLine extends StatelessWidget {
  final IconData icon;
  final String text;

  const InfoLine({
    super.key,
    required this.icon,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            icon,
            size: 15,
            color: AppColors.darkGray,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.darkGray,
                  height: 1.4,
                ),
          ),
        ),
      ],
    );
  }
}

class EmptyClientsView extends StatelessWidget {
  final VoidCallback onAddClient;

  const EmptyClientsView({
    super.key,
    required this.onAddClient,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.people_outline,
              size: 56,
              color: AppColors.darkGray,
            ),
            const SizedBox(height: 16),
            Text(
              'Nenhum cliente cadastrado',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.graphite,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'Cadastre seu primeiro cliente para começar a organizar seus serviços.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.darkGray,
                  ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: 220,
              child: ElevatedButton.icon(
                onPressed: onAddClient,
                icon: const Icon(Icons.add),
                label: const Text('Cadastrar Cliente'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Formulário de cliente. Por ser um widget próprio (com State), ele cria e
/// descarta os seus controladores sozinho, no momento certo do ciclo de vida.
class _ClientFormSheet extends StatefulWidget {
  const _ClientFormSheet({this.client});

  /// Cliente em edição; nulo quando é um cadastro novo.
  final Client? client;

  @override
  State<_ClientFormSheet> createState() => _ClientFormSheetState();
}

class _ClientFormSheetState extends State<_ClientFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _address;
  late final TextEditingController _notes;

  bool _saving = false;
  String? _error;

  /// Depois da primeira tentativa de salvar, os erros passam a ser
  /// conferidos enquanto o usuário digita.
  AutovalidateMode _autovalidate = AutovalidateMode.disabled;

  bool get _editing => widget.client != null;

  @override
  void initState() {
    super.initState();
    final client = widget.client;
    _name = TextEditingController(text: client?.name ?? '');
    // Telefones antigos podem estar salvos só com números: formata ao abrir.
    _phone = TextEditingController(
        text: client == null
            ? ''
            : PhoneInputFormatter.format(_digits(client.phone).length <= 11
                ? _digits(client.phone)
                : _digits(client.phone).substring(2)));
    _email = TextEditingController(text: client?.email ?? '');
    _address = TextEditingController(text: client?.address ?? '');
    _notes = TextEditingController(text: client?.notes ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }

  static String _digits(String value) => value.replaceAll(RegExp(r'\D'), '');

  /// Outro cliente já cadastrado com o mesmo telefone (para avisar).
  Client? _sameNumber() {
    final digits = _digits(_phone.text);
    if (digits.length < 10) return null;
    return AppData.clients
        .where((other) =>
            other.id != widget.client?.id &&
            _digits(other.phone).endsWith(digits))
        .firstOrNull;
  }

  String? _validateName(String? value) =>
      (value ?? '').trim().isEmpty ? 'Informe o nome do cliente' : null;

  String? _validatePhone(String? value) {
    final digits = _digits(value ?? '');
    if (digits.isEmpty) return 'Informe o telefone';
    if (digits.length < 10) return 'Telefone incompleto: use DDD + número';
    return null;
  }

  String? _validateEmail(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return null; // e-mail é opcional
    return FormValidators.email(text);
  }

  Future<void> _save() async {
    setState(() {
      _autovalidate = AutovalidateMode.onUserInteraction;
      _error = null;
    });
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _saving = true);
    // Monta um objeto novo: a lista só muda depois que o salvamento dá certo.
    final value = Client(
      id: widget.client?.id,
      name: _name.text.trim(),
      phone: _phone.text.trim(),
      address: _address.text.trim(),
      email: _email.text.trim(),
      notes: _notes.text.trim(),
    );
    try {
      if (_editing) {
        await AppData.updateClient(value);
      } else {
        await AppData.addClient(value);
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
    final duplicate = _sameNumber();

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
                    ? Icons.manage_accounts_outlined
                    : Icons.person_add_alt_1_outlined,
                title: _editing ? 'Editar cliente' : 'Novo cliente',
                subtitle: 'Nome e telefone são obrigatórios',
              ),
              const FormSectionTitle('Contato'),
              TextFormField(
                controller: _name,
                autofocus: !_editing,
                validator: _validateName,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Nome *',
                  hintText: 'Ex.: João da Silva',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                validator: _validatePhone,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                inputFormatters: [PhoneInputFormatter()],
                // Redesenha para atualizar o aviso de número repetido.
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Telefone *',
                  hintText: '(51) 99999-1234',
                  prefixIcon: const Icon(Icons.phone_outlined),
                  helperText: duplicate == null
                      ? null
                      : 'Já existe um cliente com este telefone: ${duplicate.name}',
                  helperMaxLines: 2,
                  helperStyle: const TextStyle(
                      color: Color(0xFF854F0B), fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                validator: _validateEmail,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'E-mail',
                  hintText: 'nome@email.com',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
              ),
              const FormSectionTitle('Endereço'),
              TextFormField(
                controller: _address,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Endereço',
                  hintText: 'Rua, número, bairro, cidade',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
              ),
              const FormSectionTitle('Observações'),
              TextFormField(
                controller: _notes,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText:
                      'Ex.: casa de esquina, portão de garagem; prefere contato à tarde',
                  hintMaxLines: 2,
                  alignLabelWithHint: true,
                ),
              ),
              if (_error != null) FormErrorBanner(_error!),
              FormSaveButton(
                label: _editing ? 'Salvar alterações' : 'Cadastrar cliente',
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
