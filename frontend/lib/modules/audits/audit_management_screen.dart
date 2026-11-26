import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/config/api_config.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/audit_model.dart';
import '../../core/theme/app_theme.dart';
import '../../services/auth_service.dart';
import 'package:provider/provider.dart';
import '../../services/audit_session_provider.dart';
import '../../services/official_audit_pdf_service.dart';

/// Pantalla Gerencial del Módulo 1: Administración de Auditorías
/// Municipalidad Distrital de Nueva Cajamarca (MDNC)
/// Sincronizada en tiempo real con PostgreSQL vía FastAPI (GET /api/v1/audits)
class AuditManagementScreen extends StatefulWidget {
  final List<AuditModel>? initialAudits;
  final bool autoFetch;

  const AuditManagementScreen({
    super.key,
    this.initialAudits,
    this.autoFetch = true,
  });

  @override
  State<AuditManagementScreen> createState() => _AuditManagementScreenState();
}

class _AuditManagementScreenState extends State<AuditManagementScreen> {
  // Estados para consumo de backend / endpoint PostgreSQL
  bool _isLoading = true;
  String? _errorMessage;
  String _searchQuery = '';
  String _selectedStatusFilter = 'TODOS';

  // Controladores de búsqueda y scroll horizontal
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _tableHorizontalScrollController = ScrollController();

  // Lista en memoria alimentada desde GET /api/v1/audits (sin datos quemados)
  List<AuditModel> _audits = [];

