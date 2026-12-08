import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../core/app_auth.dart';
import '../core/app_card.dart';
import '../core/app_colors.dart';
import '../core/errors/error_message.dart';
import '../core/formatters.dart';
import '../core/input_formatters.dart';
import '../core/sync_status.dart';
import '../core/widgets/company_avatar.dart';
import '../data/app_data.dart';
import '../data/cloud_data_bootstrap.dart';
import '../models/company_profile.dart';

/// Versão exibida no rodapé. Manter igual ao campo `version` do pubspec.yaml.
const _appVersion = '1.0.0';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final companyNameController = TextEditingController();
  final responsibleNameController = TextEditingController();
  final phoneController = TextEditingController();
  final emailController = TextEditingController();
  final cnpjController = TextEditingController();

  bool isEditing = false;
  bool isSaving = false;
  String? _logoBase64;

  List<TextEditingController> get _controllers => [
        companyNameController,
        responsibleNameController,
        phoneController,
        emailController,
        cnpjController,
      ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  void _loadData() {
    final profile = AppData.companyProfile;
    companyNameController.text = profile.companyName;
    responsibleNameController.text = profile.responsibleName;
    phoneController.text =
        PhoneInputFormatter.format(profile.phone.replaceAll(RegExp(r'\D'), ''));
    emailController.text = profile.email;
    cnpjController.text =
        CnpjInputFormatter.format(profile.cnpj.replaceAll(RegExp(r'\D'), ''));
    _logoBase64 = profile.logoBase64;
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _saveProfile() async {
    final companyName = companyNameController.text.trim();
    if (companyName.isEmpty) {
      _message('Informe o nome da empresa.');
      return;
    }

    setState(() => isSaving = true);
    try {
      await AppData.saveProfile(CompanyProfile(
        id: AppData.companyProfile.id,
        companyName: companyName,
        responsibleName: responsibleNameController.text.trim(),
        phone: phoneController.text.trim(),
        email: emailController.text.trim(),
        cnpj: cnpjController.text.trim(),
        logoBase64: _logoBase64,
      ));
      if (!mounted) return;
      setState(() => isEditing = false);
      _message('Perfil salvo com sucesso!');
    } catch (error) {
      if (mounted) _message(ErrorMessage.from(error));
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  void _cancelEditing() => setState(() {
        isEditing = false;
        _loadData();
      });

  /// Escolhe uma imagem da galeria para o logotipo (entra no modo de edição;
  /// a troca só é gravada ao tocar em "Salvar alterações").
  Future<void> _pickLogo() async {
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 75,
      maxWidth: 900,
      maxHeight: 900,
    );
    if (image == null) return;
    final bytes = await image.readAsBytes();
    if (bytes.length > 700000) {
      if (mounted) _message('Escolha uma imagem menor que 700 KB.');
      return;
    }
    setState(() {
      isEditing = true;
      _logoBase64 = base64Encode(bytes);
    });
  }

  Future<void> _resetPassword() async {
    final email = AppAuth.repository.email;
    if (email == null || email.isEmpty) {
      _message('Não foi possível identificar o e-mail da conta.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.lock_reset, color: AppColors.primary),
        title: const Text('Alterar senha'),
        content: Text(
            'Vamos enviar um link para $email. Abra o e-mail e siga as instruções para criar uma nova senha.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Enviar link')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await AppAuth.repository.sendPasswordResetEmail(email);
      if (mounted) {
        _message('Link enviado para $email. Verifique também o spam.');
      }
    } catch (error) {
      if (mounted) _message(ErrorMessage.from(error));
    }
  }

  /// Sai da conta de verdade: para a sincronização, desloga do Firebase e
  /// volta para a primeira tela (AuthGate), que passa a mostrar o login.
  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.logout, color: AppColors.danger),
        title: const Text('Sair da conta?'),
        content: const Text(
            'Seus dados continuam salvos na nuvem. Para voltar, basta entrar com seu e-mail e senha.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sair'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    CloudDataBootstrap.reset();
    await AppAuth.repository.signOut();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Stack(children: [
          _body(topInset),
          // Faixa fixa atrás da barra de status: mantém os ícones brancos
          // visíveis mesmo quando o conteúdo claro rola por baixo dela.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: topInset,
            child: const ColoredBox(color: AppColors.primary),
          ),
        ]),
      ),
    );
  }

  Widget _body(double topInset) => ListView(
        padding: const EdgeInsets.only(bottom: 28),
        children: [
          Stack(children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: topInset + 150,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.primary, Color(0xFF5E1218)],
                  ),
                  borderRadius:
                      BorderRadius.vertical(bottom: Radius.circular(28)),
                ),
              ),
            ),
            _content(
              padding: EdgeInsets.fromLTRB(8, topInset + 6, 18, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    IconButton(
                      tooltip: 'Voltar',
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const Text('Perfil',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w700)),
                  ]),
                  Padding(
                    padding: const EdgeInsets.only(left: 10, top: 6),
                    child: _identity(),
                  ),
                  const SizedBox(height: 18),
                  Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: _companyCard(),
                  ),
                ],
              ),
            ),
          ]),
          _content(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionTitle('Como aparece no orçamento'),
                _pdfPreview(),
                _sectionTitle('Conta'),
                _accountCard(),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFFCEBEB),
                      foregroundColor: const Color(0xFFA32D2D),
                      minimumSize: const Size(double.infinity, 50),
                    ),
                    onPressed: _signOut,
                    icon: const Icon(Icons.logout),
                    label: const Text('Sair da conta'),
                  ),
                ),
                const SizedBox(height: 12),
                const Center(
                  child: Text('Serralheria Pro · versão $_appVersion',
                      style:
                          TextStyle(fontSize: 12, color: AppColors.mediumGray)),
                ),
              ],
            ),
          ),
        ],
      );

  Widget _content({required EdgeInsets padding, required Widget child}) =>
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Padding(padding: padding, child: child),
        ),
      );

  /// Logotipo (com botão de câmera), nome, responsável e CNPJ.
  Widget _identity() {
    final profile = AppData.companyProfile;
    final cnpj = profile.cnpj.trim();
    final subtitle = [
      if (profile.responsibleName.trim().isNotEmpty)
        profile.responsibleName.trim(),
      cnpj.isEmpty ? 'CNPJ não informado' : 'CNPJ $cnpj',
    ].join(' · ');

    return Row(children: [
      Stack(clipBehavior: Clip.none, children: [
        CompanyAvatar(
          radius: 34,
          logoBase64: _logoBase64,
          fallback: _initials(profile.companyName),
        ),
        Positioned(
          right: -4,
          bottom: -4,
          child: Material(
            color: AppColors.graphite,
            shape: const CircleBorder(
                side: BorderSide(color: Colors.white, width: 2)),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _pickLogo,
              child: const Padding(
                padding: EdgeInsets.all(6),
                child: Icon(Icons.photo_camera_outlined,
                    size: 15,
                    color: Colors.white,
                    semanticLabel: 'Trocar logotipo'),
              ),
            ),
          ),
        ),
      ]),
      const SizedBox(width: 16),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              profile.companyName.isEmpty ? 'Sua empresa' : profile.companyName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          Text(subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5)),
        ]),
      ),
    ]);
  }

  /// Card "Dados da empresa": visualização ou edição.
  Widget _companyCard() => AppCard(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(
              child: Text('Dados da empresa',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.darkGray)),
            ),
            if (!isEditing)
              TextButton.icon(
                onPressed: () => setState(() => isEditing = true),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Editar'),
              )
            else
              TextButton(
                onPressed: isSaving ? null : _cancelEditing,
                child: const Text('Cancelar'),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: isEditing ? _editFields() : _viewRows(),
          ),
        ]),
      );

  Widget _viewRows() {
    final profile = AppData.companyProfile;
    return Column(children: [
      _infoRow(Icons.business_outlined, 'Empresa', profile.companyName,
          emptyLabel: 'Adicionar nome da empresa'),
      _infoRow(Icons.person_outline, 'Responsável', profile.responsibleName,
          emptyLabel: 'Adicionar responsável'),
      _infoRow(
          Icons.phone_outlined, 'Telefone', Formatters.phone(profile.phone),
          emptyLabel: 'Adicionar telefone'),
      _infoRow(Icons.email_outlined, 'E-mail', profile.email,
          emptyLabel: 'Adicionar e-mail'),
      _infoRow(Icons.badge_outlined, 'CNPJ', profile.cnpj,
          emptyLabel: 'Adicionar CNPJ'),
    ]);
  }

  /// Linha de informação; campo vazio vira um convite para completar.
  Widget _infoRow(IconData icon, String label, String value,
      {required String emptyLabel}) {
    final empty = value.trim().isEmpty;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: empty ? () => setState(() => isEditing = true) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Icon(icon, color: AppColors.primary, size: 21),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                  style: const TextStyle(
                      fontSize: 11.5, color: AppColors.darkGray)),
              const SizedBox(height: 1),
              Text(empty ? emptyLabel : value,
                  style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      color: empty
                          ? const Color(0xFF854F0B)
                          : AppColors.graphite)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _editFields() => Column(children: [
        const SizedBox(height: 4),
        _field(
            companyNameController, 'Nome da empresa', Icons.business_outlined),
        _field(responsibleNameController, 'Responsável', Icons.person_outline),
        _field(phoneController, 'Telefone', Icons.phone_outlined,
            keyboard: TextInputType.phone, formatters: [PhoneInputFormatter()]),
        _field(emailController, 'E-mail', Icons.email_outlined,
            keyboard: TextInputType.emailAddress),
        _field(cnpjController, 'CNPJ', Icons.badge_outlined,
            keyboard: TextInputType.number, hint: '00.000.000/0000-00',
            formatters: [CnpjInputFormatter()]),
        if (_logoBase64 != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _logoBase64 = null),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Remover logotipo'),
            ),
          ),
        const SizedBox(height: 6),
        ElevatedButton.icon(
          onPressed: isSaving ? null : _saveProfile,
          icon: isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.save_outlined),
          label: const Text('Salvar alterações'),
        ),
      ]);

  Widget _field(TextEditingController controller, String label, IconData icon,
          {TextInputType? keyboard,
          String? hint,
          List<TextInputFormatter>? formatters}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: controller,
          keyboardType: keyboard,
          inputFormatters: formatters,
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            prefixIcon: Icon(icon),
          ),
        ),
      );

  /// Prévia do cabeçalho do PDF, atualizada enquanto o usuário digita.
  Widget _pdfPreview() => ListenableBuilder(
        listenable: Listenable.merge(_controllers),
        builder: (context, _) {
          final company = companyNameController.text.trim();
          final cnpj = cnpjController.text.trim();
          final responsible = responsibleNameController.text.trim();
          final contact = [
            Formatters.phone(phoneController.text.trim()),
            emailController.text.trim(),
          ].where((value) => value.isNotEmpty).join('  |  ');
          final logo = _decodeLogo();

          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFB9BDC3)),
            ),
            child: Row(children: [
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: logo == null
                      ? AppColors.primary.withValues(alpha: 0.08)
                      : null,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: logo == null
                    ? Text(_initials(company),
                        style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700))
                    : Image.memory(logo, fit: BoxFit.contain),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(children: [
                  Text(company.isEmpty ? 'Nome da empresa' : company,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF202124))),
                  if (cnpj.isNotEmpty) _previewLine('CNPJ: $cnpj'),
                  if (responsible.isNotEmpty)
                    _previewLine('Responsável: $responsible'),
                  if (contact.isNotEmpty) _previewLine(contact),
                ]),
              ),
            ]),
          );
        },
      );

  Widget _previewLine(String text) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(text,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11.5, color: Color(0xFF5F6368))),
      );

  Widget _accountCard() {
    final email = AppAuth.repository.email ?? '—';
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      // Material transparente: deixa visível o efeito de toque dos ListTile
      // (sem ele, o fundo branco do card esconderia a "ondinha").
      child: Material(
        type: MaterialType.transparency,
        child: Column(children: [
          ListTile(
            leading: const Icon(Icons.account_circle_outlined,
                color: AppColors.primary),
            title: const Text('Conectado como',
                style: TextStyle(fontSize: 12, color: AppColors.darkGray)),
            subtitle: Text(email,
                style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.graphite)),
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          ListTile(
            leading: const Icon(Icons.lock_outline, color: AppColors.primary),
            title: const Text('Alterar senha'),
            trailing:
                const Icon(Icons.chevron_right, color: AppColors.mediumGray),
            onTap: _resetPassword,
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          ValueListenableBuilder<SyncStatus>(
            valueListenable: AppSync.controller.status,
            builder: (context, status, _) {
              final (label, color, icon) = switch (status) {
                SyncStatus.synced => (
                    'Dados sincronizados',
                    const Color(0xFF639922),
                    Icons.cloud_done_outlined
                  ),
                SyncStatus.syncing => (
                    'Sincronizando...',
                    const Color(0xFFBA7517),
                    Icons.cloud_sync_outlined
                  ),
                SyncStatus.offline => (
                    'Offline: as alterações serão enviadas depois',
                    AppColors.mediumGray,
                    Icons.cloud_off_outlined
                  ),
                SyncStatus.error => (
                    'Erro ao sincronizar',
                    AppColors.danger,
                    Icons.error_outline
                  ),
              };
              return ListTile(
                leading: Icon(icon, color: AppColors.primary),
                title: Text(label),
                trailing: Container(
                  width: 9,
                  height: 9,
                  decoration:
                      BoxDecoration(color: color, shape: BoxShape.circle),
                ),
              );
            },
          ),
        ]),
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
        child: Text(text,
            style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.graphite)),
      );

  Uint8List? _decodeLogo() {
    final encoded = _logoBase64;
    if (encoded == null || encoded.isEmpty) return null;
    try {
      return base64Decode(encoded);
    } catch (_) {
      return null;
    }
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    return parts.length > 1
        ? '${parts.first[0]}${parts[1][0]}'.toUpperCase()
        : parts.first[0].toUpperCase();
  }
}
