import 'package:flutter/material.dart';

import '../core/app_colors.dart';
import '../core/formatters.dart';
import '../core/widgets/form_widgets.dart';
import '../data/app_data.dart';
import '../models/client.dart';

/// Lista de clientes com busca, para escolher o cliente de um orçamento ou agendamento.
/// Fecha devolvendo o [Client] escolhido.
class ClientPickerSheet extends StatefulWidget {
  const ClientPickerSheet({super.key});

  @override
  State<ClientPickerSheet> createState() => _ClientPickerSheetState();
}

class _ClientPickerSheetState extends State<ClientPickerSheet> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final digits = query.replaceAll(RegExp(r'\D'), '');
    final clients = AppData.clients.where((client) {
      if (query.isEmpty) return true;
      return client.name.toLowerCase().contains(query) ||
          (digits.isNotEmpty &&
              client.phone.replaceAll(RegExp(r'\D'), '').contains(digits));
    }).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            20, 12, 20, MediaQuery.viewInsetsOf(context).bottom + 12),
        child: Column(children: [
          const FormSheetHeader(
            icon: Icons.person_search_outlined,
            title: 'Escolher cliente',
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Buscar por nome ou telefone',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: clients.isEmpty
                ? const Center(
                    child: Text('Nenhum cliente encontrado.',
                        style: TextStyle(color: AppColors.darkGray)))
                : ListView.separated(
                    itemCount: clients.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final client = clients[index];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor:
                              AppColors.primary.withValues(alpha: 0.09),
                          child: Text(_initials(client.name),
                              style: const TextStyle(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w700)),
                        ),
                        title: Text(client.name,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(Formatters.phone(client.phone)),
                        onTap: () => Navigator.pop(context, client),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty || parts.first.isEmpty) return '?';
  return parts.length > 1
      ? '${parts.first[0]}${parts.last[0]}'.toUpperCase()
      : parts.first[0].toUpperCase();
}
