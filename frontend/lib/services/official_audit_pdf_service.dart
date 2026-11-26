import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../core/config/api_config.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';

/// Servicio Unificado de Generación de Dictamen Oficial PDF (Módulo 1 y Módulo 10)
/// Municipalidad Distrital de Nueva Cajamarca (MDNC) - ISO 31000 / ISO 27001
class OfficialAuditPdfService {
  static const String _baseApi = ApiConfig.apiV1;

  static Future<void> generateAndDownload(
    BuildContext context, {
    required String auditId,
    String? auditCode,
    String? overrideTitle,
    String? overrideSummary,
    String? overrideContent,
    String? overrideVersion,
    String? overrideStatus,
    String? overrideHash,
    DateTime? overrideSignedAt,
  }) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(16)),
          ),
          content: Padding(
            padding: EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(
                  color: Color(0xFF2E7D32),
                  strokeWidth: 3.5,
                ),
                SizedBox(width: 20),
                Flexible(
                  child: Text(
                    'Generando Dictamen Oficial PDF...',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      await Future.delayed(const Duration(milliseconds: 120));

      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? await AuthService.getToken();
      final headers = {
        'Accept': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      };

      final responses = await Future.wait([
        http.get(Uri.parse('$_baseApi/reports/$auditId'), headers: headers),
        http.get(
          Uri.parse('$_baseApi/dashboard/executive?area=Todas&year=2026&audit_id=$auditId'),
          headers: headers,
        ),
      ]);

      final reportRes = responses[0];
      final dashRes = responses[1];

      Map<String, dynamic>? reportJson;
      if (reportRes.statusCode == 200) {
        reportJson = jsonDecode(utf8.decode(reportRes.bodyBytes)) as Map<String, dynamic>;
      }

      Map<String, dynamic>? dashJson;
      if (dashRes.statusCode == 200) {
        dashJson = jsonDecode(utf8.decode(dashRes.bodyBytes)) as Map<String, dynamic>;
      }

      if (reportJson == null && (overrideContent == null || overrideContent.trim().isEmpty)) {
        _closeDialog(context);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Este expediente aun no tiene un dictamen generado en el Modulo 10.'),
              backgroundColor: Color(0xFFE65100),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }

      final String title = _sanitizeText(
        overrideTitle ??
            reportJson?['report_title']?.toString() ??
            'DICTAMEN FINAL DE AUDITORIA DE CUMPLIMIENTO Y CONTROL INTERNO',
      );
      final String summary = _sanitizeText(
        overrideSummary ??
            reportJson?['executive_summary']?.toString() ??
            'Sin resumen ejecutivo registrado.',
      );
      final String content = _sanitizeText(
        overrideContent ?? reportJson?['full_report_content']?.toString() ?? '',
      );
      final String version = _sanitizeText(
        overrideVersion ?? reportJson?['report_version']?.toString() ?? 'v1.0',
      );
      final String status = _sanitizeText(
        overrideStatus ?? reportJson?['report_status']?.toString() ?? 'Borrador',
      );
      final String? hash = overrideHash ?? reportJson?['final_pdf_hash']?.toString();
      final bool isSigned = status.toLowerCase().contains('firmado') ||
          status.toLowerCase().contains('emitido') ||
          (hash != null && hash.isNotEmpty);

      final DateTime emitDate = overrideSignedAt ??
          (reportJson?['signed_at'] != null
              ? DateTime.tryParse(reportJson!['signed_at'].toString()) ?? DateTime.now()
              : DateTime.now());
      final String fechaEmision = emitDate.toLocal().toString().split('.')[0];

      final kpis = (dashJson?['kpis'] as Map<String, dynamic>?) ?? {};
      final double totalExposure = (kpis['total_exposure'] as num?)?.toDouble() ?? 0.0;
      final int activeFindings = (kpis['active_findings'] as num?)?.toInt() ?? 0;
      final double mitigationRate = (kpis['mitigation_rate'] as num?)?.toDouble() ?? 0.0;

      final List<dynamic> riskDist = (dashJson?['risk_distribution'] as List<dynamic>?) ?? [];
      final List<dynamic> findingTypes = (dashJson?['finding_types'] as List<dynamic>?) ?? [];

      Uint8List? logoBytes;
      try {
        final data = await rootBundle.load('assets/images/logo_mdnc.png');
        logoBytes = data.buffer.asUint8List();
      } catch (e) {
        debugPrint('Logo no encontrado en assets/images/logo_mdnc.png: $e');
      }

      final doc = pw.Document();
      final primaryBlue = PdfColor.fromHex('#003366');
      final institutionalGreen = PdfColor.fromHex('#2E7D32');

      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(30),
          header: (pw.Context ctx) => pw.Column(
            children: [
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  if (logoBytes != null) ...[
                    pw.Image(pw.MemoryImage(logoBytes), width: 44, height: 44),
                    pw.SizedBox(width: 12),
                  ],
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'MUNICIPALIDAD DISTRITAL DE NUEVA CAJAMARCA',
                          style: pw.TextStyle(
                            fontSize: 12,
                            fontWeight: pw.FontWeight.bold,
                            color: primaryBlue,
                          ),
                        ),
                        pw.Text(
                          'Organo de Control Institucional (OCI) | Auditoria de Sistemas e IA',
                          style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
                        ),
                        if (auditCode != null && auditCode.isNotEmpty)
                          pw.Text(
                            'Expediente Oficial: $auditCode',
                            style: pw.TextStyle(
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.grey800,
                            ),
                          ),
                      ],
                    ),
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: pw.BoxDecoration(
                      color: isSigned ? PdfColor.fromHex('#E8F5E9') : PdfColor.fromHex('#FFF3E0'),
                      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                      border: pw.Border.all(
                        color: isSigned ? institutionalGreen : PdfColor.fromHex('#E65100'),
                        width: 0.8,
                      ),
                    ),
                    child: pw.Text(
                      '$version | $status',
                      style: pw.TextStyle(
                        fontSize: 8,
                        fontWeight: pw.FontWeight.bold,
                        color: isSigned ? PdfColor.fromHex('#1B5E20') : PdfColor.fromHex('#E65100'),
                      ),
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 6),
              pw.Divider(thickness: 1.5, color: primaryBlue),
              pw.SizedBox(height: 8),
            ],
          ),
          footer: (pw.Context ctx) => pw.Column(
            children: [
              pw.Divider(color: PdfColors.grey400, thickness: 0.5),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Municipalidad Distrital de Nueva Cajamarca | ISO 31000 / ISO 27001',
                    style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600),
                  ),
                  pw.Text(
                    'Pagina ${ctx.pageNumber} de ${ctx.pagesCount} | Emitido: $fechaEmision',
                    style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600),
                  ),
                ],
              ),
            ],
          ),
          build: (pw.Context ctx) => [
            // TÍTULO ÚNICO DEL INFORME
            pw.Center(
              child: pw.Text(
                title.toUpperCase(),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 12.5,
                  fontWeight: pw.FontWeight.bold,
                  color: primaryBlue,
                ),
              ),
            ),
            pw.SizedBox(height: 12),

            // 1. RESUMEN EJECUTIVO (PRIMERO, COMO EN TODO INFORME GERENCIAL)
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                border: pw.Border.all(color: PdfColors.grey300, width: 0.6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'I. RESUMEN EJECUTIVO',
                    style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: primaryBlue),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(summary, style: const pw.TextStyle(fontSize: 9, lineSpacing: 2)),
                ],
              ),
            ),
            pw.SizedBox(height: 12),

            // 2. INDICADORES CLAVE Y GRÁFICOS VECTORIALES
            pw.Text(
              'II. INDICADORES DE CONTROL INTERNO Y ANALISIS GRAFICO (ISO 31000)',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: primaryBlue),
            ),
            pw.SizedBox(height: 6),
            pw.Row(
              children: [
                _buildKpiBox(
                  'Exposicion Financiera Activa',
                  'S/ ${_formatCurrency(totalExposure)}',
                  'Monto total en riesgo',
                  PdfColor.fromHex('#D32F2F'),
                ),
                pw.SizedBox(width: 8),
                _buildKpiBox(
                  'Hallazgos Activos',
                  '$activeFindings',
                  'Observaciones vigentes',
                  PdfColor.fromHex('#E65100'),
                ),
                pw.SizedBox(width: 8),
                _buildKpiBox(
                  'Tasa de Subsanacion',
                  '${mitigationRate.toStringAsFixed(1)}%',
                  'Efectividad de mitigacion',
                  institutionalGreen,
                ),
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(child: _buildSeverityChartBox(riskDist)),
                pw.SizedBox(width: 10),
                pw.Expanded(child: _buildOriginChartBox(findingTypes)),
              ],
            ),
            pw.SizedBox(height: 14),

            // 3. CUERPO DEL DICTAMEN (SIN TÍTULOS REPETIDOS Y CON HALLAZGOS EN TABLA CENTRALIZADA)
            ..._buildStructuredAuditBody(content, primaryBlue),
            pw.SizedBox(height: 16),

            // 4. CERTIFICACIÓN Y FIRMA DIGITAL (ISO 27001)
            pw.Container(
              padding: const pw.EdgeInsets.all(11),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#F8FAFC'),
                border: pw.Border.all(color: primaryBlue, width: 1),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'CERTIFICACION DE VALIDEZ DIGITAL Y CADENA DE CUSTODIA (ISO/IEC 27001)',
                    style: pw.TextStyle(fontSize: 8.8, fontWeight: pw.FontWeight.bold, color: primaryBlue),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    isSigned
                        ? 'Documento expedido conforme a la Ley Organica de Municipalidades N 27972, las Normas Generales de Control Gubernamental e ISO 31000. Contenido sellado criptograficamente de forma inmutable.'
                        : 'VISTA PREVIA - BORRADOR EN REVISION HUMANA. Este documento aun no cuenta con firma digital definitiva ni cierre de expediente.',
                    style: const pw.TextStyle(fontSize: 7.8, color: PdfColors.grey700),
                  ),
                  pw.SizedBox(height: 6),
                  pw.Text(
                    'Huella Criptografica SHA-256:',
                    style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
                  ),
                  pw.Text(
                    (hash != null && hash.isNotEmpty) ? hash : 'PENDIENTE DE FIRMA ELECTRONICA',
                    style: pw.TextStyle(fontSize: 7.5, font: pw.Font.courier()),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

      final pdfBytes = await doc.save();
      _closeDialog(context);

      final fileCode = (auditCode != null && auditCode.isNotEmpty) ? auditCode : auditId.substring(0, 8);
      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdfBytes,
        name: 'Dictamen_Oficial_${fileCode}_$version.pdf',
      );
    } catch (e) {
      _closeDialog(context);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al generar el PDF oficial: $e'),
            backgroundColor: const Color(0xFFD32F2F),
          ),
        );
      }
    }
  }

  /// Limpia caracteres Unicode que la fuente PDF estándar convierte en cuadros (☒)
  static String _sanitizeText(String input) {
    return input
        .replaceAll('—', '-')
        .replaceAll('–', '-')
        .replaceAll('•', '-')
        .replaceAll('“', '"')
        .replaceAll('”', '"')
        .replaceAll('’', "'")
        .replaceAll('‘', "'")
        .replaceAll('°', ' ')
        .replaceAll('º', ' ');
  }

  static void _closeDialog(BuildContext context) {
    if (context.mounted && Navigator.of(context, rootNavigator: true).canPop()) {
      Navigator.of(context, rootNavigator: true).pop();
    }
  }

  static pw.Widget _buildKpiBox(String title, String value, String subtitle, PdfColor color) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(9),
        decoration: pw.BoxDecoration(
          color: PdfColors.grey50,
          border: pw.Border.all(color: color, width: 1),
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(title, style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
            pw.SizedBox(height: 3),
            pw.Text(value, style: pw.TextStyle(fontSize: 13.5, fontWeight: pw.FontWeight.bold, color: color)),
            pw.SizedBox(height: 2),
            pw.Text(subtitle, style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey600)),
          ],
        ),
      ),
    );
  }

  static pw.Widget _buildSeverityChartBox(List<dynamic> riskDist) {
    final Map<String, int> counts = {'Crítico': 0, 'Alto': 0, 'Medio': 0, 'Bajo': 0};
    for (final item in riskDist) {
      final m = item as Map<String, dynamic>;
      final lvl = (m['level'] ?? '').toString();
      final cnt = (m['count'] as num?)?.toInt() ?? 0;
      if (counts.containsKey(lvl)) counts[lvl] = cnt;
    }
    final total = counts.values.fold<int>(0, (a, b) => a + b);
    final colors = {
      'Crítico': PdfColor.fromHex('#D32F2F'),
      'Alto': PdfColor.fromHex('#F57C00'),
      'Medio': PdfColor.fromHex('#FBC02D'),
      'Bajo': PdfColor.fromHex('#388E3C'),
    };

    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300, width: 0.6),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('Distribucion por Severidad (ISO 31000)', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 8),
          ...counts.entries.map((e) {
            final ratio = total > 0 ? (e.value / total) : 0.0;
            final pct = (ratio * 100).toStringAsFixed(0);
            return pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 5),
              child: pw.Row(
                children: [
                  pw.SizedBox(width: 42, child: pw.Text(e.key, style: const pw.TextStyle(fontSize: 7.8))),
                  pw.Expanded(
                    child: pw.Container(
                      height: 8,
                      decoration: const pw.BoxDecoration(color: PdfColors.grey200, borderRadius: pw.BorderRadius.all(pw.Radius.circular(3))),
                      child: pw.Row(
                        children: [
                          if (ratio > 0)
                            pw.Expanded(
                              flex: (ratio * 100).round().clamp(1, 100),
                              child: pw.Container(
                                decoration: pw.BoxDecoration(color: colors[e.key], borderRadius: const pw.BorderRadius.all(pw.Radius.circular(3))),
                              ),
                            ),
                          if (ratio < 1.0)
                            pw.Expanded(
                              flex: ((1.0 - ratio) * 100).round().clamp(1, 100),
                              child: pw.SizedBox(),
                            ),
                        ],
                      ),
                    ),
                  ),
                  pw.SizedBox(width: 6),
                  pw.SizedBox(
                    width: 44,
                    child: pw.Text('${e.value} ($pct%)', textAlign: pw.TextAlign.right, style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  static pw.Widget _buildOriginChartBox(List<dynamic> findingTypes) {
    int iaCount = 0;
    int lawCount = 0;
    for (final item in findingTypes) {
      final m = item as Map<String, dynamic>;
      final t = (m['type'] ?? '').toString().toUpperCase();
      final cnt = (m['count'] as num?)?.toInt() ?? 0;
      if (t == 'IA') {
        iaCount = cnt;
      } else {
        lawCount += cnt;
      }
    }
    final total = iaCount + lawCount;

    pw.Widget rowBar(String label, int count, PdfColor color) {
      final ratio = total > 0 ? (count / total) : 0.0;
      final pct = (ratio * 100).toStringAsFixed(0);
      return pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 8),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(label, style: const pw.TextStyle(fontSize: 7.8)),
                pw.Text('$count hallazgo(s) ($pct%)', style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
              ],
            ),
            pw.SizedBox(height: 3),
            pw.Container(
              height: 10,
              decoration: const pw.BoxDecoration(color: PdfColors.grey200, borderRadius: pw.BorderRadius.all(pw.Radius.circular(3))),
              child: pw.Row(
                children: [
                  if (ratio > 0)
                    pw.Expanded(
                      flex: (ratio * 100).round().clamp(1, 100),
                      child: pw.Container(
                        decoration: pw.BoxDecoration(color: color, borderRadius: const pw.BorderRadius.all(pw.Radius.circular(3))),
                      ),
                    ),
                  if (ratio < 1.0)
                    pw.Expanded(
                      flex: ((1.0 - ratio) * 100).round().clamp(1, 100),
                      child: pw.SizedBox(),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300, width: 0.6),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('Origen de Detecciones (IA vs. Marco Legal)', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 10),
          rowBar('Inteligencia Artificial (Isolation Forest)', iaCount, PdfColor.fromHex('#00ACC1')),
          rowBar('Motor Normativo / Marco Legal', lawCount, PdfColor.fromHex('#5E35B1')),
        ],
      ),
    );
  }

  /// Parsea el Markdown del dictamen:
  /// - Omite cabeceras redundantes (título/expediente/entidad ya presentes en el header oficial).
  /// - Agrupa automáticamente todos los bloques `### Hallazgo #...` en una sola TABLA profesional.
  static List<pw.Widget> _buildStructuredAuditBody(String markdown, PdfColor primaryBlue) {
    final widgets = <pw.Widget>[];
    final lines = markdown.split('\n');

    final List<List<String>> findingsTableRows = [];
    Map<String, String>? currentFinding;

    void flushFindingsTable() {
      if (currentFinding != null) {
        findingsTableRows.add([
          currentFinding!['codigo'] ?? '-',
          currentFinding!['condicion'] ?? '-',
          currentFinding!['criterio'] ?? '-',
          currentFinding!['impacto'] ?? '-',
          currentFinding!['riesgo'] ?? '-',
        ]);
        currentFinding = null;
      }
      if (findingsTableRows.isNotEmpty) {
        widgets.add(pw.SizedBox(height: 6));
        widgets.add(
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: pw.BoxDecoration(color: primaryBlue),
            oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
            cellStyle: const pw.TextStyle(fontSize: 7.5, lineSpacing: 1.5),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
            columnWidths: {
              0: const pw.FlexColumnWidth(1.5),
              1: const pw.FlexColumnWidth(3.6),
              2: const pw.FlexColumnWidth(2.2),
              3: const pw.FlexColumnWidth(1.3),
              4: const pw.FlexColumnWidth(0.9),
            },
            headers: ['Codigo / Tipo', 'Condicion (Hecho Observado)', 'Criterio Legal', 'Impacto', 'Nivel'],
            data: List<List<String>>.from(findingsTableRows),
          ),
        );
        widgets.add(pw.SizedBox(height: 10));
        findingsTableRows.clear();
      }
    }

    pw.Widget buildRichLine(String text, {double fontSize = 9}) {
      final parts = text.split('**');
      final spans = <pw.InlineSpan>[];
      for (int i = 0; i < parts.length; i++) {
        if (parts[i].isEmpty) continue;
        spans.add(
          pw.TextSpan(
            text: parts[i],
            style: pw.TextStyle(
              fontSize: fontSize,
              fontWeight: i.isOdd ? pw.FontWeight.bold : pw.FontWeight.normal,
              lineSpacing: 2,
            ),
          ),
        );
      }
      return pw.RichText(text: pw.TextSpan(children: spans));
    }

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) {
        if (currentFinding == null) widgets.add(pw.SizedBox(height: 4));
        continue;
      }

      // 1. Omitir cabecera redundante que ya está en el encabezado oficial del PDF
      final cleanPlain = line.replaceAll('**', '').replaceAll('#', '').trim().toUpperCase();
      if (cleanPlain.startsWith('DICTAMEN FINAL DE AUDITOR') ||
          cleanPlain.startsWith('EXPEDIENTE OFICIAL:') ||
          cleanPlain.startsWith('ENTIDAD:') ||
          cleanPlain.startsWith('AREA AUDITADA:') ||
          cleanPlain.startsWith('ÁREA AUDITADA:') ||
          cleanPlain.startsWith('FECHA DE EMISION:') ||
          cleanPlain.startsWith('FECHA DE EMISIÓN:')) {
        continue;
      }

      // 2. Detectar inicio de un Hallazgo para agruparlo en la tabla
      if (line.startsWith('### ') && line.toLowerCase().contains('hallazgo')) {
        if (currentFinding != null) {
          findingsTableRows.add([
            currentFinding!['codigo'] ?? '-',
            currentFinding!['condicion'] ?? '-',
            currentFinding!['criterio'] ?? '-',
            currentFinding!['impacto'] ?? '-',
            currentFinding!['riesgo'] ?? '-',
          ]);
        }
        final headerText = line.substring(4).replaceAll('**', '').trim();
        final colonIdx = headerText.indexOf(':');
        final codePart = colonIdx != -1 ? headerText.substring(colonIdx + 1).trim() : headerText;
        currentFinding = {
          'codigo': codePart,
          'condicion': '',
          'criterio': '',
          'impacto': '',
          'riesgo': '',
        };
        continue;
      }

      // 3. Capturar campos del hallazgo actual
      if (currentFinding != null && (line.startsWith('- ') || line.startsWith('* '))) {
        final itemText = line.substring(2).replaceAll('**', '').trim();
        final lower = itemText.toLowerCase();
        if (lower.startsWith('condicion:') || lower.startsWith('condición:')) {
          currentFinding!['condicion'] = itemText.substring(itemText.indexOf(':') + 1).trim();
          continue;
        } else if (lower.startsWith('criterio:')) {
          currentFinding!['criterio'] = itemText.substring(itemText.indexOf(':') + 1).trim();
          continue;
        } else if (lower.startsWith('impacto')) {
          currentFinding!['impacto'] = itemText.substring(itemText.indexOf(':') + 1).trim();
          continue;
        } else if (lower.startsWith('nivel de riesgo:') || lower.startsWith('riesgo:')) {
          currentFinding!['riesgo'] = itemText.substring(itemText.indexOf(':') + 1).trim();
          continue;
        }
      }

      // Si llega una nueva sección (##) o texto normal, cerrar la tabla de hallazgos acumulados
      flushFindingsTable();

      if (line.startsWith('## ')) {
        widgets.add(pw.SizedBox(height: 8));
        widgets.add(pw.Text(
          line.substring(3).replaceAll('**', '').trim(),
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: primaryBlue),
        ));
        widgets.add(pw.Divider(color: PdfColors.grey300, thickness: 0.5));
      } else if (line.startsWith('### ')) {
        widgets.add(pw.SizedBox(height: 6));
        widgets.add(pw.Text(
          line.substring(4).replaceAll('**', '').trim(),
          style: pw.TextStyle(fontSize: 9.2, fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey900),
        ));
      } else if (line.startsWith('- ') || line.startsWith('* ')) {
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 10, bottom: 3),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  width: 4,
                  height: 4,
                  margin: const pw.EdgeInsets.only(top: 4, right: 6),
                  decoration: pw.BoxDecoration(color: primaryBlue, shape: pw.BoxShape.circle),
                ),
                pw.Expanded(child: buildRichLine(line.substring(2).trim())),
              ],
            ),
          ),
        );
      } else {
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 3),
            child: buildRichLine(line),
          ),
        );
      }
    }

    flushFindingsTable();
    return widgets;
  }

  static String _formatCurrency(double amount) {
    final parts = amount.toStringAsFixed(2).split('.');
    final intPart = parts[0].replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return '$intPart.${parts[1]}';
  }
}