import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/config/api_config.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/report_model.dart';
import '../../services/auth_service.dart';
import '../../services/audit_session_provider.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:dart_quill_delta/dart_quill_delta.dart' as quill_delta;
import '../../services/official_audit_pdf_service.dart';

/// Pantalla del Módulo 10: Inteligencia Generativa para Informes
///
/// Implementa controles de seguridad de la información bajo ISO 27001:
/// - Generación y asistencia por modelos de lenguaje (GPT-4o, Claude 3.5, Gemini 1.5).
/// - Versionamiento continuo e historial inmutable de cambios (report_changelogs).
/// - Firma digital, huella criptográfica SHA-256 y congelamiento en modo Solo Lectura.
class AIReportsScreen extends StatefulWidget {
  final ReportModel? initialReport;
  final String? auditId;
  final bool autoFetch;

  const AIReportsScreen({
    super.key,
    this.initialReport,
    this.auditId,
    this.autoFetch = true,
  });

  @override
  State<AIReportsScreen> createState() => _AIReportsScreenState();
}

class _AIReportsScreenState extends State<AIReportsScreen> {
  final String _apiBaseUrl = '${ApiConfig.apiV1}/reports';

  ReportModel? _report;
  bool _isLoading = false;
  bool _isSaving = false;
  bool _isGenerating = false;
  bool _isSigning = false;
  bool _isPolishing = false;
  bool _isExportingPdf = false;
  String? _errorMessage;

  String _selectedModel = 'Gemini 2.5 Flash';
  final List<String> _availableModels = [
    'Gemini 2.5 Flash',
  ];

  late final TextEditingController _summaryController;
  late quill.QuillController _quillController;
  final FocusNode _editorFocusNode = FocusNode();
  final ScrollController _editorScrollController = ScrollController();

  String _resolveAuditId() {
    if (widget.auditId != null && widget.auditId!.trim().isNotEmpty) {
      return widget.auditId!.trim();
    }
    try {
      final session = Provider.of<AuditSessionProvider?>(context, listen: false);
      if (session != null && session.hasActiveAudit) {
        return session.activeAuditId!;
      }
    } catch (_) {}
    return AuditSessionProvider.instance.activeAuditId ?? '5522bb97-dc24-4416-8500-e8b0deaf8180';
  }

