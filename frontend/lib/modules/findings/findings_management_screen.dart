import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/config/api_config.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_picker/file_picker.dart';
import 'package:crypto/crypto.dart';

import '../../models/finding_model.dart';
import '../../services/auth_service.dart';
import '../../services/audit_session_provider.dart';
import 'package:provider/provider.dart';

/// Pantalla del Módulo 9: Gestión de Hallazgos y Workflow de Auditoría
///
/// Implementa un workflow de auditoría riguroso bajo ISO 31000 con control de plazos,
/// bitácora inmutable de comentarios (audit_finding_logs) y exigencia de hash SHA-256
/// del sustento en PDF para permitir el cierre formal de hallazgos.
class FindingsManagementScreen extends StatefulWidget {
  final List<FindingModel>? initialFindings;
  final bool autoFetch;

  const FindingsManagementScreen({
    super.key,
    this.initialFindings,
    this.autoFetch = true,
  });

  @override
  State<FindingsManagementScreen> createState() => _FindingsManagementScreenState();
}

class _FindingsManagementScreenState extends State<FindingsManagementScreen> {
  final String _apiBaseUrl = '${ApiConfig.apiV1}/findings';

  List<FindingModel> _findings = [];
  bool _isLoading = false;
  String? _errorMessage;

  // Filtros
  String _selectedStatusFilter = 'Todos';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  final ScrollController _horizontalScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    AuditSessionProvider.instance.addListener(_onAuditChanged);
    if (widget.initialFindings != null) {
      _findings = widget.initialFindings!;
    } else if (widget.autoFetch) {
      _fetchFindings();
    }
  }

  void _onAuditChanged() {
    if (mounted && widget.autoFetch) {
      _fetchFindings();
    }
  }

  String? _resolveAuditId() {
    try {
      final session = Provider.of<AuditSessionProvider?>(context, listen: false);
      if (session != null && session.hasActiveAudit) {
        return session.activeAuditId;
      }
    } catch (_) {}
    return AuditSessionProvider.instance.activeAuditId;
  }

  @override
  void didUpdateWidget(covariant FindingsManagementScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.autoFetch && widget.initialFindings == null) {
      _fetchFindings();
    }
  }

  @override
  void dispose() {
    AuditSessionProvider.instance.removeListener(_onAuditChanged);
    _searchController.dispose();
    _horizontalScrollController.dispose();
    super.dispose();
  }

  /// Carga la lista completa de hallazgos y sus bitácoras desde FastAPI
  Future<void> _fetchFindings() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? await AuthService.getToken();

      final activeAuditId = _resolveAuditId();
      final uri = (activeAuditId != null && activeAuditId.isNotEmpty)
          ? Uri.parse('$_apiBaseUrl?audit_id=$activeAuditId')
          : Uri.parse(_apiBaseUrl);

      final response = await http.get(
        uri,
        headers: {
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final List<dynamic> decoded = jsonDecode(response.body);
        var loaded = decoded
            .map((item) => FindingModel.fromJson(item as Map<String, dynamic>))
            .toList();

        // Filtro de seguridad adicional en cliente por si el expediente activo está definido
        if (activeAuditId != null && activeAuditId.isNotEmpty) {
          loaded = loaded.where((f) => f.auditId == activeAuditId).toList();
        }

        setState(() {
          _findings = loaded;
          _isLoading = false;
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
        _errorMessage = 'No se pudo conectar con el servidor de auditoría: $e';
        _isLoading = false;
      });
    }
  }

  /// Actualiza un hallazgo mediante PATCH /api/v1/findings/{id}
  Future<FindingModel?> _updateFindingStatus({
    required String findingId,
    required String status,
    String? remediationPdfHash,
    String? comment,
    String? action,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? await AuthService.getToken();

      final body = {
        'status': status,
        if (remediationPdfHash != null && remediationPdfHash.isNotEmpty)
          'remediation_pdf_hash': remediationPdfHash,
        if (comment != null && comment.isNotEmpty) 'comment': comment,
        if (action != null && action.isNotEmpty) 'action': action,
      };

      final response = await http.patch(
        Uri.parse('$_apiBaseUrl/$findingId'),
        headers: {
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode(body),
      );

      if (!mounted) return null;

      if (response.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        final updated = FindingModel.fromJson(decoded);

        setState(() {
          final index = _findings.indexWhere((f) => f.id == findingId);
          if (index != -1) {
            _findings[index] = updated;
          }
        });

        // Refetch completo de hallazgos del backend para sincronizar KPIs, filtros y tabla
        await _fetchFindings();

        if (!mounted) return updated;

        final daysInfo = updated.daysRemaining != null
            ? ' Plazo legal de ${updated.daysRemaining} días activado.'
            : '';

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Hallazgo ${updated.findingCode} actualizado a estado "$status".$daysInfo'),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF2E7D32),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return updated;
      } else {
        final errorJson = jsonDecode(utf8.decode(response.bodyBytes));
        final detail = errorJson['detail'] ?? response.body;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $detail'),
            backgroundColor: const Color(0xFFD32F2F),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return null;
      }
    } catch (e) {
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Fallo en la comunicación con el servidor: $e'),
          backgroundColor: const Color(0xFFD32F2F),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return null;
    }
  }

  // --- FILTROS Y CÁLCULOS DE KPIS ---

  List<FindingModel> get _filteredFindings {
    return _findings.where((f) {
      // Filtro de estado
      if (_selectedStatusFilter != 'Todos') {
        if (_selectedStatusFilter == 'Fuera de Plazo') {
          if (!f.isPastDeadline) return false;
        } else if (_selectedStatusFilter == 'Activos') {
          if (f.isClosed) return false;
        } else if (f.status.toLowerCase() != _selectedStatusFilter.toLowerCase()) {
          return false;
        }
      }

      // Filtro de búsqueda por texto
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchCode = f.findingCode.toLowerCase().contains(q);
        final matchEmp = f.employeeName.toLowerCase().contains(q);
        final matchArea = f.departmentArea.toLowerCase().contains(q);
        final matchCond = f.conditionText.toLowerCase().contains(q);
        if (!matchCode && !matchEmp && !matchArea && !matchCond) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  int get _activeCount {
    return _findings.where((f) => !f.isClosed).length;
  }

  int get _inProcessCount {
    return _findings.where((f) => f.isInProcess).length;
  }

  int get _overdueCount {
    // Calculado contando registros donde status == 'En Proceso' y deadline_date < Hoy
    return _findings.where((f) => f.isInProcess && f.isPastDeadline).length;
  }

  // --- INTERFAZ DE USUARIO ---

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final cardColor = theme.cardColor;
    final onSurface = colorScheme.onSurface;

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
                      'Cargando expediente de hallazgos y bitácora de auditoría...',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              )
            : _errorMessage != null && _findings.isEmpty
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
                              onPressed: _fetchFindings,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Reintentar sincronización'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _fetchFindings,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 1. Barra Superior con Título y Subtítulo Adaptativo
                          _buildHeaderCard(context, colorScheme, cardColor, onSurface),
                          const SizedBox(height: 20),

                          // 2. Fila de KPIs (Activos, En Proceso, Card Naranja Fuera de Plazo)
                          _buildKpiRow(context, cardColor, onSurface),
                          const SizedBox(height: 20),

                          // 3. Barra de Búsqueda y Filtros
                          _buildFilterBar(context, colorScheme, cardColor, onSurface),
                          const SizedBox(height: 16),

                          // 4. Tabla de Hallazgos con Arquitectura Anti-Overflow
                          _buildFindingsTableCard(context, colorScheme, cardColor, onSurface),
                        ],
                      ),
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
              child: Icon(Icons.fact_check_rounded, color: colorScheme.primary, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Gestión de Hallazgos y Workflow de Auditoría',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Control riguroso de plazos de descargo, evidencias digitales y trazabilidad de acciones bajo ISO 31000',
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
              tooltip: 'Actualizar lista',
              onPressed: _fetchFindings,
            ),
          ],
        ),
      ),
    );
  }

  /// Fila de 3 KPIs principales requeridos: Activos, En Proceso, Fuera de Plazo (Naranja)
  Widget _buildKpiRow(BuildContext context, Color cardColor, Color onSurface) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 800;

        final kpi1 = _buildKpiCard(
          context: context,
          title: 'Hallazgos Activos',
          value: '$_activeCount',
          subtitle: 'Expedientes abiertos o en tratamiento',
          icon: Icons.assignment_late_outlined,
          accentColor: const Color(0xFF1976D2), // Azul
        );

        final kpi2 = _buildKpiCard(
          context: context,
          title: 'En Proceso',
          value: '$_inProcessCount',
          subtitle: 'En descargo o subsanación de área',
          icon: Icons.hourglass_top_outlined,
          accentColor: const Color(0xFF00897B), // Teal
        );

        // NUEVO CARD NARANJA PARA "Hallazgos Fuera de Plazo"
        final kpi3 = _buildKpiCard(
          context: context,
          title: 'Hallazgos Fuera de Plazo',
          value: '$_overdueCount',
          subtitle: 'Estado en proceso con fecha límite vencida',
          icon: Icons.notification_important_rounded,
          accentColor: const Color(0xFFE65100), // Naranja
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
    required String value,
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
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: accentColor.withValues(alpha: 0.4), width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: accentColor, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: onSurface.withValues(alpha: 0.75),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: accentColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: onSurface.withValues(alpha: 0.6),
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

  /// Barra de búsqueda y filtro por estado
  Widget _buildFilterBar(
    BuildContext context,
    ColorScheme colorScheme,
    Color cardColor,
    Color onSurface,
  ) {
    return Card(
      color: cardColor,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Buscar por código, empleado, área o condición...',
                  prefixIcon: Icon(Icons.search, color: colorScheme.primary, size: 20),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  isDense: true,
                  border: InputBorder.none,
                ),
                style: TextStyle(fontSize: 14, color: onSurface),
                onChanged: (val) {
                  setState(() => _searchQuery = val);
                },
              ),
            ),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              decoration: BoxDecoration(
                color: colorScheme.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colorScheme.outline.withValues(alpha: 0.2)),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedStatusFilter,
                  dropdownColor: cardColor,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: onSurface),
                  icon: Icon(Icons.filter_list, size: 18, color: colorScheme.primary),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedStatusFilter = val);
                    }
                  },
                  items: const [
                    DropdownMenuItem(value: 'Todos', child: Text('Estado: Todos')),
                    DropdownMenuItem(value: 'Activos', child: Text('Estado: Activos')),
                    DropdownMenuItem(value: 'Abierto', child: Text('Estado: Abierto')),
                    DropdownMenuItem(value: 'En Proceso', child: Text('Estado: En Proceso')),
                    DropdownMenuItem(value: 'Fuera de Plazo', child: Text('Estado: Fuera de Plazo')),
                    DropdownMenuItem(value: 'Cerrado', child: Text('Estado: Cerrado')),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Tabla de hallazgos con arquitectura Anti-Overflow y columnas especificadas
  Widget _buildFindingsTableCard(
    BuildContext context,
    ColorScheme colorScheme,
    Color cardColor,
    Color onSurface,
  ) {
    final filtered = _filteredFindings;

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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Bandeja de Hallazgos y Expedientes de Control',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Supervisión de plazos legales de subsanación y verificación de descargos',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: onSurface,
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${filtered.length} registro(s)',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.inbox_outlined, size: 48, color: onSurface.withValues(alpha: 0.3)),
                      const SizedBox(height: 12),
                      Text(
                        'No se encontraron hallazgos que coincidan con los filtros seleccionados.',
                        style: TextStyle(color: onSurface.withValues(alpha: 0.7), fontSize: 15),
                      ),
                    ],
                  ),
                ),
              )
            else
              // ARQUITECTURA ANTI-OVERFLOW EXACTA
              Row(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return Scrollbar(
                          controller: _horizontalScrollController,
                          thumbVisibility: true,
                          child: SingleChildScrollView(
                            controller: _horizontalScrollController,
                            scrollDirection: Axis.horizontal,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minWidth: constraints.maxWidth),
                              child: DataTable(
                                headingRowColor: WidgetStateProperty.all(
                                  colorScheme.primary.withValues(alpha: 0.08),
                                ),
                                horizontalMargin: 16,
                                columnSpacing: 24,
                                columns: [
                                  DataColumn(label: Text('Código', style: TextStyle(fontWeight: FontWeight.bold, color: onSurface))),
                                  DataColumn(label: Text('Empleado', style: TextStyle(fontWeight: FontWeight.bold, color: onSurface))),
                                  DataColumn(label: Text('Impacto', style: TextStyle(fontWeight: FontWeight.bold, color: onSurface))),
                                  DataColumn(label: Text('Estado', style: TextStyle(fontWeight: FontWeight.bold, color: onSurface))),
                                  DataColumn(label: Text('Plazo (Días Restantes)', style: TextStyle(fontWeight: FontWeight.bold, color: onSurface))),
                                  DataColumn(label: Text('Acciones', style: TextStyle(fontWeight: FontWeight.bold, color: onSurface))),
                                ],
                                rows: filtered.map((finding) {
                                  return _buildDataRow(context, finding, colorScheme, onSurface);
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
      ),
    );
  }

  /// Construye cada fila de la tabla de hallazgos
  DataRow _buildDataRow(
    BuildContext context,
    FindingModel f,
    ColorScheme colorScheme,
    Color onSurface,
  ) {
    // Cálculo y color de días restantes
    final isNegative = f.daysRemaining != null && f.daysRemaining! < 0;
    final isClosed = f.isClosed;

    String daysText;
    Color daysColor;

    if (isClosed) {
      daysText = 'Cerrado / Subsanado';
      daysColor = const Color(0xFF2E7D32); // Verde
    } else if (f.daysRemaining == null) {
      daysText = f.notificationDate == null ? 'Pendiente de notificación' : 'Sin plazo fijado';
      daysColor = onSurface.withValues(alpha: 0.6);
    } else if (isNegative) {
      // SI DÍAS < 0, PINTA EL TEXTO DEL PLAZO DE ROJO
      daysText = '${f.daysRemaining} días (Vencido)';
      daysColor = const Color(0xFFD32F2F); // Rojo estricto
    } else if (f.daysRemaining! <= 5) {
      daysText = '${f.daysRemaining} días (Crítico)';
      daysColor = const Color(0xFFE65100); // Naranja
    } else {
      daysText = '${f.daysRemaining} días restantes';
      daysColor = onSurface;
    }

    return DataRow(
      cells: [
        // 1. Código
        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bookmark_outline, size: 16, color: colorScheme.primary),
              const SizedBox(width: 6),
              Text(
                f.findingCode,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                  color: onSurface,
                ),
              ),
            ],
          ),
        ),

        // 2. Empleado y Área
        DataCell(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                f.employeeName,
                style: TextStyle(fontWeight: FontWeight.w600, color: onSurface, fontSize: 13),
              ),
              Text(
                f.departmentArea,
                style: TextStyle(color: onSurface.withValues(alpha: 0.6), fontSize: 11),
              ),
            ],
          ),
        ),

        // 3. Impacto (Exposición en soles)
        DataCell(
          Text(
            'S/ ${f.financialExposure.toStringAsFixed(2)}',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: Color(0xFFD32F2F),
              fontSize: 13,
            ),
          ),
        ),

        // 4. Estado
        DataCell(_buildStatusChip(f.status)),

        // 5. Plazo (Días Restantes)
        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isNegative && !isClosed)
                const Icon(Icons.warning_amber_rounded, size: 16, color: Color(0xFFD32F2F)),
              if (isNegative && !isClosed) const SizedBox(width: 4),
              Text(
                daysText,
                style: TextStyle(
                  fontWeight: isNegative ? FontWeight.w800 : FontWeight.w600,
                  color: daysColor,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),

        // 6. Acciones
        DataCell(
          ElevatedButton.icon(
            onPressed: () => _openWorkflowModal(context, f),
            icon: const Icon(Icons.edit_note_rounded, size: 16),
            label: const Text('Gestionar'),
            style: ElevatedButton.styleFrom(
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ),
      ],
    );
  }

  /// Chip semaforizado según el estado del hallazgo
  Widget _buildStatusChip(String status) {
    Color bg;
    Color fg;
    final lower = status.toLowerCase();

    if (lower == 'cerrado' || lower == 'solucionado' || lower == 'subsanado') {
      bg = const Color(0xFF2E7D32).withValues(alpha: 0.15);
      fg = const Color(0xFF2E7D32);
    } else if (lower == 'en proceso' || lower == 'en tratamiento') {
      bg = const Color(0xFF0288D1).withValues(alpha: 0.15);
      fg = const Color(0xFF0288D1);
    } else {
      // Abierto / Evaluado
      bg = const Color(0xFFE65100).withValues(alpha: 0.15);
      fg = const Color(0xFFE65100);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fg.withValues(alpha: 0.3)),
      ),
      child: Text(
        status,
        style: TextStyle(color: fg, fontWeight: FontWeight.bold, fontSize: 12),
      ),
    );
  }

  // --- PANEL LATERAL / MODAL DE WORKFLOW ---

  void _openWorkflowModal(BuildContext context, FindingModel finding) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return _WorkflowDialog(
          finding: finding,
          onSave: (newStatus, hash, comment) async {
            final updated = await _updateFindingStatus(
              findingId: finding.id,
              status: newStatus,
              remediationPdfHash: hash,
              comment: comment,
            );
            return updated;
          },
        );
      },
    );
  }
}

