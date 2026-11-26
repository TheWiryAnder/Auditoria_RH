import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/config/api_config.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_theme.dart';
import '../../models/analysis_result_model.dart';
import '../../services/auth_service.dart';
import '../../services/evidence_session_service.dart';
import '../../services/audit_session_provider.dart';

/// Módulo 4: Análisis Automático mediante IA
/// Plataforma de Inteligencia Artificial para Auditoría de Sistemas
/// Municipalidad Distrital de Nueva Cajamarca (MDNC)
class AIAnalysisScreen extends StatefulWidget {
  final bool autoFetch;
  final List<AnalysisResultModel>? initialResults;
  final int? initialTotalAnalyzed;

  const AIAnalysisScreen({
    super.key,
    this.autoFetch = true,
    this.initialResults,
    this.initialTotalAnalyzed,
  });

  @override
  State<AIAnalysisScreen> createState() => _AIAnalysisScreenState();
}

class _AIAnalysisScreenState extends State<AIAnalysisScreen> {
  static const String _apiBaseUrl = '${ApiConfig.apiV1}/analysis';

  bool _isLoading = true;
  bool _isExecutingHybrid = false;
  String? _errorMessage;

  List<AnalysisResultModel> _allResults = [];
  List<AnalysisResultModel> _filteredResults = [];

  // KPIs
  int _totalRecordsAnalyzed = 0;
  int _criticalAlertsCount = 0;
  int _falsePositivesCount = 0;

  // Filtros
  String _selectedRiskFilter = 'Todos'; // 'Todos', 'Crítico', 'Alto', 'Medio'
  final TextEditingController _searchController = TextEditingController();

  // Filtro de Historial y Paginación Server-Side (PostgreSQL)
  String _selectedDecisionFilter = 'Pendientes'; // 'Pendientes', 'Confirmados', 'Falsos Positivos (Descartados)'
  int _currentPage = 1;
  final int _pageSize = 10;
  int _totalRecords = 0;

  // Registro de decisiones del auditor por ID de infracción
  final Map<String, String> _auditorDecisions = {};

  @override
  void initState() {
    super.initState();
    if (widget.initialResults != null) {
      _allResults = List.from(widget.initialResults!);
      _totalRecords = _allResults.length;
      _totalRecordsAnalyzed = widget.initialTotalAnalyzed ?? _allResults.length;
      _recalculateKPIs();
      _applyFilters();
      _isLoading = false;
    } else if (widget.autoFetch) {
      _fetchAnalysisResults();
    } else {
      _isLoading = false;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Recalcula los indicadores de desempeño clave (KPIs)
  void _recalculateKPIs() {
    int critical = 0;
    int falsePos = 0;

    for (final item in _allResults) {
      final decision = _auditorDecisions[item.id] ?? item.auditorDecision;
      if (decision == 'DESCARTADO') {
        falsePos++;
      } else if (item.isCritical) {
        critical++;
      }
    }

    _criticalAlertsCount = critical;
    _falsePositivesCount = falsePos;
  }

  /// Aplica el filtro por Score de Riesgo y búsqueda de texto
  void _applyFilters() {
    final query = _searchController.text.trim().toLowerCase();

    setState(() {
      _filteredResults = _allResults.where((item) {
        // Filtro por nivel de riesgo
        if (_selectedRiskFilter != 'Todos') {
          if (item.priority.toLowerCase() != _selectedRiskFilter.toLowerCase()) {
            return false;
          }
        }

        // Filtro de búsqueda libre (DNI, Empleado, Regla)
        if (query.isNotEmpty) {
          final matchName = item.employeeFullname.toLowerCase().contains(query);
          final matchDni = item.employeeDni.toLowerCase().contains(query);
          final matchRule = item.ruleCode.toLowerCase().contains(query);
          final matchArea = item.departmentArea.toLowerCase().contains(query);
          if (!matchName && !matchDni && !matchRule && !matchArea) {
            return false;
          }
        }

        return true;
      }).toList();
    });
  }

  /// Consulta el endpoint /summary existente para obtener KPIs globales dinámicos
  Future<void> _fetchGlobalKpis() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? await AuthService.getToken();

      final queryParams = <String, String>{};
      if (EvidenceSessionService.currentEvidenceId != null &&
          EvidenceSessionService.currentEvidenceId!.trim().isNotEmpty) {
        queryParams['evidence_id'] = EvidenceSessionService.currentEvidenceId!;
      }

      final url = Uri.parse('$_apiBaseUrl/summary').replace(queryParameters: queryParams);
      final response = await http.get(
        url,
        headers: {
          if (token != null) 'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (mounted) {
          setState(() {
            _totalRecordsAnalyzed = decoded['total_records_analyzed'] ?? 0;
            _criticalAlertsCount = decoded['critical_alerts_count'] ?? 0;
            _falsePositivesCount = decoded['false_positives_count'] ?? 0;
          });
        }
      }
    } catch (e) {
      debugPrint('Error obteniendo KPIs globales: $e');
    }
  }

