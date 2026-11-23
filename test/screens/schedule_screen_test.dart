import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serralheria_pro/data/app_data.dart';
import 'package:serralheria_pro/data/repositories/app_repositories.dart';
import 'package:serralheria_pro/models/client.dart';
import 'package:serralheria_pro/models/schedule_item.dart';
import 'package:serralheria_pro/screens/schedule_screen.dart';

/// Repositório de agenda em memória. Quando [echo] é verdadeiro, imita o
/// Firestore: o aviso em tempo real chega antes de o salvamento terminar.
class _FakeSchedules implements ScheduleRepository {
  _FakeSchedules({this.echo = false});
  final bool echo;

  @override
  Future<ScheduleItem> save(ScheduleItem value) async {
    final saved =
        ScheduleItem.fromMap({...value.toMap(), 'id': value.id ?? 99});
    if (echo) {
      AppData.schedules = [...AppData.schedules, saved];
      AppData.revision.value++;
    }
    return saved;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRepositories implements AppRepositories {
  _FakeRepositories(this.schedules);
  @override
  final ScheduleRepository schedules;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

String _date(DateTime value) => '${value.day.toString().padLeft(2, '0')}/'
    '${value.month.toString().padLeft(2, '0')}/${value.year}';

Future<void> _createAppointment(WidgetTester tester,
    {required bool echo}) async {
  // Tamanho parecido com o do celular usado nos testes.
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);

  AppData.repositories = _FakeRepositories(_FakeSchedules(echo: echo));
  AppData.budgets = [];
  AppData.clients = [
    Client(
        id: 1,
        name: 'Ana Souza',
        email: '',
        phone: '51900000010',
        address: 'Rua A, 300'),
  ];
  final yesterday = DateTime.now().subtract(const Duration(days: 3));
  AppData.schedules = [
    for (var i = 0; i < 4; i++)
      ScheduleItem(
        id: i + 1,
        clientId: 2,
        clientName: 'Cliente antigo $i',
        serviceDescription: 'Serviço atrasado $i',
        date: _date(yesterday),
        time:
            '0${i + 8}:00'.replaceFirst('010', '10').replaceFirst('011', '11'),
        address: 'Rua B, 10',
      ),
  ];

  await tester.pumpWidget(MaterialApp(
    home: ValueListenableBuilder<int>(
      valueListenable: AppData.revision,
      builder: (_, __, ___) => ScheduleScreen(onBack: () {}),
    ),
  ));
  await tester.tap(find.text('Agendar'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Selecionar cliente *'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Ana Souza').last);
  await tester.pumpAndSettle();
  await tester.enterText(
      find.widgetWithText(TextFormField, 'Serviço *'), 'Instalar portão');
  final button = find.text('Agendar').last;
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  for (final echo in [false, true]) {
    testWidgets(
        'compromisso novo fica visível depois de salvar '
        '(${echo ? 'com' : 'sem'} aviso em tempo real)', (tester) async {
      await _createAppointment(tester, echo: echo);

      expect(AppData.schedules.where((item) => item.id == 99).length, 1);
      expect(find.text('Compromisso agendado com sucesso!'), findsOneWidget);
      expect(find.text('Ana Souza').hitTestable(), findsOneWidget);
    });
  }
}
