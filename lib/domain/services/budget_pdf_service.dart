import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/formatters.dart';
import '../../models/budget.dart';
import '../../models/client.dart';
import '../../models/company_profile.dart';

/// Gera o PDF do orçamento que é enviado ao cliente.
///
/// Os preços dos itens já saem com a margem de lucro embutida: o cliente vê
/// o valor final de cada item, nunca a palavra "margem" ou "lucro".
abstract final class BudgetPdfService {
  static final _accent = PdfColor.fromHex('#851B23');
  static final _gray = PdfColor.fromHex('#5F6368');
  static final _line = PdfColor.fromHex('#ECECEC');
  static final _soft = PdfColor.fromHex('#F7F7F8');

  /// Nome do arquivo: "Orçamento 2026-0012.pdf" (ou sem número).
  static String fileName(Budget budget) =>
      budget.code == null ? 'Orçamento.pdf' : 'Orçamento ${budget.code}.pdf';

  static Future<Uint8List> generate({
    required Budget budget,
    required CompanyProfile company,
    Client? client,
  }) async {
    final theme = await _theme();
    final document = pw.Document(
      title: 'Orçamento - ${budget.clientName}',
      author: company.companyName,
      creator: 'Serralheria Pro',
    );
    final logo = _readLogo(company.logoBase64);
    final margin = 1 + budget.profitMargin / 100;

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 30, 32, 30),
        theme: theme,
        footer: (context) => _footer(context, budget),
        build: (context) => [
          _header(company, budget, logo),
          pw.SizedBox(height: 16),
          _clientAndDates(client, budget),
          pw.SizedBox(height: 16),
          _itemsTable(budget, margin),
          pw.SizedBox(height: 14),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: budget.notes.trim().isEmpty
                    ? pw.SizedBox()
                    : _notes(budget.notes.trim()),
              ),
              pw.SizedBox(width: 20),
              _totals(budget, margin),
            ],
          ),
        ],
      ),
    );
    return document.save();
  }

  /// Fonte Libre Franklin (com acentos e "ç"), guardada em assets/fonts.
  /// Se não carregar (por exemplo, em testes sem Flutter), usa a Helvetica.
  static Future<pw.ThemeData> _theme() async {
    try {
      final regular =
          await rootBundle.load('assets/fonts/LibreFranklin-Regular.ttf');
      final bold = await rootBundle.load('assets/fonts/LibreFranklin-Bold.ttf');
      return pw.ThemeData.withFont(
        base: pw.Font.ttf(regular),
        bold: pw.Font.ttf(bold),
      );
    } catch (_) {
      return pw.ThemeData.withFont(
        base: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
      );
    }
  }

  /// Faixa vinho: logotipo, dados da empresa, "ORÇAMENTO" e o número.
  static pw.Widget _header(
      CompanyProfile company, Budget budget, pw.MemoryImage? logo) {
    final details = [
      [
        if (company.responsibleName.trim().isNotEmpty)
          company.responsibleName.trim(),
        if (company.cnpj.trim().isNotEmpty) 'CNPJ ${company.cnpj.trim()}',
      ].join('  ·  '),
      [
        if (company.phone.trim().isNotEmpty) Formatters.phone(company.phone),
        if (company.email.trim().isNotEmpty) company.email.trim(),
      ].join('  ·  '),
    ].where((value) => value.isNotEmpty).toList();

    return pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        color: _accent,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Row(children: [
        if (logo != null) ...[
          pw.Container(
            width: 58,
            height: 58,
            padding: const pw.EdgeInsets.all(4),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Image(logo, fit: pw.BoxFit.contain),
          ),
          pw.SizedBox(width: 14),
        ],
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(company.companyName,
                  style: pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 15,
                      fontWeight: pw.FontWeight.bold)),
              for (final line in details)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 2),
                  child: pw.Text(line,
                      style: const pw.TextStyle(
                          color: PdfColors.white, fontSize: 8.5)),
                ),
            ],
          ),
        ),
        pw.SizedBox(width: 12),
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Text('ORÇAMENTO',
              style: pw.TextStyle(
                  color: PdfColors.white,
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 0.8)),
          if (budget.code != null)
            pw.Text('Nº ${budget.code}',
                style:
                    const pw.TextStyle(color: PdfColors.white, fontSize: 9.5)),
        ]),
      ]),
    );
  }

  /// Blocos cinza: dados do cliente à esquerda, datas à direita.
  static pw.Widget _clientAndDates(Client? client, Budget budget) {
    final contact = [
      if (client != null && client.phone.trim().isNotEmpty)
        Formatters.phone(client.phone),
      if (client != null && client.email.trim().isNotEmpty) client.email.trim(),
    ].join('  ·  ');
    final address = client?.address.trim() ?? '';

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          flex: 2,
          child: _softBox(pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _label('CLIENTE'),
              pw.Text(budget.clientName,
                  style: pw.TextStyle(
                      fontSize: 11.5, fontWeight: pw.FontWeight.bold)),
              if (contact.isNotEmpty) _small(contact),
              if (address.isNotEmpty) _small(address),
            ],
          )),
        ),
        pw.SizedBox(width: 10),
        pw.Expanded(
          child: _softBox(pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _label('DATA'),
              pw.Text(Formatters.date(budget.createdAt),
                  style: const pw.TextStyle(fontSize: 10)),
              pw.SizedBox(height: 6),
              _label('VÁLIDO ATÉ'),
              pw.Text(Formatters.date(budget.validUntil),
                  style: pw.TextStyle(
                      fontSize: 10, fontWeight: pw.FontWeight.bold)),
            ],
          )),
        ),
      ],
    );
  }

  /// Tabela de itens com linhas finas e a etiqueta Serviço/Material.
  static pw.Widget _itemsTable(Budget budget, double margin) {
    pw.Widget headerCell(String text,
            {pw.TextAlign align = pw.TextAlign.left}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.fromLTRB(6, 0, 6, 6),
          child: pw.Text(text,
              textAlign: align,
              style: pw.TextStyle(
                  fontSize: 8,
                  color: _gray,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 0.4)),
        );

    pw.Widget cell(String text,
            {pw.TextAlign align = pw.TextAlign.left, bool bold = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: pw.Text(text,
              textAlign: align,
              style: pw.TextStyle(
                  fontSize: 9.5,
                  fontWeight:
                      bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
        );

    return pw.Table(
      columnWidths: const {
        0: pw.FlexColumnWidth(4.4),
        1: pw.FlexColumnWidth(0.9),
        2: pw.FlexColumnWidth(1.6),
        3: pw.FlexColumnWidth(1.6),
      },
      border: pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _line, width: 0.8),
        bottom: pw.BorderSide(color: _line, width: 0.8),
      ),
      children: [
        pw.TableRow(
          decoration: pw.BoxDecoration(
            border:
                pw.Border(bottom: pw.BorderSide(color: _accent, width: 1.2)),
          ),
          children: [
            headerCell('DESCRIÇÃO'),
            headerCell('QTD.', align: pw.TextAlign.center),
            headerCell('UNITÁRIO', align: pw.TextAlign.right),
            headerCell('TOTAL', align: pw.TextAlign.right),
          ],
        ),
        for (final item in budget.items)
          pw.TableRow(
            verticalAlignment: pw.TableCellVerticalAlignment.middle,
            children: [
              pw.Padding(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 7),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(item.description,
                        style: pw.TextStyle(
                            fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 2),
                    _tag(item.type),
                  ],
                ),
              ),
              cell(_quantity(item.quantity), align: pw.TextAlign.center),
              cell(Formatters.currency(item.unitValue * margin),
                  align: pw.TextAlign.right),
              cell(Formatters.currency(item.total * margin),
                  align: pw.TextAlign.right, bold: true),
            ],
          ),
      ],
    );
  }

  static pw.Widget _tag(BudgetItemType type) {
    final service = type == BudgetItemType.service;
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: pw.BoxDecoration(
        color:
            service ? PdfColor.fromHex('#F5E8E9') : PdfColor.fromHex('#F1EFE8'),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Text(service ? 'Serviço' : 'Material',
          style: pw.TextStyle(
              fontSize: 7,
              color: service ? _accent : PdfColor.fromHex('#444441'))),
    );
  }

  static pw.Widget _notes(String notes) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _label('OBSERVAÇÕES'),
          pw.Text(notes, style: const pw.TextStyle(fontSize: 9.5)),
        ],
      );

  /// Totais à direita; desconto e adicional só aparecem quando existem.
  static pw.Widget _totals(Budget budget, double margin) {
    pw.Widget line(String label, String value) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
          child: pw.Row(children: [
            pw.Expanded(
                child: pw.Text(label,
                    style: pw.TextStyle(fontSize: 9.5, color: _gray))),
            pw.Text(value, style: pw.TextStyle(fontSize: 9.5, color: _gray)),
          ]),
        );

    return pw.SizedBox(
      width: 200,
      child: pw.Column(children: [
        line('Subtotal', Formatters.currency(budget.baseValue * margin)),
        if (budget.discount > 0)
          line('Desconto', '- ${Formatters.currency(budget.discount)}'),
        if (budget.additionalValue > 0)
          line('Adicional', Formatters.currency(budget.additionalValue)),
        pw.SizedBox(height: 4),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: pw.BoxDecoration(
            color: _accent,
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Row(children: [
            pw.Expanded(
              child: pw.Text('TOTAL',
                  style: pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold)),
            ),
            pw.Text(Formatters.currency(budget.finalValue),
                style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold)),
          ]),
        ),
      ]),
    );
  }

  static pw.Widget _footer(pw.Context context, Budget budget) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 12),
        padding: const pw.EdgeInsets.only(top: 6),
        decoration: pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: _line, width: 0.8)),
        ),
        child: pw.Row(children: [
          pw.Expanded(
            child: pw.Text(
                'Orçamento válido até ${Formatters.date(budget.validUntil)} · '
                'gerado pelo Serralheria Pro',
                style: pw.TextStyle(fontSize: 7.5, color: _gray)),
          ),
          pw.Text('Página ${context.pageNumber} de ${context.pagesCount}',
              style: pw.TextStyle(fontSize: 7.5, color: _gray)),
        ]),
      );

  static pw.Widget _softBox(pw.Widget child) => pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          color: _soft,
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: child,
      );

  static pw.Widget _label(String text) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 3),
        child: pw.Text(text,
            style: pw.TextStyle(
                fontSize: 7.5,
                color: _accent,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 0.5)),
      );

  static pw.Widget _small(String text) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 2),
        child: pw.Text(text, style: pw.TextStyle(fontSize: 8.5, color: _gray)),
      );

  static pw.MemoryImage? _readLogo(String? encoded) {
    if (encoded == null || encoded.isEmpty) return null;
    try {
      return pw.MemoryImage(base64Decode(encoded));
    } catch (_) {
      return null;
    }
  }

  /// 6 → "6"; 2.5 → "2,5".
  static String _quantity(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toString().replaceAll('.', ',');
}