  /// Recupera automáticamente la evidencia más reciente del expediente activo desde PostgreSQL
  /// para evitar que tras recargar la página pida volver a subir el archivo en el Módulo 3.
  Future<String?> _ensureActiveEvidenceFromBackend() async {
    final activeAuditId = AuditSessionProvider.instance.activeAuditId;
    if (activeAuditId == null || activeAuditId.trim().isEmpty) {
      return EvidenceSessionService.currentEvidenceId;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? await AuthService.getToken();
      if (token == null || token.isEmpty) return EvidenceSessionService.currentEvidenceId;

      final res = await http.get(
        Uri.parse('${ApiConfig.apiV1}/evidences?audit_id=$activeAuditId'),
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      );

      if (res.statusCode == 200) {
        final List<dynamic> list = jsonDecode(utf8.decode(res.bodyBytes));
        if (list.isNotEmpty) {
          final latest = list.first as Map<String, dynamic>;
          final evId = latest['id']?.toString();
          final evName = latest['file_name']?.toString() ?? 'evidencia';
          if (evId != null && evId.isNotEmpty) {
            EvidenceSessionService.setEvidence(evidenceId: evId, fileName: evName);
            return evId;
          }
        } else {
          // Este expediente aún no tiene evidencias: limpiar sesión para no mezclar con otro expediente
          EvidenceSessionService.setEvidence(evidenceId: '', fileName: '');
          return null;
        }
      }
    } catch (e) {
      debugPrint('No se pudo sincronizar la evidencia activa del expediente: $e');
    }
    return EvidenceSessionService.currentEvidenceId;
  }