  @override
  void initState() {
    super.initState();
    if (widget.initialAudits != null) {
      _audits = List.from(widget.initialAudits!);
      _isLoading = false;
      if (_audits.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            final session = Provider.of<AuditSessionProvider?>(context, listen: false);
            if (session != null && !session.hasActiveAudit) {
              session.setActiveAudit(_audits.first);
            }
          }
        });
      }
    } else if (widget.autoFetch) {
      _fetchAudits();
    } else {
      _isLoading = false;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _tableHorizontalScrollController.dispose();
    super.dispose();
  }

  /// Consulta el endpoint protegido GET /api/v1/audits
  /// enviando el token JWT en el encabezado `Authorization: Bearer <token>`.
  Future<void> _fetchAudits() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? await AuthService.getToken();

      if (token == null || token.isEmpty) {
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _errorMessage = 'Sesión expirada. Por favor inicie sesión nuevamente.';
        });
        return;
      }

      final response = await http.get(
        Uri.parse('${ApiConfig.apiV1}/audits'),
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final List<dynamic> jsonList = json.decode(utf8.decode(response.bodyBytes));
        final audits = jsonList.map((item) => AuditModel.fromJson(item as Map<String, dynamic>)).toList();

        setState(() {
          _audits = audits;
          _isLoading = false;
        });

        final session = Provider.of<AuditSessionProvider?>(context, listen: false);
        if (session != null && !session.hasActiveAudit && audits.isNotEmpty) {
          session.setActiveAudit(audits.first);
        }
      } else if (response.statusCode == 401) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Sesión expirada. Por favor inicie sesión nuevamente.';
        });
      } else {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Error del servidor (${response.statusCode}): ${response.reasonPhrase}';
        });
      }
    } catch (e) {
      // ignore: avoid_print
      print('Error al consultar /api/v1/audits: $e');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'No se pudo conectar con el servidor (${ApiConfig.baseUrl}): $e';
      });
    }
  }

  // --- FILTRADO DE DATOS ---
  List<AuditModel> get _filteredAudits {
    return _audits.where((audit) {
      final matchesSearch = _searchQuery.isEmpty ||
          audit.auditCode.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          audit.targetArea.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          audit.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          audit.leaderName.toLowerCase().contains(_searchQuery.toLowerCase());

      final statusNorm = audit.auditStatus.toUpperCase().replaceAll(' ', '_');
      final filterNorm = _selectedStatusFilter.toUpperCase().replaceAll(' ', '_');
      final matchesStatus = _selectedStatusFilter == 'TODOS' ||
          statusNorm == filterNorm ||
          (filterNorm == 'EN_PROCESO' && (statusNorm == 'EXECUTION' || statusNorm == 'IN_PROGRESS'));

      return matchesSearch && matchesStatus;
    }).toList();
  }

  // --- CÁLCULO DE KPIS GERENCIALES ---
  int get _totalAudits => _audits.length;

  int get _totalCriticalRisks {
    return _audits.fold(0, (sum, item) => sum + item.criticalRisksCount);
  }

  double get _averageProgress {
    if (_audits.isEmpty) return 0.0;
    final totalProgress = _audits.fold(0.0, (sum, item) => sum + item.progress);
    return totalProgress / _audits.length;
  }

  // --- MODAL: NUEVO EXPEDIENTE DE AUDITORÍA ---
  void _showNewExpedienteDialog(BuildContext context) {
    final formKey = GlobalKey<FormState>();
    final objectiveController = TextEditingController();
    final scopeController = TextEditingController();
    final areaController = TextEditingController(text: 'Subgerencia de Recursos Humanos');
    final leaderController = TextEditingController(text: 'CPCC. Roberto Silva Paredes');

    const normativas = [
      'Directiva N° 006-2019-CG/PROD (Auditoría de Cumplimiento - CGR)',
      'Ley N° 27785 (LOCGS y Contraloría General de la República)',
      'D. Leg. N° 1057 (Contratación Administrativa de Servicios - CAS)',
      'D. Leg. N° 276 (Bases de la Carrera Administrativa y Remuneraciones)',
      'Ley N° 30057 (Ley del Servicio Civil - SERVIR)',
      'ISO 37001 - Sistema de Gestión Antisoborno',
    ];

    String selectedNormativa = normativas.first;
    String selectedStatus = 'BORRADOR';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        final isDark = theme.brightness == Brightness.dark;

        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: theme.colorScheme.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
                  width: 1,
                ),
              ),
              titlePadding: const EdgeInsets.fromLTRB(28, 24, 28, 12),
              contentPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
              actionsPadding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: isDark ? 0.25 : 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.folder_shared,
                      color: theme.colorScheme.primary,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Nuevo Expediente de Auditoría',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Municipalidad Distrital de Nueva Cajamarca - Plan Anual 2026',
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.of(dialogContext).pop(),
                  ),
                ],
              ),
              content: SizedBox(
                width: 650,
                child: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(height: 12),

                        // Fila de Código preliminar y Año Fiscal
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: TextFormField(
                                initialValue: 'AUD-2026-${(_audits.length + 1).toString().padLeft(3, '0')}',
                                readOnly: true,
                                decoration: const InputDecoration(
                                  labelText: 'Código del Expediente (Automático)',
                                  prefixIcon: Icon(Icons.tag),
                                ),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 2,
                              child: DropdownButtonFormField<String>(
                                initialValue: selectedStatus,
                                decoration: const InputDecoration(
                                  labelText: 'Estado Inicial',
                                  prefixIcon: Icon(Icons.flag_outlined),
                                ),
                                items: const [
                                  DropdownMenuItem(value: 'BORRADOR', child: Text('Borrador (Gris)')),
                                  DropdownMenuItem(value: 'EN_PROCESO', child: Text('En Proceso (Azul)')),
                                ],
                                onChanged: (val) {
                                  if (val != null) {
                                    setDialogState(() => selectedStatus = val);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        // Área y Auditor Responsable
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: areaController,
                                decoration: const InputDecoration(
                                  labelText: 'Área Objetivo *',
                                  hintText: 'Ej. Subgerencia de Personal',
                                  prefixIcon: Icon(Icons.account_tree_outlined),
                                ),
                                validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: TextFormField(
                                controller: leaderController,
                                decoration: const InputDecoration(
                                  labelText: 'Auditor Líder Asignado *',
                                  hintText: 'Ej. CPCC. Roberto Silva',
                                  prefixIcon: Icon(Icons.person_pin_outlined),
                                ),
                                validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        // Objetivo de Auditoría (Requerido según prompt)
                        TextFormField(
                          controller: objectiveController,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Objetivo de Auditoría *',
                            hintText: 'Detalle el propósito y fin del examen de auditoría...',
                            alignLabelWithHint: true,
                            prefixIcon: Padding(
                              padding: EdgeInsets.only(bottom: 40),
                              child: Icon(Icons.track_changes),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Por favor ingrese el Objetivo de Auditoría';
                            }
                            if (value.trim().length < 8) {
                              return 'El objetivo debe ser descriptivo (mínimo 8 caracteres)';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 18),

                        // Alcance (Requerido según prompt)
                        TextFormField(
                          controller: scopeController,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Alcance de Auditoría *',
                            hintText: 'Período, dependencias, cuentas o universo de personal comprendido...',
                            alignLabelWithHint: true,
                            prefixIcon: Padding(
                              padding: EdgeInsets.only(bottom: 24),
                              child: Icon(Icons.fullscreen),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Por favor especifique el Alcance';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 18),

                        // Normativa (Dropdown requerido según prompt)
                        DropdownButtonFormField<String>(
                          initialValue: selectedNormativa,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Normativa Aplicable (Base Legal) *',
                            prefixIcon: Icon(Icons.gavel),
                          ),
                          items: normativas.map((norma) {
                            return DropdownMenuItem<String>(
                              value: norma,
                              child: Text(
                                norma,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 15),
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setDialogState(() => selectedNormativa = val);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancelar', style: TextStyle(fontSize: 16)),
                ),
                ElevatedButton.icon(
                  icon: const Icon(Icons.save_outlined, size: 20),
                  label: const Text('Crear Expediente', style: TextStyle(fontSize: 16)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.colorScheme.primary,
                    foregroundColor: isDark ? const Color(0xFF1B3600) : Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  ),
                  onPressed: () async {
                    if (formKey.currentState?.validate() ?? false) {
                      final generatedCode = 'AUD-2026-${(_audits.length + 1).toString().padLeft(3, '0')}';
                      final title = objectiveController.text.trim();
                      final area = areaController.text.trim();
                      final fiscalYear = 2026;

                      try {
                        final prefs = await SharedPreferences.getInstance();
                        final token = prefs.getString('jwt_token') ?? await AuthService.getToken();
                        final headers = <String, String>{
                          'Content-Type': 'application/json',
                          'Accept': 'application/json',
                          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
                        };

                        final body = json.encode({
                          'audit_code': generatedCode,
                          'title': title,
                          'entity_name': 'Municipalidad Distrital de Nueva Cajamarca',
                          'target_area': area,
                          'fiscal_year': fiscalYear,
                          'audit_status': selectedStatus,
                        });

                        final res = await http.post(
                          Uri.parse('${ApiConfig.apiV1}/audits'),
                          headers: headers,
                          body: body,
                        );

                        if (!context.mounted) return;

                        if (res.statusCode == 201 || res.statusCode == 200) {
                          try {
                            final createdData = json.decode(utf8.decode(res.bodyBytes));
                            if (createdData is Map<String, dynamic>) {
                              final newAudit = AuditModel.fromJson(createdData);
                              final session = Provider.of<AuditSessionProvider?>(context, listen: false);
                              session?.setActiveAudit(newAudit);
                            }
                          } catch (_) {
                            final session = Provider.of<AuditSessionProvider?>(context, listen: false);
                            session?.setActiveAuditId(generatedCode, auditCode: generatedCode);
                          }

                          Navigator.of(dialogContext).pop();

                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Row(
                                children: [
                                  const Icon(Icons.check_circle, color: Colors.white),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      'Expediente $generatedCode creado exitosamente y registrado en PostgreSQL.',
                                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                              backgroundColor: const Color(0xFF2E7D32),
                              behavior: SnackBarBehavior.floating,
                              duration: const Duration(seconds: 4),
                            ),
                          );

                          _fetchAudits();
                        } else {
                          String errorMsg = 'Error al registrar en PostgreSQL (${res.statusCode})';
                          try {
                            final errJson = json.decode(utf8.decode(res.bodyBytes));
                            if (errJson is Map && errJson.containsKey('detail')) {
                              errorMsg = errJson['detail'].toString();
                            }
                          } catch (_) {}

                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(errorMsg),
                              backgroundColor: Colors.redAccent,
                            ),
                          );
                        }
                      } catch (e) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Error de conexión: $e'),
                            backgroundColor: Colors.redAccent,
                          ),
                        );
                      }
                    }
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  // --- MODAL: DETALLES DE AUDITORÍA (ACCIÓN VER) ---
  void _showAuditDetailDialog(AuditModel audit) {
    final session = Provider.of<AuditSessionProvider?>(context, listen: false);
    session?.setActiveAudit(audit);
    showDialog(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);

        return AlertDialog(
          backgroundColor: theme.colorScheme.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              _buildStatusChip(audit.auditStatus),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  audit.auditCode,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
          content: SizedBox(
            width: 550,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  audit.title,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                _buildDetailRow('Área Auditada:', audit.targetArea, Icons.domain),
                _buildDetailRow('Auditor Líder:', audit.leaderName, Icons.person),
                _buildDetailRow('Normativa:', audit.regulation, Icons.gavel),
                _buildDetailRow('Año Fiscal:', '${audit.fiscalYear}', Icons.calendar_today),
                _buildDetailRow('Avance General:', '${(audit.progress * 100).toInt()}%', Icons.show_chart),
                const Divider(height: 24),
                const Text(
                  'Objetivo:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(audit.objective.isNotEmpty ? audit.objective : 'Sin objetivo especificado'),
                const SizedBox(height: 12),
                const Text(
                  'Alcance:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(audit.scope.isNotEmpty ? audit.scope : 'Sin alcance especificado'),
              ],
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cerrar'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDetailRow(String label, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Colors.grey),
          const SizedBox(width: 8),
          Text('$label ', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 14))),
        ],
      ),
    );
  }

  // --- MODAL: HISTORIAL DE ACTIVIDAD ---
  void _showAuditHistoryDialog(AuditModel audit) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.history, color: Colors.blueAccent),
              const SizedBox(width: 10),
              Text('Historial - ${audit.auditCode}'),
            ],
          ),
          content: SizedBox(
            width: 450,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.add_circle_outline, color: Colors.green),
                  title: const Text('Expediente Creado'),
                  subtitle: Text('Fecha: ${audit.createdAt.day}/${audit.createdAt.month}/${audit.createdAt.year} - Asignado a ${audit.leaderName}'),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.edit_note, color: Colors.amber),
                  title: const Text('Actualización de Estado'),
                  subtitle: Text('Estado actual: ${audit.auditStatus} - Avance ${(audit.progress * 100).toInt()}%'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cerrar'),
            ),
          ],
        );
      },
    );
  }

  /// Genera y descarga el Dictamen Oficial PDF sincronizado con el Módulo 10
  /// para el expediente especificado por su identificador único o código.
  Future<void> _descargarDossierPDF(String auditId) async {
    final audit = _audits.firstWhere(
      (a) => a.id == auditId || a.auditCode == auditId,
      orElse: () => _filteredAudits.firstWhere(
        (a) => a.id == auditId || a.auditCode == auditId,
        orElse: () => _audits.isNotEmpty
            ? _audits.first
            : AuditModel(
                id: auditId,
                auditCode: auditId,
                title: 'Expediente de Auditoría de Sistemas',
                entityName: 'Municipalidad Distrital de Nueva Cajamarca',
                targetArea: 'Recursos Humanos',
                fiscalYear: DateTime.now().year,
                leaderName: 'Auditor OCI / Contraloría',
                auditStatus: 'En Proceso',
                progress: 0.65,
                criticalRisksCount: 2,
                objective:
                    'Evaluación de la integridad y control interno de sistemas en el área de Recursos Humanos.',
                scope:
                    'Comprende sistemas de planillas, legajos digitales y registros biométricos del periodo.',
                regulation: 'Directiva General de Control Gubernamental (CGR) / ISO 31000',
                createdAt: DateTime.now(),
              ),
      ),
    );

    if (!mounted) return;

    await OfficialAuditPdfService.generateAndDownload(
      context,
      auditId: audit.id,
      auditCode: audit.auditCode,
    );
  }


  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // --- ENCABEZADO GERENCIAL DE LA VISTA ---
            _buildCorporateHeader(theme, isDark),
            const SizedBox(height: 24),

            // --- SECCIÓN 1: KPIS GERENCIALES (CARDS) ---
            _buildKpisSection(theme, isDark),
            const SizedBox(height: 24),

            // --- SECCIÓN 2: BARRA DE FILTROS Y ACCIONES ---
            _buildFilterBar(theme, isDark),
            const SizedBox(height: 20),

            // --- SECCIÓN 3: TABLA AVANZADA DE AUDITORÍAS ---
            _buildDataTableCard(theme, isDark),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // COMPONENTES DE LA VISTA
  // ==========================================

  /// Encabezado Corporativo Institucional
  Widget _buildCorporateHeader(ThemeData theme, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(alpha: isDark ? 0.25 : 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'MÓDULO 1',
                        style: TextStyle(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Sistema de Control Interno RRHH',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Administración de Auditorías',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Municipalidad Distrital de Nueva Cajamarca • Gestión y supervisión de expedientes fiscal 2026',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                ),
              ],
            ),
          ),
          // Botón de sincronización con PostgreSQL
          Row(
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.sync, size: 18),
                label: const Text('Sincronizar BD'),
                onPressed: _fetchAudits,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// KPIs Gerenciales: Total Auditorías, Riesgos Críticos Detectados y Tasa de Avance Promedio
  Widget _buildKpisSection(ThemeData theme, bool isDark) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isSmall = constraints.maxWidth < 900;
        final kpiCards = [
          _buildKpiCard(
            title: 'Total Auditorías',
            value: '$_totalAudits',
            subtitle: 'Expedientes activos en ejercicio 2026',
            icon: Icons.folder_shared_outlined,
            accentColor: const Color(0xFF1976D2), // Azul institucional
            isDark: isDark,
          ),
          _buildKpiCard(
            title: 'Riesgos Críticos Detectados',
            value: '$_totalCriticalRisks',
            subtitle: 'Alertas normativas y hallazgos mayores',
            icon: Icons.warning_amber_rounded,
            accentColor: const Color(0xFFD32F2F), // Rojo de alerta
            isDark: isDark,
          ),
          _buildKpiCard(
            title: 'Tasa de Avance Promedio',
            value: '${(_averageProgress * 100).toStringAsFixed(1)}%',
            subtitle: 'Cumplimiento de metas de auditoría',
            icon: Icons.trending_up,
            accentColor: theme.colorScheme.primary, // Verde institucional
            isDark: isDark,
            progressValue: _averageProgress,
          ),
        ];

        if (isSmall) {
          return Column(
            children: kpiCards
                .map((card) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: card,
                    ))
                .toList(),
          );
        }

        return Row(
          children: [
            Expanded(child: kpiCards[0]),
            const SizedBox(width: 16),
            Expanded(child: kpiCards[1]),
            const SizedBox(width: 16),
            Expanded(child: kpiCards[2]),
          ],
        );
      },
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required bool isDark,
    double? progressValue,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: isDark ? 0.25 : 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: accentColor, size: 22),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
            ),
          ),
          if (progressValue != null) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progressValue,
                minHeight: 6,
                backgroundColor: isDark ? const Color(0xFF333333) : const Color(0xFFEEEEEE),
                valueColor: AlwaysStoppedAnimation<Color>(accentColor),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Barra de Filtros: Buscador (código/área), DropdownButton (Estado) y Botón "Nuevo Expediente"
  Widget _buildFilterBar(ThemeData theme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
          width: 1,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 900;

          final searchField = SizedBox(
            width: isNarrow ? double.infinity : 280,
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Buscar por código o área...',
                prefixIcon: const Icon(Icons.search, size: 22),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                filled: true,
                fillColor: isDark ? const Color(0xFF252525) : const Color(0xFFF9F9F9),
              ),
              onChanged: (val) {
                setState(() => _searchQuery = val);
              },
            ),
          );

          final statusDropdown = Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF252525) : const Color(0xFFF9F9F9),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark ? AppTheme.darkOutline : const Color(0xFFBDBDBD),
              ),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _selectedStatusFilter,
                icon: const Icon(Icons.filter_list, size: 20),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface,
                ),
                dropdownColor: theme.colorScheme.surface,
                items: const [
                  DropdownMenuItem(value: 'TODOS', child: Text('Estado: Todos')),
                  DropdownMenuItem(value: 'EN_PROCESO', child: Text('Estado: En Proceso (Azul)')),
                  DropdownMenuItem(value: 'BORRADOR', child: Text('Estado: Borrador (Gris)')),
                  DropdownMenuItem(value: 'FINALIZADO', child: Text('Estado: Finalizado')),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedStatusFilter = val);
                  }
                },
              ),
            ),
          );

          final newAuditButton = ElevatedButton.icon(
            icon: const Icon(Icons.add_circle, size: 20),
            label: const Text(
              'Nuevo Expediente',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: theme.colorScheme.primary,
              foregroundColor: isDark ? const Color(0xFF1B3600) : Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
              elevation: 2,
            ),
            onPressed: () => _showNewExpedienteDialog(context),
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                searchField,
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    statusDropdown,
                    newAuditButton,
                  ],
                ),
              ],
            );
          }

          return Row(
            children: [
              searchField,
              const SizedBox(width: 16),
              statusDropdown,
              const Spacer(),
              newAuditButton,
            ],
          );
        },
      ),
    );
  }

  /// Tabla Avanzada (DataTable): Código, Área, Año Fiscal, Auditor Líder, Estado, Progreso (%), Acciones
  Widget _buildDataTableCard(ThemeData theme, bool isDark) {
    if (_isLoading) {
      return Container(
        height: 300,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              'Consultando tabla audits en PostgreSQL...',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
              ),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Container(
        height: 280,
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Colors.redAccent.withValues(alpha: 0.5),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.cloud_off, size: 48, color: Colors.redAccent),
            const SizedBox(height: 14),
            const Text(
              'No se pudo sincronizar con PostgreSQL',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Reintentar Conexión'),
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.colorScheme.primary,
                foregroundColor: isDark ? const Color(0xFF1B3600) : Colors.white,
              ),
              onPressed: _fetchAudits,
            ),
          ],
        ),
      );
    }

    final filtered = _filteredAudits;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Cabecera de la tabla
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Icon(Icons.table_chart_outlined, size: 22),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Expedientes Registrados (${filtered.length})',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    'Datos sincronizados con esquema relacional',
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Contenido: Si está vacío muestra estado vacío institucional
          if (filtered.isEmpty)
            _buildEmptyState(theme, isDark)
          else
            // ARQUITECTURA ANTI-OVERFLOW OBLIGATORIA
            Row(
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return Scrollbar(
                        controller: _tableHorizontalScrollController,
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          controller: _tableHorizontalScrollController,
                          scrollDirection: Axis.horizontal,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minWidth: constraints.maxWidth),
                            child: DataTable(
                              horizontalMargin: 20,
                              columnSpacing: 24,
                              headingRowHeight: 52,
                              dataRowMinHeight: 64,
                              dataRowMaxHeight: 68,
                              headingRowColor: WidgetStateProperty.all(
                                isDark ? const Color(0xFF262626) : const Color(0xFFF7F7F7),
                              ),
                              headingTextStyle: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.onSurface,
                              ),
                              columns: const [
                                DataColumn(label: Text('Código')),
                                DataColumn(label: Text('Área')),
                                DataColumn(label: Text('Estado')),
                                DataColumn(label: Text('Año')),
                                DataColumn(label: Text('Auditor Líder')),
                                DataColumn(label: Text('Progreso (%)')),
                                DataColumn(label: Text('Acciones')),
                              ],
                              rows: filtered.map((audit) {
                                final session = Provider.of<AuditSessionProvider?>(context);
                                final isSelected = session != null &&
                                    (session.activeAuditId == audit.id || session.activeAuditCode == audit.auditCode);

                                return DataRow(
                                  selected: isSelected,
                                  onSelectChanged: (selected) {
                                    final sessionProv = Provider.of<AuditSessionProvider?>(context, listen: false);
                                    sessionProv?.setActiveAudit(audit);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Row(
                                          children: [
                                            const Icon(Icons.check_circle, color: Colors.white, size: 20),
                                            const SizedBox(width: 8),
                                            Text('Expediente activo seleccionado: ${audit.auditCode}'),
                                          ],
                                        ),
                                        backgroundColor: const Color(0xFF1976D2),
                                        duration: const Duration(seconds: 2),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  },
                                  cells: [
                                    // Código
                                    DataCell(
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.insert_drive_file_outlined, size: 18, color: Colors.grey),
                                          const SizedBox(width: 8),
                                          Text(
                                            audit.auditCode,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                              fontFamily: 'monospace',
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    // Área / Título (Con restricción de ancho para prevenir deformación horizontal)
                                    DataCell(
                                      SizedBox(
                                        width: 250,
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              audit.targetArea,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              audit.title,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    // Estado con Chips de colores (Azul=En Proceso, Gris=Borrador)
                                    DataCell(_buildStatusChip(audit.auditStatus)),
                                    // Año
                                    DataCell(
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: isDark ? const Color(0xFF2C2C2C) : const Color(0xFFECEFF1),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          '${audit.fiscalYear}',
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ),
                                    // Auditor Líder
                                    DataCell(
                                      SizedBox(
                                        width: 140,
                                        child: Text(
                                          audit.leaderName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 14),
                                        ),
                                      ),
                                    ),
                                    // Progreso (%)
                                    DataCell(
                                      SizedBox(
                                        width: 160,
                                        child: Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                Text(
                                                  '${(audit.progress * 100).toInt()}%',
                                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                                ),
                                                Flexible(
                                                  child: Text(
                                                    audit.progress >= 1.0 ? 'Concluido' : 'En avance',
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            ClipRRect(
                                              borderRadius: BorderRadius.circular(4),
                                              child: LinearProgressIndicator(
                                                value: audit.progress,
                                                minHeight: 6,
                                                backgroundColor: isDark ? const Color(0xFF3A3A3A) : const Color(0xFFEEEEEE),
                                                valueColor: AlwaysStoppedAnimation<Color>(
                                                  audit.progress >= 0.8
                                                      ? Colors.green
                                                      : (audit.progress >= 0.4 ? Colors.blue : Colors.orange),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    // Acciones (Iconos: Ver, Descargar PDF, Historial)
                                    DataCell(
                                      Builder(
                                        builder: (context) {
                                          final normalizedStatus =
                                              audit.auditStatus.toUpperCase().replaceAll(' ', '_');
                                          final isDraft = normalizedStatus == 'BORRADOR' ||
                                              normalizedStatus == 'DRAFT' ||
                                              normalizedStatus.contains('BORRADOR');
                                          final isPdfEnabled = !isDraft &&
                                              (normalizedStatus.contains('PROCES') ||
                                                  normalizedStatus == 'EXECUTION' ||
                                                  normalizedStatus == 'IN_PROGRESS' ||
                                                  normalizedStatus.contains('FINAL') ||
                                                  normalizedStatus == 'COMPLETED');

                                          return Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              IconButton(
                                                icon: const Icon(Icons.visibility_outlined, size: 20),
                                                tooltip: 'Ver detalle del expediente',
                                                color: Colors.blueAccent,
                                                onPressed: () {
                                                  final sessionProv = Provider.of<AuditSessionProvider?>(context, listen: false);
                                                  sessionProv?.setActiveAudit(audit);
                                                  _showAuditDetailDialog(audit);
                                                },
                                              ),
                                              IconButton(
                                                icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
                                                tooltip: isPdfEnabled
                                                    ? 'Descargar Dossier de Auditoría PDF'
                                                    : 'Dossier no disponible para expedientes en Borrador',
                                                color: isPdfEnabled
                                                    ? Colors.redAccent
                                                    : (isDark ? Colors.grey.shade600 : Colors.grey.shade400),
                                                onPressed: isPdfEnabled
                                                    ? () => _descargarDossierPDF(audit.id)
                                                    : null,
                                              ),
                                              IconButton(
                                                icon: const Icon(Icons.history_outlined, size: 20),
                                                tooltip: 'Historial de modificaciones',
                                                color: theme.colorScheme.onSurface,
                                                onPressed: () => _showAuditHistoryDialog(audit),
                                              ),
                                            ],
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// Chip de Estado con colores normados:
  /// Azul = En Proceso, Gris = Borrador, Verde = Finalizado
  Widget _buildStatusChip(String status) {
    final normalized = status.toUpperCase().replaceAll(' ', '_');

    Color bgColor;
    Color textColor;
    Color borderColor;
    String label;

    if (normalized == 'EN_PROCESO' ||
        normalized == 'IN_PROGRESS' ||
        normalized == 'EXECUTION' ||
        normalized.contains('PROCES')) {
      bgColor = const Color(0xFFE3F2FD); // Azul claro institucional
      textColor = const Color(0xFF0D47A1); // Azul oscuro
      borderColor = const Color(0xFF90CAF9);
      label = 'En Proceso';
    } else if (normalized == 'BORRADOR' ||
        normalized == 'DRAFT' ||
        normalized.contains('BORRADOR')) {
      bgColor = const Color(0xFFEEEEEE); // Gris claro institucional
      textColor = const Color(0xFF424242); // Gris oscuro
      borderColor = const Color(0xFFBDBDBD);
      label = 'Borrador';
    } else if (normalized == 'FINALIZADO' ||
        normalized == 'COMPLETED' ||
        normalized.contains('FINAL')) {
      bgColor = const Color(0xFFE8F5E9); // Verde claro institucional
      textColor = const Color(0xFF1B5E20); // Verde oscuro
      borderColor = const Color(0xFFA5D6A7);
      label = 'Finalizado';
    } else {
      bgColor = const Color(0xFFFFF3E0); // Ámbar por defecto
      textColor = const Color(0xFFE65100);
      borderColor = const Color(0xFFFFCC80);
      label = status;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: textColor,
          fontWeight: FontWeight.bold,
          fontSize: 13,
        ),
      ),
    );
  }

  /// Widget de Estado Vacío
  Widget _buildEmptyState(ThemeData theme, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF282828) : const Color(0xFFF0F0F0),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.folder_open_outlined,
              size: 48,
              color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            _searchQuery.isNotEmpty
                ? 'No se encontraron resultados para "$_searchQuery"'
                : 'No hay expedientes de auditoría registrados',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            _searchQuery.isNotEmpty
                ? 'Pruebe buscando con otro término o borre el filtro de búsqueda.'
                : 'La tabla audits no contiene expedientes para los filtros seleccionados.',
            style: TextStyle(
              fontSize: 14,
              color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Crear Primer Expediente'),
            onPressed: () => _showNewExpedienteDialog(context),
          ),
        ],
      ),
    );
  }
}