  @override
  void didUpdateWidget(covariant AIReportsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.auditId != oldWidget.auditId) {
      _fetchReport();
    }
  }

  @override
  void initState() {
    super.initState();
    _summaryController = TextEditingController();
    _quillController = quill.QuillController.basic();

    if (widget.initialReport != null) {
      _report = widget.initialReport;
      _populateControllers();
    } else if (widget.autoFetch) {
      _fetchReport();
    }
  }

  @override
  void dispose() {
    _summaryController.dispose();
    _quillController.dispose();
    _editorFocusNode.dispose();
    _editorScrollController.dispose();
    super.dispose();
  }

  /// Convierte Markdown del backend/Gemini a documento visual de Flutter Quill
  quill.Document _markdownToQuillDocument(String md) {
    final delta = quill_delta.Delta();
    final lines = md.replaceAll('\r\n', '\n').split('\n');

    if (lines.isEmpty || md.trim().isEmpty) {
      delta.insert('\n');
      return quill.Document.fromDelta(delta);
    }

    final inlineRegex = RegExp(r'(\*\*[^*]+\*\*|\*[^*]+\*)');

    for (final rawLine in lines) {
      String line = rawLine;
      Map<String, dynamic>? lineAttrs;

      if (line.startsWith('### ')) {
        line = line.substring(4);
        lineAttrs = {'header': 3};
      } else if (line.startsWith('## ')) {
        line = line.substring(3);
        lineAttrs = {'header': 2};
      } else if (line.startsWith('# ')) {
        line = line.substring(2);
        lineAttrs = {'header': 1};
      } else if (line.startsWith('- ') || line.startsWith('* ')) {
        line = line.substring(2);
        lineAttrs = {'list': 'bullet'};
      } else if (RegExp(r'^\d+\.\s+').hasMatch(line)) {
        line = line.replaceFirst(RegExp(r'^\d+\.\s+'), '');
        lineAttrs = {'list': 'ordered'};
      }

      int lastIndex = 0;
      for (final match in inlineRegex.allMatches(line)) {
        if (match.start > lastIndex) {
          delta.insert(line.substring(lastIndex, match.start));
        }
        final token = match.group(0)!;
        if (token.startsWith('**') && token.endsWith('**')) {
          delta.insert(token.substring(2, token.length - 2), {'bold': true});
        } else if (token.startsWith('*') && token.endsWith('*')) {
          delta.insert(token.substring(1, token.length - 1), {'italic': true});
        }
        lastIndex = match.end;
      }

      if (lastIndex < line.length) {
        delta.insert(line.substring(lastIndex));
      }

      delta.insert('\n', lineAttrs);
    }

    return quill.Document.fromDelta(delta);
  }

  /// Convierte el documento visual de Flutter Quill de vuelta a Markdown para PostgreSQL/Gemini/PDF
  String _quillDocumentToMarkdown(quill.Document doc) {
    final ops = doc.toDelta().toList();
    final buffer = StringBuffer();
    final currentLine = StringBuffer();
    int orderedCounter = 1;

    for (final op in ops) {
      if (op.data is! String) continue;
      final text = op.data as String;
      final attrs = op.attributes ?? {};
      final parts = text.split('\n');

      for (int i = 0; i < parts.length; i++) {
        String segment = parts[i];
        if (segment.isNotEmpty) {
          if (attrs['bold'] == true) segment = '**$segment**';
          if (attrs['italic'] == true) segment = '*$segment*';
          currentLine.write(segment);
        }

        if (i < parts.length - 1) {
          String lineText = currentLine.toString();
          currentLine.clear();

          final header = attrs['header'];
          final listType = attrs['list'];

          if (header == 1) {
            buffer.writeln('# $lineText');
            orderedCounter = 1;
          } else if (header == 2) {
            buffer.writeln('## $lineText');
            orderedCounter = 1;
          } else if (header == 3) {
            buffer.writeln('### $lineText');
            orderedCounter = 1;
          } else if (listType == 'bullet') {
            buffer.writeln('- $lineText');
            orderedCounter = 1;
          } else if (listType == 'ordered') {
            buffer.writeln('$orderedCounter. $lineText');
            orderedCounter++;
          } else {
            buffer.writeln(lineText);
            orderedCounter = 1;
          }
        }
      }
    }

    if (currentLine.isNotEmpty) {
      buffer.write(currentLine.toString());
    }

    return buffer.toString().trimRight();
  }

  void _populateControllers() {
    if (_report != null) {
      _summaryController.text = _report!.executiveSummary;
      _quillController.document = _markdownToQuillDocument(_report!.fullReportContent);
      _quillController.readOnly = _report!.isSigned || _report!.isFrozen;
      if (_availableModels.contains(_report!.modelUsed)) {
        _selectedModel = _report!.modelUsed;
      }
    }
  }

  Future<String?> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('jwt_token') ?? await AuthService.getToken();
  }

  /// Consulta el informe de la auditoría seleccionada
  Future<void> _fetchReport() async {
    final effectiveAuditId = _resolveAuditId();

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final token = await _getToken();
      final url = '$_apiBaseUrl/$effectiveAuditId';

      final response = await http.get(
        Uri.parse(url),
        headers: {
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        setState(() {
          _report = ReportModel.fromJson(decoded);
          _populateControllers();
          _isLoading = false;
          _errorMessage = null;
        });
      } else if (response.statusCode == 404) {
        // Lienzo en blanco: No existe informe aún para este expediente nuevo (ej. AUD-2026-005)
        // Se limpia/reinicia el estado inicial sin candado para permitir generación fresca con IA
        setState(() {
          _report = null;
          _summaryController.clear();
          _quillController.document = quill.Document();
          _quillController.readOnly = false;
          _isLoading = false;
          _errorMessage = null;
        });
      } else {
        setState(() {
          _errorMessage = 'Error ${response.statusCode}: ${response.body}';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo conectar con el servidor: $e';
        _isLoading = false;
      });
    }
  }

  /// Genera o regenera el borrador con IA
  Future<void> _generateAiDraft() async {
    if (_report?.isSigned == true || _report?.isFrozen == true) return;

    setState(() => _isGenerating = true);

    try {
      final token = await _getToken();
      final effectiveAuditId = _resolveAuditId();
      final response = await http.post(
        Uri.parse('$_apiBaseUrl/$effectiveAuditId/generate'),
        headers: {
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({'model_used': _selectedModel}),
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final updated = ReportModel.fromJson(decoded);
        setState(() {
          _report = updated;
          _populateControllers();
          _isGenerating = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.auto_awesome, color: Colors.white, size: 20),
                SizedBox(width: 8),
                Text('Borrador sintetizado con éxito mediante IA.'),
              ],
            ),
            backgroundColor: Color(0xFF1976D2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        setState(() => _isGenerating = false);
        _showErrorSnackBar('Fallo al generar borrador: ${response.body}');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isGenerating = false);
      _showErrorSnackBar('Error de conexión: $e');
    }
  }

  /// Guarda las modificaciones manuales del informe (PATCH)
  Future<void> _saveDraft() async {
    if (_report == null) {
      _showErrorSnackBar('Debe generar el borrador con IA antes de guardar cambios manuales.');
      return;
    }
    if (_report!.isSigned || _report!.isFrozen) return;

    setState(() => _isSaving = true);

    try {
      final token = await _getToken();
      final body = {
        'executive_summary': _summaryController.text,
        'full_report_content': _quillDocumentToMarkdown(_quillController.document),
        'model_used': _selectedModel,
        'change_comment': 'Ajuste manual del auditor en el texto del informe.',
      };

      final response = await http.patch(
        Uri.parse('$_apiBaseUrl/${_report!.id}'),
        headers: {
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode(body),
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final updated = ReportModel.fromJson(decoded);
        setState(() {
          _report = updated;
          _populateControllers();
          _isSaving = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Text('Borrador actualizado a versión ${updated.reportVersion} (En Revisión Humana).'),
              ],
            ),
            backgroundColor: const Color(0xFF2E7D32),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        setState(() => _isSaving = false);
        _showErrorSnackBar('Error al guardar: ${response.body}');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showErrorSnackBar('Error de comunicación: $e');
    }
  }

  /// Llama a POST /api/v1/reports/{id}/polish para corregir ortografía y redacción con Gemini
  Future<void> _polishDraft() async {
    if (_report == null) {
      _showErrorSnackBar('Primero genere un borrador antes de pulir la redacción.');
      return;
    }
    if (_report!.isSigned || _report!.isFrozen) return;

    setState(() => _isPolishing = true);

    try {
      final token = await _getToken();
      final response = await http.post(
        Uri.parse('$_apiBaseUrl/${_report!.id}/polish'),
        headers: {
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'executive_summary': _summaryController.text,
         'full_report_content': _quillDocumentToMarkdown(_quillController.document),
        }),
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final updated = ReportModel.fromJson(decoded);
        setState(() {
          _report = updated;
          _populateControllers();
          _isPolishing = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.auto_fix_high_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Text('Redacción y ortografía depuradas (${updated.reportVersion}).'),
              ],
            ),
            backgroundColor: const Color(0xFF2E7D32),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        setState(() => _isPolishing = false);
        _showErrorSnackBar('Error al pulir redacción: ${response.body}');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isPolishing = false);
      _showErrorSnackBar('Error de conexión: $e');
    }
  }

  /// Muestra diálogo crítico antes de firmar electrónicamente y cerrar expediente
  void _confirmAndSignReport() {
    if (_report == null) {
      _showErrorSnackBar('Debe generar el borrador con IA antes de firmar electrónicamente.');
      return;
    }
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.verified_user_rounded, color: Color(0xFFD32F2F), size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Firma Digital y Cierre (ISO 27001)',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFD32F2F).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFD32F2F).withValues(alpha: 0.3)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: Color(0xFFD32F2F), size: 22),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Esta acción es irreversible. Se estampará la firma digital y el expediente completo pasará a modo Solo Lectura.',
                      style: TextStyle(
                        color: Color(0xFFD32F2F),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Al firmar digitalmente:\n'
              '• El estado cambiará a "Firmado/Emitido".\n'
              '• Se calculará la huella criptográfica SHA-256 del dictamen.\n'
              '• Se activará el bloqueo de inmutabilidad en la base de datos (is_frozen = true).\n'
              '• Todo cambio posterior quedará legalmente restringido.',
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8)),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(
              'Cancelar',
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7)),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              _executeSignAndFreeze();
            },
            icon: const Icon(Icons.draw_rounded, size: 18),
            label: const Text('Firmar y Congelar Expediente'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E7D32),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ],
      ),
    );
  }

  /// Ejecuta el endpoint POST /api/v1/reports/{id}/sign_and_freeze
  Future<void> _executeSignAndFreeze() async {
    if (_report == null) return;

    setState(() => _isSigning = true);

    try {
      final token = await _getToken();
      final response = await http.post(
        Uri.parse('$_apiBaseUrl/${_report!.id}/sign_and_freeze'),
        headers: {
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final signed = ReportModel.fromJson(decoded);
        setState(() {
          _report = signed;
          _populateControllers();
          _isSigning = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.verified, color: Colors.white, size: 20),
                SizedBox(width: 8),
                Text('Expediente firmado digitalmente con éxito y congelado en modo Solo Lectura.'),
              ],
            ),
            backgroundColor: Color(0xFF2E7D32),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        setState(() => _isSigning = false);
        _showErrorSnackBar('Fallo al firmar: ${response.body}');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSigning = false);
      _showErrorSnackBar('Error de comunicación: $e');
    }
  }

  /// Genera y descarga el Dictamen Oficial en PDF (Diseño institucional MDNC)
  Future<void> _downloadSignedPdf() async {
    if (_report == null || _isExportingPdf) return;
    setState(() => _isExportingPdf = true);
    try {
      await OfficialAuditPdfService.generateAndDownload(
        context,
        auditId: _resolveAuditId(),
        auditCode: AuditSessionProvider.instance.activeAuditCode,
        overrideTitle: _report!.reportTitle,
        overrideSummary: _summaryController.text,
        overrideContent: _quillDocumentToMarkdown(_quillController.document),
        overrideVersion: _report!.reportVersion,
        overrideStatus: _report!.reportStatus,
        overrideHash: _report!.finalPdfHash,
        overrideSignedAt: _report!.signedAt,
      );
    } finally {
      if (mounted) setState(() => _isExportingPdf = false);
    }
  }

  /// Modal con la bitácora inmutable de cambios (report_changelogs)
  void _openChangelogsModal() {
    final logs = _report?.changelogs ?? [];

    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).cardColor,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final onSurface = Theme.of(context).colorScheme.onSurface;
        final colorScheme = Theme.of(context).colorScheme;

        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          maxChildSize: 0.9,
          minChildSize: 0.4,
          expand: false,
          builder: (_, scrollCtrl) {
            return Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(Icons.manage_history_rounded, color: colorScheme.primary, size: 26),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Historial de Auditoría y Cambios (ISO 27001)',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Registro inmutable de trazabilidad de ediciones humanas y firmas electrónicas',
                    style: TextStyle(fontSize: 13, color: onSurface.withValues(alpha: 0.7)),
                  ),
                  const Divider(height: 24),
                  if (logs.isEmpty)
                    Expanded(
                      child: Center(
                        child: Text(
                          'No hay registros de cambios previos para este informe.',
                          style: TextStyle(color: onSurface.withValues(alpha: 0.5)),
                        ),
                      ),
                    )
                  else
                    Expanded(
                      child: ListView.separated(
                        controller: scrollCtrl,
                        itemCount: logs.length,
                        separatorBuilder: (context, index) => const SizedBox(height: 12),
                        itemBuilder: (context, i) {
                          final log = logs[i];
                          final dateText = log.changedAt != null
                              ? '${log.changedAt!.day.toString().padLeft(2, '0')}/${log.changedAt!.month.toString().padLeft(2, '0')}/${log.changedAt!.year} ${log.changedAt!.hour.toString().padLeft(2, '0')}:${log.changedAt!.minute.toString().padLeft(2, '0')}'
                              : 'Fecha no registrada';

                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: colorScheme.surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: colorScheme.outline.withValues(alpha: 0.15)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(Icons.person_pin_rounded, size: 16, color: colorScheme.primary),
                                        const SizedBox(width: 6),
                                        Text(
                                          log.auditorName,
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                            color: colorScheme.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      dateText,
                                      style: TextStyle(fontSize: 11, color: onSurface.withValues(alpha: 0.6)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  log.changeDescription,
                                  style: TextStyle(fontSize: 13, color: onSurface),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFFD32F2F),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // --- INTERFAZ DE USUARIO ---

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final cardColor = theme.cardColor;
    final onSurface = colorScheme.onSurface;

    final bool isReadOnly = _report?.isSigned == true || _report?.isFrozen == true;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: _isLoading
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: colorScheme.primary),
                    const SizedBox(height: 16),
                    Text(
                      'Cargando expediente de informe de auditoría e historial...',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              )
            : _errorMessage != null && _report == null
                ? Center(
                    child: Card(
                      color: cardColor,
                      margin: const EdgeInsets.all(24),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.error_outline, color: Color(0xFFD32F2F), size: 48),
                            const SizedBox(height: 12),
                            Text(
                              _errorMessage!,
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 16, color: onSurface, fontWeight: FontWeight.w500),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: _fetchReport,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Reintentar sincronización'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. Barra Superior con Título y Subtítulo
                        _buildHeaderCard(context, colorScheme, cardColor, onSurface),
                        const SizedBox(height: 16),

                        // Banner de Inmutabilidad si está firmado/congelado
                        if (isReadOnly) ...[
                          _buildImmutabilityBanner(context, onSurface),
                          const SizedBox(height: 16),
                        ],

                        // 2. KPIs Superiores: Versión, Estado Semaforizado, Huella SHA-256
                        _buildKpiRow(context, cardColor, onSurface),
                        const SizedBox(height: 20),

                        // 3. Layout Principal (Split View)
                        _buildSplitView(context, colorScheme, cardColor, onSurface, isReadOnly),
                        const SizedBox(height: 24),

                        // 4. Acciones y Cierre Legal (Bottom Bar)
                        _buildBottomActions(context, colorScheme, cardColor, onSurface, isReadOnly),
                      ],
                    ),
                  ),
      ),
    );
  }

  /// Encabezado con estética institucional y tipografía adaptativa
  Widget _buildHeaderCard(
    BuildContext context,
    ColorScheme colorScheme,
    Color cardColor,
    Color onSurface,
  ) {
    String? auditCodeBadge;
    try {
      final session = Provider.of<AuditSessionProvider?>(context);
      auditCodeBadge = session?.activeAuditCode;
    } catch (_) {}

    return Card(
      color: cardColor,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.psychology_rounded, color: colorScheme.primary, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      Text(
                        'Inteligencia Generativa para Informes (Módulo 10)',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: onSurface,
                        ),
                      ),
                      if (auditCodeBadge != null && auditCodeBadge.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: colorScheme.primary.withValues(alpha: 0.3)),
                          ),
                          child: Text(
                            'Expediente: $auditCodeBadge',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.primary,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Elaboración de dictámenes asistidos por IA, trazabilidad inmutable y firma digital bajo ISO 27001',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: onSurface,
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: Icon(Icons.sync, color: colorScheme.primary),
              tooltip: 'Actualizar informe',
              onPressed: _fetchReport,
            ),
          ],
        ),
      ),
    );
  }

  /// Banner de conformidad ISO 27001 para informes cerrados
  Widget _buildImmutabilityBanner(BuildContext context, Color onSurface) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF2E7D32).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF2E7D32).withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_rounded, color: Color(0xFF2E7D32), size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'EXPEDIENTE CERRADO E INMUTABLE (MODO SOLO LECTURA)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: Color(0xFF2E7D32),
                  ),
                ),
                Text(
                  'Este dictamen ha sido sellado con firma digital conforme al control A.12.4 de ISO 27001. No se permiten ediciones posteriores.',
                  style: TextStyle(fontSize: 12, color: onSurface.withValues(alpha: 0.8)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 3 KPIs Superiores requeridos: Versión Actual, Estado del Informe, Huella SHA-256
  Widget _buildKpiRow(BuildContext context, Color cardColor, Color onSurface) {
    final version = _report?.reportVersion ?? 'v1.0';
    final status = _report?.reportStatus ?? 'Sin generar';
    final hash = _report?.finalPdfHash;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 850;

        final kpi1 = _buildKpiCard(
          context: context,
          title: 'Versión Actual',
          child: Text(
            version,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: onSurface,
              fontFamily: 'monospace',
            ),
          ),
          subtitle: 'Historial de control de versiones continuas',
          icon: Icons.layers_outlined,
          accentColor: const Color(0xFF1976D2),
        );

        final kpi2 = _buildKpiCard(
          context: context,
          title: 'Estado del Informe',
          child: _buildStatusChip(status),
          subtitle: 'Ciclo de vida del dictamen oficial',
          icon: Icons.assignment_turned_in_outlined,
          accentColor: _getStatusColor(status),
        );

        final kpi3 = _buildKpiCard(
          context: context,
          title: 'Huella Criptográfica SHA-256',
          child: hash != null && hash.isNotEmpty
              ? SelectableText(
                  hash.length > 20 ? '${hash.substring(0, 16)}...' : hash,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'monospace',
                    color: Color(0xFF2E7D32),
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.hourglass_empty_rounded, size: 18, color: const Color(0xFFE65100).withValues(alpha: 0.8)),
                    const SizedBox(width: 6),
                    const Text(
                      'Pendiente de Firma',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFE65100),
                      ),
                    ),
                  ],
                ),
          subtitle: hash != null ? 'Sello digital verificado e inmutable' : 'Requiere firma electrónica para cierre',
          icon: Icons.fingerprint_rounded,
          accentColor: hash != null ? const Color(0xFF2E7D32) : const Color(0xFFE65100),
        );

        if (isNarrow) {
          return Column(
            children: [
              kpi1,
              const SizedBox(height: 12),
              kpi2,
              const SizedBox(height: 12),
              kpi3,
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: kpi1),
            const SizedBox(width: 16),
            Expanded(child: kpi2),
            const SizedBox(width: 16),
            Expanded(child: kpi3),
          ],
        );
      },
    );
  }

  Widget _buildKpiCard({
    required BuildContext context,
    required String title,
    required Widget child,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
  }) {
    final theme = Theme.of(context);
    final cardColor = theme.cardColor;
    final onSurface = theme.colorScheme.onSurface;

    return Card(
      color: cardColor,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: accentColor, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: 4),
                  child,
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: onSurface.withValues(alpha: 0.5),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    final lower = status.toLowerCase();
    if (lower.contains('firmado') || lower.contains('emitido')) {
      return const Color(0xFF2E7D32); // Verde
    } else if (lower.contains('revisión') || lower.contains('revision')) {
      return const Color(0xFFE65100); // Naranja
    } else if (lower.contains('sin generar') || lower.contains('pendiente')) {
      return const Color(0xFF757575); // Gris neutro (Lienzo en blanco)
    } else {
      return const Color(0xFF0288D1); // Azul (Borrador IA)
    }
  }

  Widget _buildStatusChip(String status) {
    final color = _getStatusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        status,
        style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 13),
      ),
    );
  }

  /// Split View: Panel Izquierdo (Parámetros y Resumen) / Panel Derecho (Editor y Bitácora)
  Widget _buildSplitView(
    BuildContext context,
    ColorScheme colorScheme,
    Color cardColor,
    Color onSurface,
    bool isReadOnly,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isStack = constraints.maxWidth < 950;

        final leftPanel = _buildLeftPanel(context, colorScheme, cardColor, onSurface, isReadOnly);
        final rightPanel = _buildRightPanel(context, colorScheme, cardColor, onSurface, isReadOnly);

        if (isStack) {
          return Column(
            children: [
              leftPanel,
              const SizedBox(height: 20),
              rightPanel,
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 4, child: leftPanel),
            const SizedBox(width: 20),
            Expanded(flex: 6, child: rightPanel),
          ],
        );
      },
    );
  }

  /// Panel Izquierdo: Modelo IA, botón "Generar Borrador IA" y TextField Resumen Ejecutivo
  Widget _buildLeftPanel(
    BuildContext context,
    ColorScheme colorScheme,
    Color cardColor,
    Color onSurface,
    bool isReadOnly,
  ) {
    return Card(
      color: cardColor,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.tune_rounded, color: colorScheme.primary, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Parámetros de Síntesis IA',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Selector de Modelo IA
            Text(
              'Modelo Fundacional de IA:',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: onSurface),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              decoration: BoxDecoration(
                color: colorScheme.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colorScheme.outline.withValues(alpha: 0.2)),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedModel,
                  isExpanded: true,
                  dropdownColor: cardColor,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: onSurface),
                  onChanged: isReadOnly
                      ? null
                      : (val) {
                          if (val != null) setState(() => _selectedModel = val);
                        },
                  items: _availableModels.map((m) {
                    return DropdownMenuItem(value: m, child: Text(m));
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Botón "Generar Borrador IA"
            if (!isReadOnly) ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isGenerating ? null : _generateAiDraft,
                  icon: _isGenerating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.auto_awesome, size: 18),
                  label: Text(_isGenerating ? 'Sintetizando Hallazgos...' : 'Generar Borrador IA'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1976D2),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],

            // Resumen Ejecutivo (TextField grande maxLines: 8)
            Text(
              'Resumen Ejecutivo (Executive Summary):',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: onSurface),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _summaryController,
              maxLines: 8,
              readOnly: isReadOnly,
              decoration: InputDecoration(
                hintText: 'El resumen ejecutivo sintetizado por IA se cargará aquí...',
                filled: true,
                fillColor: colorScheme.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: colorScheme.outline.withValues(alpha: 0.2)),
                ),
                contentPadding: const EdgeInsets.all(14),
              ),
              style: TextStyle(fontSize: 13, height: 1.4, color: onSurface),
            ),
          ],
        ),
      ),
    );
  }

  /// Panel Derecho: Editor con barra de formato, botón Pulir Redacción y Bitácora
  Widget _buildRightPanel(
    BuildContext context,
    ColorScheme colorScheme,
    Color cardColor,
    Color onSurface,
    bool isReadOnly,
  ) {
    return Card(
      color: cardColor,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(Icons.edit_document, color: colorScheme.primary, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Editor del Dictamen Final de Auditoría',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!isReadOnly)
                  OutlinedButton.icon(
                    onPressed: _isPolishing ? null : _polishDraft,
                    icon: _isPolishing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_fix_high_rounded, size: 16),
                    label: Text(_isPolishing ? 'Puliendo...' : 'Pulir Redacción'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF2E7D32),
                      side: const BorderSide(color: Color(0xFF2E7D32)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),

            // Advertencia ISO 27001
            const Row(
              children: [
                Icon(Icons.shield_outlined, color: Color(0xFFD32F2F), size: 16),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Toda edición manual será registrada en el Historial de Auditoría (ISO 27001)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFD32F2F),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Barra de herramientas de formato (Negrita, Cursiva, Títulos, Listas, Tamaño)
            // Barra de herramientas rápida (QuillSimpleToolbar minimalista)
            if (!isReadOnly)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                  border: Border.all(color: colorScheme.outline.withValues(alpha: 0.25)),
                ),
                child: quill.QuillSimpleToolbar(
                  controller: _quillController,
                  config: const quill.QuillSimpleToolbarConfig(
                    showBoldButton: true,
                    showItalicButton: true,
                    showUnderLineButton: true,
                    showHeaderStyle: true,
                    showListBullets: true,
                    showListNumbers: true,
                    showUndo: true,
                    showRedo: true,
                    showClearFormat: true,
                    // Ocultar controles avanzados innecesarios
                    showFontFamily: false,
                    showFontSize: false,
                    showStrikeThrough: false,
                    showInlineCode: false,
                    showColorButton: false,
                    showBackgroundColorButton: false,
                    showListCheck: false,
                    showCodeBlock: false,
                    showQuote: false,
                    showIndent: false,
                    showLink: false,
                    showSearchButton: false,
                    showSubscript: false,
                    showSuperscript: false,
                    showAlignmentButtons: false,
                  ),
                ),
              ),

            // Editor visual WYSIWYG (sin asteriscos ni símbolos Markdown)
            Container(
              height: 420,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colorScheme.surface,
                borderRadius: isReadOnly
                    ? BorderRadius.circular(10)
                    : const BorderRadius.vertical(bottom: Radius.circular(10)),
                border: Border.all(color: colorScheme.outline.withValues(alpha: 0.25)),
              ),
              child: quill.QuillEditor.basic(
                controller: _quillController,
                focusNode: _editorFocusNode,
                scrollController: _editorScrollController,
                config: const quill.QuillEditorConfig(
                  placeholder: 'Cuerpo detallado del dictamen de auditoría...',
                  scrollable: true,
                  autoFocus: false,
                  expands: true,
                  padding: EdgeInsets.zero,
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Botón Ver Historial de Cambios
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton.icon(
                  onPressed: _openChangelogsModal,
                  icon: const Icon(Icons.manage_history_rounded, size: 18),
                  label: Text('Ver Historial de Cambios (${_report?.changelogs.length ?? 0})'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colorScheme.primary,
                    side: BorderSide(color: colorScheme.primary.withValues(alpha: 0.5)),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Acciones y Cierre Legal (Bottom Bar)
  Widget _buildBottomActions(
    BuildContext context,
    ColorScheme colorScheme,
    Color cardColor,
    Color onSurface,
    bool isReadOnly,
  ) {
    if (isReadOnly) {
      // Si está firmado/congelado: Muestra únicamente el botón central para "Descargar PDF Firmado"
      return Center(
        child: ElevatedButton.icon(
          onPressed: _downloadSignedPdf,
          icon: const Icon(Icons.picture_as_pdf_rounded, size: 22),
          label: const Text(
            'Descargar PDF Firmado y Certificado',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF2E7D32),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            elevation: 3,
          ),
        ),
      );
    }

    return Card(
      color: cardColor,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            // Botón "Guardar Borrador" (Ejecuta PATCH)
            ElevatedButton.icon(
              onPressed: _isSaving ? null : _saveDraft,
              icon: _isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.save_as_rounded, size: 18),
              label: Text(_isSaving ? 'Guardando...' : 'Guardar Borrador'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1976D2),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
            const SizedBox(width: 12),

            // Botón "Vista Previa PDF" (Usa el mismo OfficialAuditPdfService)
            OutlinedButton.icon(
              onPressed: (_report == null || _isExportingPdf) ? null : _downloadSignedPdf,
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: const Text('Vista Previa PDF'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF003366),
                side: const BorderSide(color: Color(0xFF003366)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),

            const Spacer(),

            // Botón Verde Destacado: "Firmar Digitalmente y Cerrar Expediente"
            ElevatedButton.icon(
              onPressed: _isSigning ? null : _confirmAndSignReport,
              icon: _isSigning
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.verified_user_rounded, size: 18),
              label: Text(_isSigning ? 'Estampando Firma...' : 'Firmar Digitalmente y Cerrar Expediente'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2E7D32),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                elevation: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}