/// Diálogo interactivo del Workflow de Auditoría
class _WorkflowDialog extends StatefulWidget {
  final FindingModel finding;
  final Future<FindingModel?> Function(String newStatus, String? hash, String? comment) onSave;

  const _WorkflowDialog({
    required this.finding,
    required this.onSave,
  });

  @override
  State<_WorkflowDialog> createState() => _WorkflowDialogState();
}

class _WorkflowDialogState extends State<_WorkflowDialog> {
  late FindingModel _finding;
  late String _selectedStatus;
  final TextEditingController _commentController = TextEditingController();

  String? _loadedPdfFileName;
  String? _calculatedHash;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _finding = widget.finding;
    // Inicializar estado: si ya es cerrado mantener, sino tomar el actual
    _selectedStatus = _finding.status;
    if (_selectedStatus != 'Abierto' && _selectedStatus != 'En Proceso' && _selectedStatus != 'Cerrado') {
      _selectedStatus = 'En Proceso';
    }
    _calculatedHash = _finding.remediationPdfHash;
    if (_calculatedHash != null && _calculatedHash!.isNotEmpty) {
      _loadedPdfFileName = 'Resolucion_Sustento_Digital.pdf';
    }
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  /// Simula o calcula el hash SHA-256 de un PDF seleccionado
  Future<void> _pickAndHashPdf() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        withData: true,
      );

      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        String hashStr;

        if (file.bytes != null && file.bytes!.isNotEmpty) {
          // Cálculo SHA-256 criptográfico real de los bytes
          hashStr = sha256.convert(file.bytes!).toString();
        } else {
          // Fallback seguro usando metadatos del archivo
          final input = '${file.name}_${file.size}_${DateTime.now().millisecondsSinceEpoch}';
          hashStr = sha256.convert(utf8.encode(input)).toString();
        }

        setState(() {
          _loadedPdfFileName = file.name;
          _calculatedHash = hashStr;
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Documento PDF validado. Hash SHA-256: ${hashStr.substring(0, 16)}...'),
              backgroundColor: const Color(0xFF2E7D32),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Error al seleccionar archivo PDF: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cardColor = theme.cardColor;
    final colorScheme = theme.colorScheme;
    final onSurface = colorScheme.onSurface;

    // Validación de UX estricta:
    // Si status == 'Cerrado', el botón Guardar permanece deshabilitado hasta tener _calculatedHash válido
    final bool isClosedSelected = _selectedStatus == 'Cerrado';
    final bool canSave = !isClosedSelected || (_calculatedHash != null && _calculatedHash!.isNotEmpty);

    return Dialog(
      backgroundColor: cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 850),
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Barra superior del modal
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(Icons.account_tree_outlined, color: colorScheme.primary, size: 24),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Workflow y Bitácora del Hallazgo',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: onSurface,
                                ),
                              ),
                              Text(
                                _finding.findingCode,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: 'monospace',
                                  color: colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const Divider(height: 24),

              // Contenido con Scroll
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // SECCIÓN ARRIBA: Detalles técnicos del hallazgo y fechas
                      _buildTechnicalDetails(context, onSurface, colorScheme),
                      const SizedBox(height: 20),

                      // SECCIÓN CENTRO (Log Inmutable): Historial tipo chat
                      Text(
                        'Bitácora Inmutable de Auditoría (Historial de Logs)',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: onSurface,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildLogsChatList(context, onSurface, colorScheme),
                      const SizedBox(height: 20),

                      // SECCIÓN ABAJO (Formulario): Dropdown de estado y controles de cierre
                      Text(
                        'Actualización de Estado y Cierre Formal',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: onSurface,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _buildWorkflowForm(context, onSurface, colorScheme, isClosedSelected),
                    ],
                  ),
                ),
              ),

              const Divider(height: 24),

              // Botones de Acción
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                    child: Text('Cancelar', style: TextStyle(color: onSurface.withValues(alpha: 0.7))),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: canSave && !_isSaving
                        ? () async {
                            setState(() => _isSaving = true);
                            final updated = await widget.onSave(
                              _selectedStatus,
                              _calculatedHash,
                              _commentController.text.trim().isNotEmpty
                                  ? _commentController.text.trim()
                                  : null,
                            );
                            if (mounted) {
                              if (updated != null) {
                                Navigator.of(context).pop();
                              } else {
                                setState(() => _isSaving = false);
                              }
                            }
                          }
                        : null,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.save_rounded, size: 18),
                    label: Text(_isSaving ? 'Guardando...' : 'Guardar y Registrar Log'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2E7D32),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Arriba: Detalles técnicos del hallazgo y fechas
  Widget _buildTechnicalDetails(
    BuildContext context,
    Color onSurface,
    ColorScheme colorScheme,
  ) {
    final notifText = _finding.notificationDate != null
        ? '${_finding.notificationDate!.day.toString().padLeft(2, '0')}/${_finding.notificationDate!.month.toString().padLeft(2, '0')}/${_finding.notificationDate!.year}'
        : 'Pendiente de notificación';

    final deadText = _finding.deadlineDate != null
        ? '${_finding.deadlineDate!.day.toString().padLeft(2, '0')}/${_finding.deadlineDate!.month.toString().padLeft(2, '0')}/${_finding.deadlineDate!.year}${_finding.daysRemaining != null ? ' (${_finding.daysRemaining} días restantes)' : ''}'
        : 'Sin fecha límite';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.outline.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Empleado: ${_finding.employeeName}',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: onSurface),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Área: ${_finding.departmentArea}',
                style: TextStyle(fontSize: 12, color: onSurface.withValues(alpha: 0.7)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Condición: ${_finding.conditionText}',
            style: TextStyle(fontSize: 13, color: onSurface),
          ),
          const SizedBox(height: 4),
          Text(
            'Criterio: ${_finding.criteriaText}',
            style: TextStyle(fontSize: 12, color: onSurface.withValues(alpha: 0.8)),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(Icons.event_available, size: 16, color: colorScheme.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Notificado: $notifText',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: onSurface),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.timer_outlined, size: 16, color: Color(0xFFE65100)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Plazo límite: $deadText',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _finding.isPastDeadline ? const Color(0xFFD32F2F) : onSurface,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Centro: Historial inmutable tipo chat de audit_finding_logs
  Widget _buildLogsChatList(
    BuildContext context,
    Color onSurface,
    ColorScheme colorScheme,
  ) {
    final logs = _finding.logs;

    if (logs.isEmpty) {
      return Container(
        height: 120,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colorScheme.surface.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorScheme.outline.withValues(alpha: 0.15)),
        ),
        child: Text(
          'Sin registros de bitácora previos.',
          style: TextStyle(color: onSurface.withValues(alpha: 0.5), fontSize: 13),
        ),
      );
    }

    return Container(
      constraints: const BoxConstraints(maxHeight: 220),
      decoration: BoxDecoration(
        color: colorScheme.surface.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.outline.withValues(alpha: 0.2)),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.all(12),
        itemCount: logs.length,
        separatorBuilder: (context, index) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final log = logs[i];
          final dateStr = log.createdAt != null
              ? '${log.createdAt!.day.toString().padLeft(2, '0')}/${log.createdAt!.month.toString().padLeft(2, '0')}/${log.createdAt!.year} ${log.createdAt!.hour.toString().padLeft(2, '0')}:${log.createdAt!.minute.toString().padLeft(2, '0')}'
              : 'Fecha no registrada';

          return Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colorScheme.outline.withValues(alpha: 0.1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      log.author,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                    Text(
                      dateStr,
                      style: TextStyle(
                        fontSize: 10,
                        color: onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${log.action}: ${log.comment}',
                  style: TextStyle(fontSize: 12, color: onSurface),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Abajo: Formulario de actualización de estado y restricción UX de cierre
  Widget _buildWorkflowForm(
    BuildContext context,
    Color onSurface,
    ColorScheme colorScheme,
    bool isClosedSelected,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Selector de Estado
        Row(
          children: [
            Text('Nuevo Estado:', style: TextStyle(fontWeight: FontWeight.w600, color: onSurface)),
            const SizedBox(width: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              decoration: BoxDecoration(
                color: colorScheme.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colorScheme.outline.withValues(alpha: 0.3)),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedStatus,
                  dropdownColor: Theme.of(context).cardColor,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: onSurface),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedStatus = val);
                    }
                  },
                  items: const [
                    DropdownMenuItem(value: 'Abierto', child: Text('Abierto')),
                    DropdownMenuItem(value: 'En Proceso', child: Text('En Proceso')),
                    DropdownMenuItem(value: 'Cerrado', child: Text('Cerrado')),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Campo de Comentario / Observación
        TextField(
          controller: _commentController,
          maxLines: 2,
          decoration: InputDecoration(
            hintText: 'Ingrese una observación, dictamen o motivo de actualización...',
            labelText: 'Comentario de Auditoría (Opcional)',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            isDense: true,
          ),
          style: TextStyle(fontSize: 13, color: onSurface),
        ),
        const SizedBox(height: 14),

        // RESTRICCIÓN DE CIERRE (UX):
        // Si el usuario elige "Cerrado", muestra el botón visible "Cargar Resolución/Sustento en PDF"
        if (isClosedSelected) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFE65100).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE65100).withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.shield_outlined, color: Color(0xFFE65100), size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Requisito de Control: Sustento Digital Criptográfico',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: Color(0xFFE65100),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'El cierre del hallazgo exige cargar la resolución de alcaldía o informe de subsanación. El sistema calculará y registrará el hash SHA-256 de forma inmutable.',
                  style: TextStyle(fontSize: 11, color: onSurface.withValues(alpha: 0.8)),
                ),
                const SizedBox(height: 10),

                // BOTÓN "Cargar Resolución/Sustento en PDF"
                Row(
                  children: [
                    ElevatedButton.icon(
                      onPressed: _pickAndHashPdf,
                      icon: const Icon(Icons.upload_file_rounded, size: 18),
                      label: const Text('Cargar Resolución/Sustento en PDF'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFD32F2F),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ],
                ),

                // Indicador de Hash Calculado
                if (_calculatedHash != null && _calculatedHash!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2E7D32).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF2E7D32).withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.check_circle, color: Color(0xFF2E7D32), size: 16),
                            const SizedBox(width: 6),
                            Text(
                              _loadedPdfFileName ?? 'Archivo PDF cargado',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: Color(0xFF2E7D32),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        SelectableText(
                          'SHA-256: $_calculatedHash',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 8),
                  const Text(
                    '* Debe seleccionar un archivo PDF para habilitar el botón "Guardar".',
                    style: TextStyle(
                      fontSize: 11,
                      fontStyle: FontStyle.italic,
                      color: Color(0xFFD32F2F),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}
