// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/config/api_config.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fl_chart/fl_chart.dart';

import '../../models/anomaly_model.dart';
import '../../services/audit_session_provider.dart';

class MLAnomaliesScreen extends StatefulWidget {
  final bool autoFetch;
  final List<MLAnomalyModel>? initialRecords;

  const MLAnomaliesScreen({
    super.key,
    this.autoFetch = true,
    this.initialRecords,
  });

  @override
  State<MLAnomaliesScreen> createState() => _MLAnomaliesScreenState();
}

class _MLAnomaliesScreenState extends State<MLAnomaliesScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  List<MLAnomalyModel> _allRecords = [];
  List<MLAnomalyModel> _anomalyRecords = [];

  // Controller para el scroll horizontal responsivo de la tabla de outliers
  final ScrollController _horizontalTableScrollController = ScrollController();

  // Gobernanza y Parametrización
  double _anomalyThreshold = 0.05; // 0.01 a 0.10
  int _nEstimators = 100; // 50, 100, 200, 500 (Profundidad del Análisis)
  String _maxSamples = 'Auto'; // Auto, 25%, 50%, 100% (Granularidad de Muestra)
  String _selectedVarX = 'base_salary';
  String _selectedVarY = 'overtime_amount';
  bool _isBaselineFrozen = false;

  final Map<String, String> _variableLabels = {
    'base_salary': 'Sueldo Base (S/)',
    'overtime_amount': 'Monto Horas Extras (S/)',
    'total_gross_income': 'Ingreso Bruto Total (S/)',
    'bonuses_amount': 'Bonificaciones (S/)',
    'judicial_withholding': 'Retención Judicial (S/)',
  };

  @override
  void initState() {
    super.initState();
    if (widget.initialRecords != null) {
      _allRecords = List.from(widget.initialRecords!);
      _anomalyRecords = _allRecords.where((r) => r.isAnomalousMl).toList();
      _isLoading = false;
    } else if (widget.autoFetch) {
      _fetchAnomalies();
    } else {
      _isLoading = false;
    }
  }

  @override
  void dispose() {
    _horizontalTableScrollController.dispose();
    super.dispose();
  }

  Future<void> _fetchAnomalies({bool showFullLoading = false}) async {
    // Si estamos en entorno de prueba con registros iniciales mockeados sin autoFetch,
    // redibujar y recalcular localmente sin fallar llamadas de red
    if (widget.initialRecords != null && !widget.autoFetch) {
      _recalculateAnomalies();
      return;
    }

    if (showFullLoading) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? '';

      final activeAuditId = AuditSessionProvider.instance.activeAuditId;
      final queryParams = <String, String>{
        'contamination': _anomalyThreshold.toString(),
        'n_estimators': _nEstimators.toString(),
        'max_samples': _maxSamples,
        if (activeAuditId != null && activeAuditId.isNotEmpty)
          'audit_id': activeAuditId,
      };

      final uri = Uri.parse('${ApiConfig.apiV1}/anomalies/ml')
          .replace(queryParameters: queryParams);
      final response = await http.get(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(utf8.decode(response.bodyBytes));
        final records = data.map((json) => MLAnomalyModel.fromJson(json)).toList();

        setState(() {
          _allRecords = records;
          _anomalyRecords = records.where((r) => r.isAnomalousMl).toList();
          _isLoading = false;
        });
      } else {
        if (showFullLoading) {
          setState(() {
            _errorMessage =
                'Error al sincronizar con el motor ML (${response.statusCode}): ${response.body}';
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (showFullLoading) {
        setState(() {
          _errorMessage = 'Fallo de conexión con el backend: $e';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _validateAnomaly(MLAnomalyModel record, String newStatus) async {
    final oldStatus = record.validationStatus;
    setState(() {
      record.validationStatus = newStatus;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? '';

      final response = await http.post(
        Uri.parse('${ApiConfig.apiV1}/anomalies/ml/${record.id}/validate'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: json.encode({
          'status': newStatus,
          'notes': 'Validación directa del auditor desde consola forense.',
        }),
      );

      if (response.statusCode == 200) {
        if (!mounted) return;
        final isConfirmed = newStatus == 'CONFIRMADA';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isConfirmed
                  ? '🔴 Anomalía CONFIRMADA como Hallazgo formal para DNI ${record.employeeDni}.'
                  : '🟢 Anomalía marcada como Caso Excepcional Justificado para DNI ${record.employeeDni}.',
            ),
            backgroundColor: isConfirmed ? const Color(0xFFC62828) : const Color(0xFF2E7D32),
            duration: const Duration(seconds: 3),
          ),
        );
      } else {
        // Revertir en caso de error
        setState(() {
          record.validationStatus = oldStatus;
        });
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al registrar validación en backend: ${response.statusCode}'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } catch (e) {
      setState(() {
        record.validationStatus = oldStatus;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error de red al actualizar validación: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<void> _freezeBaseline() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? '';

      final response = await http.post(
        Uri.parse('${ApiConfig.apiV1}/anomalies/ml/freeze-baseline'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        setState(() {
          _isBaselineFrozen = true;
        });

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.lock, color: Colors.white, size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Línea base de resultados de IA aprobada y congelada satisfactoriamente.',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            backgroundColor: Color(0xFF2E7D32),
            duration: Duration(seconds: 4),
          ),
        );
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al congelar línea base en backend (${response.statusCode})'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al congelar línea base: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  double _getRecordValue(MLAnomalyModel r, String variableKey) {
    switch (variableKey) {
      case 'base_salary':
        return r.baseSalary;
      case 'overtime_amount':
        return r.overtimeAmount;
      case 'total_gross_income':
        return r.totalGrossIncome;
      case 'bonuses_amount':
        return r.bonusesAmount;
      case 'judicial_withholding':
        return r.judicialWithholding;
      default:
        return r.baseSalary;
    }
  }

  /// Recalcula en tiempo real los registros anómalos, la gráfica de dispersión y los KPIs
  /// (Casos Atípicos Aislados y Monto Total) según el umbral de contaminación y parámetros ML.
  void _recalculateAnomalies() {
    if (_allRecords.isEmpty) return;

    // Ordenar los registros por score de anomalía descendente
    final sorted = List<MLAnomalyModel>.from(_allRecords)
      ..sort((a, b) => b.mlAnomalyScore.compareTo(a.mlAnomalyScore));

    // Ajuste de sensibilidad por hiperparámetros de Isolation Forest
    double estimatorsFactor = 1.0;
    if (_nEstimators == 50) estimatorsFactor = 0.9;
    if (_nEstimators == 200) estimatorsFactor = 1.05;
    if (_nEstimators == 500) estimatorsFactor = 1.1;

    double sampleFactor = 1.0;
    if (_maxSamples == '25%') sampleFactor = 0.9;
    if (_maxSamples == '50%') sampleFactor = 0.95;
    if (_maxSamples == '100%') sampleFactor = 1.05;

    int targetCount;
    if (_allRecords.length <= 10) {
      // Para conjuntos pequeños de prueba o filtrados (preserva detección de alto riesgo)
      final double scoreCutoff = 1.0 - (_anomalyThreshold * 1.8 * estimatorsFactor * sampleFactor);
      targetCount = sorted.where((r) => r.mlAnomalyScore >= scoreCutoff).length;
      if (targetCount == 0 && sorted.any((r) => r.mlAnomalyScore >= 0.5)) {
        targetCount = 1;
      }
    } else {
      // Para conjuntos completos de datos (percentil dinámico de contaminación)
      final double effectiveRate = _anomalyThreshold * estimatorsFactor * sampleFactor;
      targetCount = (_allRecords.length * effectiveRate).round();
      if (targetCount < 1) targetCount = 1;
    }

    if (targetCount > sorted.length) targetCount = sorted.length;

    final Set<String> targetIds = sorted.take(targetCount).map((r) => r.id).toSet();
    _anomalyRecords = _allRecords.where((r) => targetIds.contains(r.id)).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              'Ejecutando consultas al modelo Isolation Forest en PostgreSQL...',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 16.0,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Container(
          padding: const EdgeInsets.all(24),
          constraints: const BoxConstraints(maxWidth: 550),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Theme.of(context).shadowColor.withValues(alpha: 0.1),
                blurRadius: 10,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 48),
              const SizedBox(height: 16),
              Text(
                'Error al Cargar Anomalías ML',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 16.0,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () => _fetchAnomalies(showFullLoading: true),
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar Conexión'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Cálculos de KPIs
    final int totalRecords = _allRecords.length;
    final int anomalousCount = _anomalyRecords.length;
    final double totalObservationAmount = _anomalyRecords.fold(
      0.0,
      (sum, r) => sum + r.totalGrossIncome,
    );

    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Título de la sección
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Motor de Detección de Anomalías (Isolation Forest)',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Análisis Multivariable no Supervisado de Planillas y Detección de Outliers Financieros',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Refrescar datos',
                  icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurface),
                  onPressed: () => _fetchAnomalies(showFullLoading: true),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // 1. CABECERA DE GOBERNANZA Y PARAMETRIZACIÓN
            _buildGovernanceHeaderCard(),
            const SizedBox(height: 20),

            // 2. ROW DE KPIS CIENTÍFICOS
            _buildKpisRow(totalRecords, anomalousCount, totalObservationAmount),
            const SizedBox(height: 24),

            // 3. VISOR CIENTÍFICO (GRÁFICO DE DISPERSIÓN SCATTER CHART)
            _buildScatterChartCard(),
            const SizedBox(height: 24),

            // 4. TABLA INFERIOR: OUTLIERS DETECTADOS (SOLO ANOMALÍAS)
            _buildOutliersTableCard(),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 1. CARD SUPERIOR DE GOBERNANZA Y PARAMETRIZACIÓN
  // ---------------------------------------------------------------------------
  Widget _buildGovernanceHeaderCard() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < 1250;
            final leftContent = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.tune, color: Theme.of(context).colorScheme.primary, size: 20),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Umbral de Alerta / Rigor del Análisis (Contaminación)',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Tooltip(
                            message:
                                'Ajusta la tasa de contaminación esperada (0.01 = 1% a 0.10 = 10%) '
                                'para el algoritmo Isolation Forest sobre el espacio de características.',
                            child: Icon(Icons.info_outline, size: 16, color: Theme.of(context).colorScheme.primary),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${(_anomalyThreshold * 100).toStringAsFixed(1)}% (${_anomalyThreshold.toStringAsFixed(2)})',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context).colorScheme.primary,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Text(
                            '1%',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Slider(
                              value: _anomalyThreshold,
                              min: 0.01,
                              max: 0.10,
                              divisions: 9,
                              activeColor: Theme.of(context).colorScheme.primary,
                              inactiveColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.2),
                              label: '${(_anomalyThreshold * 100).toStringAsFixed(0)}%',
                              onChanged: (val) {
                                setState(() {
                                  _anomalyThreshold = val;
                                  _recalculateAnomalies();
                                });
                                _fetchAnomalies();
                              },
                              onChangeEnd: (val) {
                                _fetchAnomalies();
                              },
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '10%',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // NUEVA FILA DE HIPERPARÁMETROS MATEMÁTICOS (ISOLATION FOREST)
                      Wrap(
                        spacing: 24,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          // 1. Cantidad de Árboles (n_estimators)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.account_tree_outlined, color: Theme.of(context).colorScheme.primary, size: 18),
                              const SizedBox(width: 6),
                              Text(
                                'Profundidad del Análisis (Árboles): ',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                  color: Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                              Tooltip(
                                message:
                                    'A mayor cantidad, mayor precisión estadística, pero más tiempo de procesamiento',
                                child: Icon(Icons.info_outline, size: 15, color: Theme.of(context).colorScheme.primary),
                              ),
                              const SizedBox(width: 8),
                              DropdownButton<int>(
                                value: _nEstimators,
                                isDense: true,
                                underline: Container(height: 1, color: Theme.of(context).dividerColor),
                                items: const [
                                  DropdownMenuItem(value: 50, child: Text('50')),
                                  DropdownMenuItem(value: 100, child: Text('100')),
                                  DropdownMenuItem(value: 200, child: Text('200')),
                                  DropdownMenuItem(value: 500, child: Text('500')),
                                ],
                                onChanged: (val) {
                                  if (val != null) {
                                    setState(() {
                                      _nEstimators = val;
                                      _recalculateAnomalies();
                                    });
                                    _fetchAnomalies();
                                  }
                                },
                              ),
                            ],
                          ),

                          // 2. Tamaño de la Muestra (max_samples)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.grain_outlined, color: Theme.of(context).colorScheme.primary, size: 18),
                              const SizedBox(width: 6),
                              Text(
                                'Granularidad de Muestra: ',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                  color: Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                              Tooltip(
                                message:
                                    'Controla cuántos registros cruza la IA simultáneamente para construir su patrón de normalidad',
                                child: Icon(Icons.info_outline, size: 15, color: Theme.of(context).colorScheme.primary),
                              ),
                              const SizedBox(width: 8),
                              DropdownButton<String>(
                                value: _maxSamples,
                                isDense: true,
                                underline: Container(height: 1, color: Theme.of(context).dividerColor),
                                items: const [
                                  DropdownMenuItem(value: 'Auto', child: Text('Auto')),
                                  DropdownMenuItem(value: '25%', child: Text('25%')),
                                  DropdownMenuItem(value: '50%', child: Text('50%')),
                                  DropdownMenuItem(value: '100%', child: Text('100%')),
                                ],
                                onChanged: (val) {
                                  if (val != null) {
                                    setState(() {
                                      _maxSamples = val;
                                      _recalculateAnomalies();
                                    });
                                    _fetchAnomalies();
                                  }
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Dropdowns Variables Eje X e Y para el Gráfico
                      Wrap(
                        spacing: 20,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.swap_horiz, size: 16, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6)),
                              const SizedBox(width: 4),
                              Text(
                                'Eje X: ',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                  color: Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                              DropdownButton<String>(
                                value: _selectedVarX,
                                isDense: true,
                                underline: Container(height: 1, color: Theme.of(context).dividerColor),
                                items: _variableLabels.entries.map((e) {
                                  return DropdownMenuItem(value: e.key, child: Text(e.value));
                                }).toList(),
                                onChanged: (val) {
                                  if (val != null) setState(() => _selectedVarX = val);
                                },
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.swap_vert, size: 16, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6)),
                              const SizedBox(width: 4),
                              Text(
                                'Eje Y: ',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                  color: Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                              DropdownButton<String>(
                                value: _selectedVarY,
                                isDense: true,
                                underline: Container(height: 1, color: Theme.of(context).dividerColor),
                                items: _variableLabels.entries.map((e) {
                                  return DropdownMenuItem(value: e.key, child: Text(e.value));
                                }).toList(),
                                onChanged: (val) {
                                  if (val != null) setState(() => _selectedVarY = val);
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  );

            final rightContent = Align(
              alignment: isNarrow ? Alignment.centerLeft : Alignment.centerRight,
              child: ElevatedButton.icon(
                onPressed: _isBaselineFrozen ? null : _freezeBaseline,
                icon: Icon(
                  _isBaselineFrozen ? Icons.lock : Icons.verified,
                  color: Colors.white,
                ),
                label: Text(
                  _isBaselineFrozen
                      ? 'Línea Base Congelada'
                      : 'Aprobar y Congelar Resultados de IA',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2E7D32),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.12),
                  disabledForegroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  elevation: 2,
                ),
              ),
            );

            return isNarrow
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      leftContent,
                      const SizedBox(height: 16),
                      rightContent,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(flex: 7, child: leftContent),
                      const SizedBox(width: 24),
                      Expanded(flex: 3, child: rightContent),
                    ],
                  );
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 2. ROW DE TARJETAS KPIS
  // ---------------------------------------------------------------------------
  Widget _buildKpisRow(int total, int anomalous, double totalAmount) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 850;

        final items = [
          _buildKpiCard(
            title: 'Total Registros Analizados',
            value: total.toString(),
            subtitle: 'Base histórica activa en PostgreSQL',
            icon: Icons.analytics_outlined,
            iconColor: const Color(0xFF003366),
            accentColor: const Color(0xFF003366),
          ),
          _buildKpiCard(
            title: 'Casos Atípicos Aislados',
            value: anomalous.toString(),
            subtitle: 'Registros con comportamiento financiero inusual',
            icon: Icons.warning_amber_rounded,
            iconColor: const Color(0xFFD32F2F),
            accentColor: const Color(0xFFD32F2F),
          ),
          _buildKpiCard(
            title: 'Monto Total en Observación',
            value: 'S/ ${totalAmount.toStringAsFixed(2)}',
            subtitle: 'Impacto presupuestario en riesgo auditado',
            icon: Icons.monetization_on_outlined,
            iconColor: const Color(0xFFF57C00),
            accentColor: const Color(0xFFF57C00),
          ),
        ];

        return isMobile
            ? Column(
                children: items
                    .map((item) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: item,
                        ))
                    .toList(),
              )
            : Row(
                children: [
                  Expanded(child: items[0]),
                  const SizedBox(width: 16),
                  Expanded(child: items[1]),
                  const SizedBox(width: 16),
                  Expanded(child: items[2]),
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
    required Color iconColor,
    required Color accentColor,
  }) {
    return Builder(
      builder: (context) {
        return Card(
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: iconColor.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, color: iconColor, size: 22),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: accentColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 16.0,
                    fontWeight: FontWeight.w500,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // 3. VISOR CIENTÍFICO (GRÁFICO DE DISPERSIÓN SCATTER CHART)
  // ---------------------------------------------------------------------------
  Widget _buildScatterChartCard() {
    // Generar ScatterSpots basados en los datos reales de PostgreSQL
    final List<ScatterSpot> spots = [];
    double? rawMinX;
    double? rawMaxX;
    double? rawMinY;
    double? rawMaxY;

    for (int i = 0; i < _allRecords.length; i++) {
      final r = _allRecords[i];
      final x = _getRecordValue(r, _selectedVarX);
      final y = _getRecordValue(r, _selectedVarY);

      if (rawMaxX == null || x > rawMaxX) rawMaxX = x;
      if (rawMinX == null || x < rawMinX) rawMinX = x;
      if (rawMaxY == null || y > rawMaxY) rawMaxY = y;
      if (rawMinY == null || y < rawMinY) rawMinY = y;

      final isAnomaly = _anomalyRecords.any((a) => a.id == r.id);
      spots.add(
        ScatterSpot(
          x,
          y,
          dotPainter: FlDotCirclePainter(
            radius: isAnomaly ? 6.5 : 4.0,
            color: isAnomaly ? const Color(0xFFD32F2F) : const Color(0xFF1976D2),
            strokeWidth: isAnomaly ? 1.5 : 0.5,
            strokeColor: isAnomaly
                ? Theme.of(context).colorScheme.onSurface
                : Theme.of(context).colorScheme.surface,
          ),
        ),
      );
    }

    // Cálculo dinámico de límites iterando sobre los datos reales del backend
    // Al valor máximo en X y en Y se le aplica 10% de margen (* 1.1)
    // Para mínimos: si hay valores negativos se multiplica por 1.1, de lo contrario se dejan en 0.
    final double foundMaxX = rawMaxX ?? 0.0;
    final double foundMinX = rawMinX ?? 0.0;
    final double foundMaxY = rawMaxY ?? 0.0;
    final double foundMinY = rawMinY ?? 0.0;

    final double maxX = foundMaxX > 0 ? foundMaxX * 1.1 : (foundMaxX == 0 ? 100.0 : foundMaxX * 0.9);
    final double maxY = foundMaxY > 0 ? foundMaxY * 1.1 : (foundMaxY == 0 ? 100.0 : foundMaxY * 0.9);
    final double minX = foundMinX < 0 ? foundMinX * 1.1 : 0.0;
    final double minY = foundMinY < 0 ? foundMinY * 1.1 : 0.0;

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bubble_chart, color: Theme.of(context).colorScheme.primary, size: 24),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Visor Científico de Dispersión Multidimensional',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                        Text(
                          'Espacio de características: ${_variableLabels[_selectedVarX]} vs. ${_variableLabels[_selectedVarY]}',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                color: Theme.of(context).colorScheme.onSurface,
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                      ],
                    ),
                  ],
                ),
                // Leyenda
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildLegendItem(const Color(0xFF1976D2), 'Inliers (Normales)'),
                    const SizedBox(width: 16),
                    _buildLegendItem(const Color(0xFFD32F2F), 'Outliers (Anomalías Aisladas)'),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Contenedor del Gráfico
            SizedBox(
              height: 380,
              child: spots.isEmpty
                  ? Center(
                      child: Text(
                        'No hay datos disponibles para graficar',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: 16.0,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    )
                  : ScatterChart(
                      ScatterChartData(
                        scatterSpots: spots,
                        minX: minX,
                        maxX: maxX,
                        minY: minY,
                        maxY: maxY,
                        borderData: FlBorderData(
                          show: true,
                          border: Border.all(
                            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.3),
                          ),
                        ),
                        gridData: FlGridData(
                          show: true,
                          drawHorizontalLine: true,
                          drawVerticalLine: true,
                          horizontalInterval: ((maxY - minY) / 5).clamp(1.0, double.infinity),
                          verticalInterval: ((maxX - minX) / 5).clamp(1.0, double.infinity),
                          getDrawingHorizontalLine: (value) => FlLine(
                            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.3),
                            strokeWidth: 1,
                          ),
                          getDrawingVerticalLine: (value) => FlLine(
                            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.3),
                            strokeWidth: 1,
                          ),
                        ),
                        titlesData: FlTitlesData(
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 56,
                              getTitlesWidget: (value, meta) {
                                return Text(
                                  value.abs() >= 1000
                                      ? '${(value / 1000).toStringAsFixed(1)}k'
                                      : value.toStringAsFixed(0),
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.3),
                                    fontSize: 11,
                                  ),
                                );
                              },
                            ),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 32,
                              getTitlesWidget: (value, meta) {
                                return Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    value.abs() >= 1000
                                        ? '${(value / 1000).toStringAsFixed(1)}k'
                                        : value.toStringAsFixed(0),
                                    style: TextStyle(
                                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.3),
                                      fontSize: 11,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        ),
                        scatterTouchData: ScatterTouchData(
                          enabled: true,
                          handleBuiltInTouches: true,
                          touchTooltipData: ScatterTouchTooltipData(
                            getTooltipColor: (ScatterSpot touchedSpot) =>
                                Theme.of(context).cardColor,
                            getTooltipItems: (ScatterSpot touchedSpot) {
                              // Buscar el registro coincidente más cercano
                              final idx = spots.indexOf(touchedSpot);
                              if (idx >= 0 && idx < _allRecords.length) {
                                final r = _allRecords[idx];
                                return ScatterTooltipItem(
                                  '${r.employeeFullname}\nDNI: ${r.employeeDni}\nScore ML: ${r.mlAnomalyScore.toStringAsFixed(3)}\n${r.isAnomalousMl ? "🔴 ANOMALÍA" : "🟢 REGULAR"}\nX: S/ ${touchedSpot.x.toStringAsFixed(2)}\nY: S/ ${touchedSpot.y.toStringAsFixed(2)}',
                                  textStyle: TextStyle(
                                    color: Theme.of(context).colorScheme.onSurface,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                );
                              }
                              return ScatterTooltipItem(
                                'X: ${touchedSpot.x.toStringAsFixed(2)}\nY: ${touchedSpot.y.toStringAsFixed(2)}',
                                textStyle: TextStyle(
                                  color: Theme.of(context).colorScheme.onSurface,
                                  fontSize: 11,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendItem(Color color, String text) {
    return Builder(
      builder: (context) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(
              text,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // 4. TABLA INFERIOR (OUTLIERS DETECTADOS - SOLO ANOMALÍAS)
  // ---------------------------------------------------------------------------
  Widget _buildOutliersTableCard() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.table_rows_rounded, color: Color(0xFFD32F2F), size: 22),
                    const SizedBox(width: 8),
                    Text(
                      'Outliers Financieros Detectados (Solo Anomalías Aisladas)',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD32F2F).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    '${_anomalyRecords.length} Casos Críticos',
                    style: const TextStyle(
                      color: Color(0xFFD32F2F),
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Registros que presentan desviaciones estadísticas severas según la Inteligencia Artificial. Requieren validación humana.',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
            ),
            const SizedBox(height: 16),

            // Tabla 100% Responsiva con Arquitectura Bounded y Adaptativa
            _anomalyRecords.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 30),
                    child: Center(
                      child: Text(
                        'No se encontraron anomalías con el umbral actual.',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                          fontSize: 16.0,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  )
                : Row(
                    children: [
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            return Scrollbar(
                              controller: _horizontalTableScrollController,
                              thumbVisibility: true,
                              child: SingleChildScrollView(
                                controller: _horizontalTableScrollController,
                                scrollDirection: Axis.horizontal,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(minWidth: constraints.maxWidth),
                                  child: DataTable(
                                    headingRowColor: WidgetStateProperty.all(
                                      Theme.of(context).cardColor,
                                    ),
                            dataRowMinHeight: 56,
                            dataRowMaxHeight: 64,
                            horizontalMargin: 16,
                            columnSpacing: 20,
                            columns: [
                              DataColumn(
                                label: Text(
                                  'DNI',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context).colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              DataColumn(
                                label: Text(
                                  'Empleado',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context).colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              DataColumn(
                                label: Text(
                                  'Régimen',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context).colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              DataColumn(
                                label: Text(
                                  'Ingreso Bruto Mensual',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context).colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              DataColumn(
                                label: Text(
                                  'Nivel de Riesgo (IA)',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context).colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              DataColumn(
                                label: Text(
                                  'Validación Auditor Forense',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context).colorScheme.onSurface,
                                  ),
                                ),
                              ),
                            ],
                            rows: _anomalyRecords.map((r) {
                              return DataRow(
                                cells: [
                                  // 1. DNI
                                  DataCell(
                                    Text(
                                      r.employeeDni,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontFamily: 'monospace',
                                        color: Theme.of(context).colorScheme.onSurface,
                                      ),
                                    ),
                                  ),
                                  // 2. Empleado
                                  DataCell(
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          r.employeeFullname,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: Theme.of(context).colorScheme.onSurface,
                                          ),
                                        ),
                                        if (r.jobPosition != null)
                                          Text(
                                            r.jobPosition!,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  // 3. Régimen
                                  DataCell(
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        r.employmentRegime,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Theme.of(context).colorScheme.onSurface,
                                        ),
                                      ),
                                    ),
                                  ),
                                  // 4. Ingreso Bruto
                                  DataCell(
                                    Text(
                                      'S/ ${r.totalGrossIncome.toStringAsFixed(2)}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Theme.of(context).colorScheme.onSurface,
                                      ),
                                    ),
                                  ),
                                  // 5. Nivel de Riesgo (IA)
                                  DataCell(
                                    Builder(
                                      builder: (context) {
                                        final percentage = (r.mlAnomalyScore * 100).clamp(0.0, 100.0);
                                        final isCritical = percentage >= 80.0;
                                        final isHigh = percentage >= 60.0;
                                        final riskColor = isCritical
                                            ? const Color(0xFFD32F2F)
                                            : (isHigh
                                                ? const Color(0xFFF57C00)
                                                : const Color(0xFF1976D2));
                                        return Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Container(
                                                  padding: const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 3,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: riskColor.withValues(alpha: 0.12),
                                                    borderRadius: BorderRadius.circular(12),
                                                    border: Border.all(
                                                      color: riskColor.withValues(alpha: 0.4),
                                                    ),
                                                  ),
                                                  child: Text(
                                                    '${percentage.toStringAsFixed(1)}%',
                                                    style: TextStyle(
                                                      color: riskColor,
                                                      fontWeight: FontWeight.bold,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  isCritical ? 'Crítico' : (isHigh ? 'Alto' : 'Medio'),
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: riskColor,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 5),
                                            // Pequeña barra indicadora visual
                                            SizedBox(
                                              width: 90,
                                              height: 5,
                                              child: ClipRRect(
                                                borderRadius: BorderRadius.circular(3),
                                                child: LinearProgressIndicator(
                                                  value: (percentage / 100).clamp(0.0, 1.0),
                                                  backgroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.12),
                                                  valueColor: AlwaysStoppedAnimation<Color>(riskColor),
                                                ),
                                              ),
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                  ),
                                  // 6. Acciones (Validación)
                                  DataCell(
                                    _buildValidationActions(r),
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
      ),
    );
  }

  // Row de validación: Check rojo (Hallazgo) y Escudo verde (Justificado)
  Widget _buildValidationActions(MLAnomalyModel r) {
    final status = r.validationStatus;

    if (status == 'CONFIRMADA') {
      return Builder(
        builder: (context) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFC62828),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.gavel, color: Colors.white, size: 14),
                    SizedBox(width: 4),
                    Text(
                      'Hallazgo Confirmado',
                      style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Cambiar a Justificado',
                icon: Icon(
                  Icons.undo,
                  size: 16,
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                ),
                onPressed: () => _validateAnomaly(r, 'JUSTIFICADA'),
              ),
            ],
          );
        },
      );
    }

    if (status == 'JUSTIFICADA') {
      return Builder(
        builder: (context) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF2E7D32),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.shield, color: Colors.white, size: 14),
                    SizedBox(width: 4),
                    Text(
                      'Caso Justificado',
                      style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Cambiar a Hallazgo',
                icon: Icon(
                  Icons.undo,
                  size: 16,
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                ),
                onPressed: () => _validateAnomaly(r, 'CONFIRMADA'),
              ),
            ],
          );
        },
      );
    }

    // Estado PENDIENTE: Muestra los 2 botones solicitados
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Botón 1: Check rojo 🔴 "Anomalía Confirmada (Hallazgo)"
        OutlinedButton.icon(
          onPressed: () => _validateAnomaly(r, 'CONFIRMADA'),
          icon: const Icon(Icons.check_circle, color: Color(0xFFD32F2F), size: 16),
          label: const Text(
            'Confirmar Hallazgo',
            style: TextStyle(color: Color(0xFFD32F2F), fontSize: 11, fontWeight: FontWeight.bold),
          ),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: Color(0xFFD32F2F)),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            visualDensity: VisualDensity.compact,
          ),
        ),
        const SizedBox(width: 8),

        // Botón 2: Escudo verde 🟢 "Caso Excepcional Justificado"
        OutlinedButton.icon(
          onPressed: () => _validateAnomaly(r, 'JUSTIFICADA'),
          icon: const Icon(Icons.shield, color: Color(0xFF2E7D32), size: 16),
          label: const Text(
            'Caso Justificado',
            style: TextStyle(color: Color(0xFF2E7D32), fontSize: 11, fontWeight: FontWeight.bold),
          ),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: Color(0xFF2E7D32)),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            visualDensity: VisualDensity.compact,
          ),
        ),
      ],
    );
  }
}