  /// Conexión real: Consumo del endpoint GET /api/v1/analysis/results con JWT
  /// Conexión real: Consumo del endpoint GET /api/v1/analysis/results con JWT y paginación
  Future<void> _fetchAnalysisResults() async {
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
          _errorMessage = 'Sesión no autenticada o token no encontrado.';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Sesión no autenticada. Inicie sesión para ver el análisis de IA.'),
            backgroundColor: Color(0xFFD32F2F),
          ),
        );
        return;
      }

      String backendDecision = 'PENDIENTE';
      if (_selectedDecisionFilter == 'Confirmados') {
        backendDecision = 'CONFIRMADO';
      } else if (_selectedDecisionFilter == 'Falsos Positivos (Descartados)') {
        backendDecision = 'DESCARTADO';
      }

      await _ensureActiveEvidenceFromBackend();

      final queryParams = <String, String>{
        'decision': backendDecision,
        'page': '$_currentPage',
        'limit': '$_pageSize',
      };
      if (EvidenceSessionService.currentEvidenceId != null &&
          EvidenceSessionService.currentEvidenceId!.trim().isNotEmpty) {
        queryParams['evidence_id'] = EvidenceSessionService.currentEvidenceId!;
      }

      final url = Uri.parse('$_apiBaseUrl/results').replace(
        queryParameters: queryParams,
      );
      final response = await http.get(
        url,
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);

        List<dynamic> itemsList = [];
        if (decoded is List) {
          itemsList = decoded;
          _totalRecords = decoded.length;
        } else if (decoded is Map<String, dynamic>) {
          if (decoded['data'] is List) {
            itemsList = decoded['data'];
          } else if (decoded['results'] is List) {
            itemsList = decoded['results'];
          }
          if (decoded['total_records'] != null) {
            _totalRecords = (decoded['total_records'] as num).toInt();
          } else {
            _totalRecords = itemsList.length;
          }
        }

      // Extraer TODAS las métricas globales desde las cabeceras HTTP de FastAPI
      final totalHeader = response.headers['x-total-analyzed'];
      final criticalHeader = response.headers['x-critical-alerts'];
      final falsePosHeader = response.headers['x-false-positives'];

      _totalRecordsAnalyzed = (totalHeader != null) ? int.tryParse(totalHeader) ?? _totalRecords : _totalRecords;
      _criticalAlertsCount = (criticalHeader != null) ? int.tryParse(criticalHeader) ?? 0 : 0;
      _falsePositivesCount = (falsePosHeader != null) ? int.tryParse(falsePosHeader) ?? 0 : 0;

      final results = itemsList
            .map((item) => AnalysisResultModel.fromJson(item as Map<String, dynamic>))
            .toList();

        setState(() {
          _allResults = results;
          _isLoading = false;
        });

        // 1. Llamamos al endpoint de resumen para actualizar los KPIs globalmente
        await _fetchGlobalKpis();
        
        // 2. Aplicamos los filtros de la tabla
        _applyFilters();
        
      } else if (response.statusCode == 401 || response.statusCode == 403) {
        // ... (deja tus validaciones de error como estaban)
        setState(() {
          _isLoading = false;
          _errorMessage = 'Token expirado o sin permisos para el Módulo de Análisis IA.';
        });
      } else {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Error ${response.statusCode}: No se pudieron cargar los resultados de IA.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Error de conexión con el backend: $e';
      });
    }
  }

  /// Ejecuta el Análisis Híbrido (Motor Normativo v2026.3 + IsolationForest_v2.1)
  Future<void> _executeHybridAnalysis() async {
    // Validación inicial: Si no se ha cargado y firmado una evidencia en la sesión actual, abortar
    final activeEvidenceId = await _ensureActiveEvidenceFromBackend();
    if (activeEvidenceId == null || activeEvidenceId.trim().isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              Icon(Icons.error_outline, color: Colors.white),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Error: Debe cargar y firmar un archivo de evidencias en el Módulo 3 antes de iniciar el análisis',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          backgroundColor: Color(0xFFD32F2F),
          duration: Duration(seconds: 4),
        ),
      );
      return;
    }

    setState(() {
      _isExecutingHybrid = true;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? await AuthService.getToken();
      int processedRecords = 0;
      String? evidenceFileName;

      if (token != null && token.isNotEmpty) {
        final url = Uri.parse('$_apiBaseUrl/execute-hybrid');
        final response = await http.post(
          url,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'evidence_id': activeEvidenceId,
          }),
        );

        if (response.statusCode == 200) {
          final resData = jsonDecode(utf8.decode(response.bodyBytes));
          processedRecords = resData['records_processed'] ?? 0;
          evidenceFileName = resData['file_name'];
        } else if (response.statusCode == 400) {
          final resData = jsonDecode(utf8.decode(response.bodyBytes));
          final detail = resData['detail'] ?? 'Error: Debe cargar y firmar un archivo de evidencias en el Módulo 3 antes de iniciar el análisis';
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(detail.toString()),
              backgroundColor: const Color(0xFFD32F2F),
              duration: const Duration(seconds: 4),
            ),
          );
          return;
        } else {
          final resData = jsonDecode(utf8.decode(response.bodyBytes));
          final detail = resData['detail'] ?? 'Error ${response.statusCode} al procesar análisis híbrido.';
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(detail.toString()),
              backgroundColor: const Color(0xFFD32F2F),
              duration: const Duration(seconds: 4),
            ),
          );
          return;
        }
      }

      await _fetchAnalysisResults();

      if (!mounted) return;
      final fileNotice = evidenceFileName != null ? ' del archivo "$evidenceFileName"' : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.white),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '¡Análisis Híbrido completado! Motor Normativo v2026.3 y Isolation Forest v2.1 procesaron $processedRecords registros$fileNotice en PostgreSQL.',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF2E7D32),
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al ejecutar análisis híbrido: $e'),
          backgroundColor: const Color(0xFFD32F2F),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isExecutingHybrid = false;
        });
      }
    }
  }

  /// Actualiza la decisión del auditor ejecutando PUT /api/v1/analysis/results/{evidence_id}/decision en PostgreSQL
  Future<void> _updateAuditorDecision(AnalysisResultModel item, String decision) async {
    final targetId = item.payrollEvidenceId.isNotEmpty ? item.payrollEvidenceId : item.id;

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? await AuthService.getToken();

      if (token == null || token.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Sesión no autenticada. No se pudo registrar la decisión.'),
            backgroundColor: Color(0xFFD32F2F),
          ),
        );
        return;
      }

      final url = Uri.parse('$_apiBaseUrl/results/$targetId/decision');
      final response = await http.put(
        url,
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({'decision': decision}),
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        // Actualizamos la decisión localmente en el mapa para que el ícono cambie al instante
        if (mounted) {
          setState(() {
            _auditorDecisions[item.id] = decision;
          });
        }

        // SOLO refrescamos los KPIs de arriba (los 3 recuadros)
        await _fetchGlobalKpis();

        // IMPORTANTE: NO llames a _fetchAnalysisResults() aquí. 
        // Eso evita el parpadeo de la tabla.
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error de conexión al registrar la decisión: $e'),
          backgroundColor: const Color(0xFFD32F2F),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  /// Registra la decisión del auditor: Confirmar Hallazgo (🔴)
  Future<void> _confirmFinding(AnalysisResultModel item) async {
    await _updateAuditorDecision(item, 'CONFIRMADO');
  }

  /// Registra la decisión del auditor: Descartar Falso Positivo (🟡)
  Future<void> _discardFalsePositive(AnalysisResultModel item) async {
    await _updateAuditorDecision(item, 'DESCARTADO');
  }

  /// Modal XAI (Explicabilidad): Muestra la justificación forense desde la base de datos
  void _showExplanationModal(AnalysisResultModel item) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF1976D2).withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.psychology, color: Color(0xFF1976D2), size: 28),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Explicabilidad IA (XAI)',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: Container(
            width: 620,
            constraints: const BoxConstraints(maxHeight: 520),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Tarjeta del empleado
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF262626) : const Color(0xFFF5F7FA),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isDark ? AppTheme.darkOutline : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.person, size: 20, color: Color(0xFF2E7D32)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                item.employeeFullname,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'DNI: ${item.employeeDni}  •  Régimen: ${item.employmentRegime}  •  Área: ${item.departmentArea}',
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Regla y Base Legal
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2E7D32).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFF2E7D32).withValues(alpha: 0.4)),
                        ),
                        child: Text(
                          item.ruleCode,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF2E7D32),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          item.ruleTitle,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Base Legal: ${item.legalBasis}',
                    style: TextStyle(
                      fontSize: 12,
                      fontStyle: FontStyle.italic,
                      color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Métricas del hallazgo (Valores detectados vs esperados)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isDark ? AppTheme.darkOutline : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Column(
                      children: [
                        _buildModalMetricRow('Valor Detectado:', item.detectedValue, isHighlight: true),
                        const Divider(height: 14),
                        _buildModalMetricRow('Valor Esperado:', item.expectedValue),
                        const Divider(height: 14),
                        _buildModalMetricRow(
                          'Score de Anomalía ML:',
                          '${item.mlAnomalyScore.toStringAsFixed(1)}% (${item.priority})',
                          badgeColor: _getPriorityColor(item.priority),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // JUSTIFICACIÓN FORENSE XAI (Proveniente de PostgreSQL)
                  const Text(
                    'Justificación del Motor Normativo y Modelo ML:',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF17202A) : const Color(0xFFEBF5FB),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF3498DB).withValues(alpha: 0.5)),
                    ),
                    child: Text(
                      item.explanation,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.45,
                        color: isDark ? const Color(0xFFE0E0E0) : const Color(0xFF1B4F72),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cerrar Explicación', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  Widget _buildModalMetricRow(String label, String value, {bool isHighlight = false, Color? badgeColor}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 170,
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ),
        Expanded(
          child: badgeColor != null
              ? Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    value,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: badgeColor,
                    ),
                  ),
                )
              : Text(
                  value,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isHighlight ? FontWeight.bold : FontWeight.normal,
                    color: isHighlight ? const Color(0xFFD32F2F) : null,
                  ),
                ),
        ),
      ],
    );
  }

  Color _getPriorityColor(String priority) {
    switch (priority.toLowerCase()) {
      case 'crítico':
      case 'critico':
        return const Color(0xFFC62828);
      case 'alto':
        return const Color(0xFFE65100);
      case 'medio':
        return const Color(0xFF1565C0);
      default:
        return const Color(0xFF616161);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;

    // Estado global de carga
    if (_isLoading) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: Color(0xFF2E7D32)),
              const SizedBox(height: 18),
              Text(
                'Ejecutando inferencia en PostgreSQL con Isolation Forest y Motor Normativo...',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Estado de error
    if (_errorMessage != null) {
      return Scaffold(
        body: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 580),
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFD32F2F).withValues(alpha: 0.4)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 52, color: Color(0xFFD32F2F)),
                const SizedBox(height: 16),
                const Text(
                  'Error de Sincronización en Módulo 4',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                  ),
                ),
                const SizedBox(height: 22),
                ElevatedButton.icon(
                  onPressed: _fetchAnalysisResults,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Reintentar Conexión'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2E7D32),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cabecera institucional
            _buildHeader(colorScheme, isDark),
            const SizedBox(height: 20),

            // 1. CONSOLA Y VERSIONES
            _buildConsoleAndVersionsCard(colorScheme, isDark),
            const SizedBox(height: 20),

            // 2. KPIS Y FILTROS
            _buildKPIsRow(colorScheme, isDark),
            const SizedBox(height: 20),

            // Barra de búsqueda y selector de score de riesgo
            _buildFilterBar(colorScheme, isDark),
            const SizedBox(height: 20),

            // 3. MATRIZ DE RESULTADOS (TABLA RESPONSIVA)
            _buildResultsMatrixCard(colorScheme, isDark),
          ],
        ),
      ),
    );
  }

  /// Encabezado principal del Módulo 4
  Widget _buildHeader(ColorScheme colorScheme, bool isDark) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'MÓDULO 4: ANÁLISIS AUTOMÁTICO MEDIANTE IA',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2E7D32).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF2E7D32).withValues(alpha: 0.3)),
                  ),
                  child: const Text(
                    'MOTOR XAI ACTIVO',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                      color: Color(0xFF2E7D32),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Cruce algorítmico, inferencia multivariada y justificación de anomalías sobre planillas auditadas.',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ],
        ),
        IconButton(
          onPressed: _fetchAnalysisResults,
          tooltip: 'Actualizar resultados desde PostgreSQL',
          icon: const Icon(Icons.refresh),
        ),
      ],
    );
  }

  /// 1. Consola y Versiones: Card superior con botón "Ejecutar Análisis Híbrido" y dos etiquetas grises
  Widget _buildConsoleAndVersionsCard(ColorScheme colorScheme, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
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
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.memory, color: colorScheme.primary, size: 24),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Consola de Inferencia Forense Híbrida',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'Ejecución síncrona de reglas normativas institucionales y modelos no supervisados en PostgreSQL',
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              // Botón "Ejecutar Análisis Híbrido"
              ElevatedButton.icon(
                onPressed: _isExecutingHybrid ? null : _executeHybridAnalysis,
                icon: _isExecutingHybrid
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.auto_awesome, size: 18),
                label: Text(
                  _isExecutingHybrid ? 'Procesando...' : 'Ejecutar Análisis Híbrido',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2E7D32),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 14),

          // Dos etiquetas grises solicitadas:
          // Motor Normativo: v2026.3 y Modelo ML: IsolationForest_v2.1
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              _buildVersionBadge(
                label: 'Motor Normativo: v2026.3',
                icon: Icons.rule_folder_outlined,
                isDark: isDark,
              ),
              _buildVersionBadge(
                label: 'Modelo ML: IsolationForest_v2.1',
                icon: Icons.psychology_outlined,
                isDark: isDark,
              ),
              _buildVersionBadge(
                label: 'Pipeline: PostgreSQL + scikit-learn',
                icon: Icons.hub_outlined,
                isDark: isDark,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVersionBadge({
    required String label,
    required IconData icon,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF2C2C2C) : const Color(0xFFEEEEEE),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFD6D6D6),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: isDark ? Colors.white70 : Colors.black54),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  /// 2. KPIs y Filtros: Row de tarjetas con:
  /// Registros Analizados, Alertas Críticas (>85%), y Falsos Positivos
  Widget _buildKPIsRow(ColorScheme colorScheme, bool isDark) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 800;

        final cards = [
          _buildKPICard(
            title: 'Anomalías Detectadas',
            value: '$_totalRecordsAnalyzed',
            subtitle: 'Planillas en base de datos PostgreSQL',
            icon: Icons.analytics_outlined,
            accentColor: const Color(0xFF1565C0),
            isDark: isDark,
          ),
          _buildKPICard(
            title: 'Alertas Críticas (>85%)',
            value: '$_criticalAlertsCount',
            subtitle: 'Anomalías con score severo y riesgo alto',
            icon: Icons.warning_amber_rounded,
            accentColor: const Color(0xFFC62828),
            isDark: isDark,
          ),
          _buildKPICard(
            title: 'Falsos Positivos',
            value: '$_falsePositivesCount',
            subtitle: 'Descartados tras revisión humana del auditor',
            icon: Icons.verified_user_outlined,
            accentColor: const Color(0xFFF9A825),
            isDark: isDark,
          ),
        ];

        if (isNarrow) {
          return Column(
            children: cards
                .map((c) => Padding(padding: const EdgeInsets.only(bottom: 12), child: c))
                .toList(),
          );
        }

        return Row(
          children: cards
              .map((c) => Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: c,
                    ),
                  ))
              .toList(),
        );
      },
    );
  }

  Widget _buildKPICard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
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
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Barra con buscador de texto y DropdownButton de "Score de Riesgo" (Todos, Crítico, Alto, Medio)
  Widget _buildFilterBar(ColorScheme colorScheme, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
        ),
      ),
      child: Row(
        children: [
          // Campo de búsqueda libre
          Expanded(
            child: TextField(
              controller: _searchController,
              onChanged: (_) => _applyFilters(),
              decoration: InputDecoration(
                hintText: 'Buscar por colaborador, DNI, cargo o código de regla...',
                hintStyle: TextStyle(
                  fontSize: 13,
                  color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                ),
                prefixIcon: const Icon(Icons.search, size: 20),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
          const SizedBox(width: 16),

          // DropdownButton para filtrar por "Score de Riesgo" (Todos, Crítico, Alto, Medio)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF2C2C2C) : const Color(0xFFF5F5F5),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isDark ? AppTheme.darkOutline : const Color(0xFFD6D6D6),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.filter_list, size: 18, color: Color(0xFF2E7D32)),
                const SizedBox(width: 8),
                const Text(
                  'Score de Riesgo: ',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                ),
                DropdownButton<String>(
                  value: _selectedRiskFilter,
                  underline: const SizedBox(),
                  isDense: true,
                  items: const [
                    DropdownMenuItem(value: 'Todos', child: Text('Todos')),
                    DropdownMenuItem(value: 'Crítico', child: Text('Crítico (>85%)')),
                    DropdownMenuItem(value: 'Alto', child: Text('Alto (70-84%)')),
                    DropdownMenuItem(value: 'Medio', child: Text('Medio (50-69%)')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedRiskFilter = val;
                      });
                      _applyFilters();
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 3. Matriz de Resultados (Tabla Responsiva):
  /// DataTable envuelto en LayoutBuilder > SingleChildScrollView horizontal
  /// Columnas: Empleado, Infracción (Código de la regla), Score ML, Prioridad, Decisión del Auditor
  Widget _buildResultsMatrixCard(ColorScheme colorScheme, bool isDark) {
    final totalPages = (_totalRecords > 0) ? ((_totalRecords + _pageSize - 1) ~/ _pageSize) : 1;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(18),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 12,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.table_chart_outlined, color: Color(0xFF2E7D32), size: 22),
                    const SizedBox(width: 10),
                    const Text(
                      'Matriz de Resultados del Análisis Forense',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2E7D32).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${_totalRecords > 0 ? _totalRecords : _filteredResults.length} anomalías',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF2E7D32),
                        ),
                      ),
                    ),
                  ],
                ),
                // Filtro de Historial (DropdownButton)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF2C2C2C) : const Color(0xFFF5F5F5),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isDark ? AppTheme.darkOutline : const Color(0xFFD6D6D6),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.history, size: 18, color: Color(0xFF2E7D32)),
                      const SizedBox(width: 8),
                      const Text(
                        'Historial: ',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                      DropdownButton<String>(
                        value: _selectedDecisionFilter,
                        underline: const SizedBox(),
                        isDense: true,
                        items: const [
                          DropdownMenuItem(value: 'Pendientes', child: Text('Pendientes')),
                          DropdownMenuItem(value: 'Confirmados', child: Text('Confirmados')),
                          DropdownMenuItem(
                            value: 'Falsos Positivos (Descartados)',
                            child: Text('Falsos Positivos (Descartados)'),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null && val != _selectedDecisionFilter) {
                            setState(() {
                              _selectedDecisionFilter = val;
                              _currentPage = 1;
                            });
                            _fetchAnalysisResults();
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          if (_filteredResults.isEmpty)
            Padding(
              padding: const EdgeInsets.all(40),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 48,
                      color: colorScheme.primary.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'No se encontraron anomalías bajo el filtro seleccionado',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Pruebe seleccionando "Todos" en el selector de Score de Riesgo.',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: DataTable(
                      headingRowColor: WidgetStateProperty.all(
                        isDark ? const Color(0xFF242424) : const Color(0xFFF7F9FA),
                      ),
                      dataRowMinHeight: 64,
                      dataRowMaxHeight: 74,
                      columnSpacing: 28,
                      horizontalMargin: 20,
                      columns: const [
                        DataColumn(
                          label: Text(
                            'Empleado',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                        ),
                        DataColumn(
                          label: Text(
                            'Infracción (Código de la regla)',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                        ),
                        DataColumn(
                          label: Text(
                            'Score ML',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                        ),
                        DataColumn(
                          label: Text(
                            'Prioridad',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                        ),
                        DataColumn(
                          label: Text(
                            'Decisión del Auditor',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                        ),
                      ],
                      rows: _filteredResults.map((item) {
                        final decision = _auditorDecisions[item.id] ?? item.auditorDecision;

                        return DataRow(
                          color: WidgetStateProperty.resolveWith<Color?>((states) {
                            if (decision == 'CONFIRMADO') {
                              return const Color(0xFFC62828).withValues(alpha: isDark ? 0.12 : 0.06);
                            }
                            if (decision == 'DESCARTADO') {
                              return const Color(0xFFF9A825).withValues(alpha: isDark ? 0.12 : 0.06);
                            }
                            return null;
                          }),
                          cells: [
                            // 1. Empleado
                            DataCell(
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    item.employeeFullname,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'DNI: ${item.employeeDni}  •  ${item.departmentArea}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // 2. Infracción (Código de la regla)
                            DataCell(
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF2E7D32).withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(
                                            color: const Color(0xFF2E7D32).withValues(alpha: 0.4),
                                          ),
                                        ),
                                        child: Text(
                                          item.ruleCode,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                            color: Color(0xFF2E7D32),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  SizedBox(
                                    width: 240,
                                    child: Text(
                                      item.ruleTitle,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // 3. Score ML
                            DataCell(
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: item.isCritical
                                      ? const Color(0xFFC62828).withValues(alpha: 0.15)
                                      : const Color(0xFF1565C0).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: item.isCritical
                                        ? const Color(0xFFC62828).withValues(alpha: 0.4)
                                        : const Color(0xFF1565C0).withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Text(
                                  '${item.mlAnomalyScore.toStringAsFixed(1)}%',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: item.isCritical
                                        ? const Color(0xFFC62828)
                                        : const Color(0xFF1565C0),
                                  ),
                                ),
                              ),
                            ),

                            // 4. Prioridad
                            DataCell(
                              _buildPriorityChip(item.priority),
                            ),

                            // 5. Decisión del Auditor (Acciones: 🔴, 🟡, 🔍)
                            DataCell(
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // 🔴 Check rojo (Confirmar Hallazgo)
                                  IconButton(
                                    tooltip: 'Confirmar Hallazgo (🔴)',
                                    icon: const Icon(
                                      Icons.check_circle,
                                      color: Color(0xFFD32F2F),
                                      size: 24,
                                    ),
                                    onPressed: () => _confirmFinding(item),
                                  ),
                                  const SizedBox(width: 4),

                                  // 🟡 Escudo amarillo (Descartar Falso Positivo)
                                  IconButton(
                                    tooltip: 'Descartar Falso Positivo (🟡)',
                                    icon: const Icon(
                                      Icons.shield,
                                      color: Color(0xFFFBC02D),
                                      size: 24,
                                    ),
                                    onPressed: () => _discardFalsePositive(item),
                                  ),
                                  const SizedBox(width: 4),

                                  // 🔍 Ícono de "Ver Explicación IA"
                                  IconButton(
                                    tooltip: 'Ver Explicación IA (XAI)',
                                    icon: const Icon(
                                      Icons.search,
                                      color: Color(0xFF1976D2),
                                      size: 24,
                                    ),
                                    onPressed: () => _showExplanationModal(item),
                                  ),

                                  // Badge de estado actual de la decisión si ya fue tomada
                                  if (decision == 'CONFIRMADO') ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFC62828).withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text(
                                        'CONFIRMADO',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFFC62828),
                                        ),
                                      ),
                                    ),
                                  ] else if (decision == 'DESCARTADO') ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF9A825).withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text(
                                        'DESCARTADO',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFFF9A825),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                );
              },
            ),

          // Paginación Server-Side (PostgreSQL)
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 10,
              children: [
                Text(
                  'Página $_currentPage de $totalPages (Total: $_totalRecords registros en PostgreSQL)',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.chevron_left, size: 18),
                      label: const Text('Anterior'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: (_currentPage > 1 && !_isLoading)
                          ? () {
                              setState(() {
                                _currentPage--;
                              });
                              _fetchAnalysisResults();
                            }
                          : null,
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.chevron_right, size: 18),
                      label: const Text('Siguiente'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: (_currentPage < totalPages && !_isLoading)
                          ? () {
                              setState(() {
                                _currentPage++;
                              });
                              _fetchAnalysisResults();
                            }
                          : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPriorityChip(String priority) {
    Color bg;
    Color fg;

    switch (priority.toLowerCase()) {
      case 'crítico':
      case 'critico':
        bg = const Color(0xFFC62828).withValues(alpha: 0.15);
        fg = const Color(0xFFC62828);
        break;
      case 'alto':
        bg = const Color(0xFFE65100).withValues(alpha: 0.15);
        fg = const Color(0xFFE65100);
        break;
      case 'medio':
        bg = const Color(0xFF1565C0).withValues(alpha: 0.15);
        fg = const Color(0xFF1565C0);
        break;
      default:
        bg = const Color(0xFF616161).withValues(alpha: 0.15);
        fg = const Color(0xFF616161);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Text(
        priority,
        style: TextStyle(
          color: fg,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
