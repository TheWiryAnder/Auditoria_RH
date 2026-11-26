import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/config/api_config.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_theme.dart';
import '../../models/risk_model.dart';
import '../../services/auth_service.dart';
import '../../services/audit_session_provider.dart';

/// Módulo 7: Evaluación Inteligente de Riesgos (ISO 31000)
/// Plataforma de Auditoría Interna de RRHH
/// Municipalidad Distrital de Nueva Cajamarca (MDNC)
class RiskEvaluationScreen extends StatefulWidget {
  final bool autoFetch;
  final List<RiskModel>? initialRisks;

  const RiskEvaluationScreen({
    super.key,
    this.autoFetch = true,
    this.initialRisks,
  });

  @override
  State<RiskEvaluationScreen> createState() => _RiskEvaluationScreenState();
}

class _RiskEvaluationScreenState extends State<RiskEvaluationScreen> {
  static const String _apiBaseUrl = '${ApiConfig.apiV1}/risks';

  bool _isLoading = true;
  String? _errorMessage;

  List<RiskModel> _allRisks = [];
  List<RiskModel> _filteredRisks = [];

  // Filtro activo del cuadrante en la Matriz ISO 31000 (probabilidad, impacto)
  int? _selectedProbFilter;
  int? _selectedImpactFilter;

  // Filtro de texto y nivel
  final TextEditingController _searchController = TextEditingController();
  String _selectedLevelFilter = 'Todos';

  final ScrollController _horizontalScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    if (widget.initialRisks != null) {
      _allRisks = List.from(widget.initialRisks!);
      _applyFilters();
      _isLoading = false;
    } else if (widget.autoFetch) {
      _fetchRisks();
    } else {
      _isLoading = false;
    }
  }

  @override
  void didUpdateWidget(covariant RiskEvaluationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.autoFetch && widget.initialRisks == null) {
      _fetchRisks();
    }
  }

  /// Función pública para recarga limpia de datos desde la API (Módulo 7)
  Future<void> fetchData() async {
    await _fetchRisks();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _horizontalScrollController.dispose();
    super.dispose();
  }

  /// Aplica los filtros de búsqueda, nivel y cuadrante ISO 31000
  void _applyFilters() {
    final query = _searchController.text.trim().toLowerCase();

    setState(() {
      _filteredRisks = _allRisks.where((risk) {
        // Filtro por cuadrante (Probabilidad x Impacto)
        if (_selectedProbFilter != null && risk.riskProbability != _selectedProbFilter) {
          return false;
        }
        if (_selectedImpactFilter != null && risk.riskImpact != _selectedImpactFilter) {
          return false;
        }

        // Filtro por nivel de riesgo
        if (_selectedLevelFilter != 'Todos') {
          if (risk.riskLevel.toLowerCase() != _selectedLevelFilter.toLowerCase()) {
            return false;
          }
        }

        // Filtro por texto de búsqueda
        if (query.isNotEmpty) {
          final matchCode = risk.findingCode.toLowerCase().contains(query);
          final matchEmp = risk.employeeFullname.toLowerCase().contains(query);
          final matchDni = (risk.employeeDni ?? '').toLowerCase().contains(query);
          final matchCond = risk.conditionText.toLowerCase().contains(query);
          final matchCrit = risk.criteriaText.toLowerCase().contains(query);
          final matchStrat = risk.responseStrategy.toLowerCase().contains(query);
          if (!matchCode && !matchEmp && !matchDni && !matchCond && !matchCrit && !matchStrat) {
            return false;
          }
        }

        return true;
      }).toList();
    });
  }

  /// Consume el endpoint GET /api/v1/risks protegido con JWT
  Future<void> _fetchRisks() async {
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
            content: Text('Sesión no autenticada. Inicie sesión para ver la evaluación de riesgos.'),
            backgroundColor: Color(0xFFD32F2F),
          ),
        );
        return;
      }

      final activeAuditId = AuditSessionProvider.instance.activeAuditId;
      final url = (activeAuditId != null && activeAuditId.isNotEmpty)
          ? Uri.parse('$_apiBaseUrl?audit_id=$activeAuditId')
          : Uri.parse(_apiBaseUrl);
          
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
        List<dynamic> list = [];
        if (decoded is List) {
          list = decoded;
        }

        final parsedRisks = list.map((item) => RiskModel.fromJson(item)).toList();

        setState(() {
          _allRisks = parsedRisks;
          _isLoading = false;
        });
        _applyFilters();
      } else {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Error del servidor (${response.statusCode}): ${response.body}';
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

  /// Selección o deselección de un cuadrante en la matriz ISO 31000
  void _toggleQuadrantFilter(int prob, int impact) {
    setState(() {
      if (_selectedProbFilter == prob && _selectedImpactFilter == impact) {
        _selectedProbFilter = null;
        _selectedImpactFilter = null;
      } else {
        _selectedProbFilter = prob;
        _selectedImpactFilter = impact;
      }
    });
    _applyFilters();
  }

  /// Limpia el filtro del cuadrante
  void _clearQuadrantFilter() {
    setState(() {
      _selectedProbFilter = null;
      _selectedImpactFilter = null;
    });
    _applyFilters();
  }

  // Cálculos de KPIs Corporativos
  int get _totalFindings => _allRisks.length;

  int get _criticalRisksCount => _allRisks.where((r) => r.isCritical).length;

  double get _totalFinancialExposure =>
      _allRisks.fold(0.0, (acc, r) => acc + r.financialExposure);

  String get _formattedTotalExposure {
    final parts = _totalFinancialExposure.toStringAsFixed(2).split('.');
    final intPart = parts[0];
    final decPart = parts[1];
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    final formattedInt = intPart.replaceAllMapped(reg, (Match m) => '${m[1]},');
    return 'S/ $formattedInt.$decPart';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : const Color(0xFFF4F6F9),
      body: _isLoading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text(
                    'Cargando Matriz de Riesgos ISO 31000...',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: _fetchRisks,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Cabecera institucional
                    _buildHeader(colorScheme, isDark),
                    const SizedBox(height: 20),

                    if (_errorMessage != null) ...[
                      _buildErrorBanner(isDark),
                      const SizedBox(height: 20),
                    ],

                    // KPIs Corporativos (Row)
                    _buildKpiSection(colorScheme, isDark),
                    const SizedBox(height: 24),

                    // Matriz de Calor Interactiva (Heatmap ISO 31000 5x5)
                    _buildHeatmapCard(colorScheme, isDark),
                    const SizedBox(height: 24),

                    // Tabla Central (Responsiva y con Scroll)
                    _buildCentralTableCard(colorScheme, isDark),
                  ],
                ),
              ),
            ),
    );
  }

  /// Cabecera del módulo con título, subtítulo institucional y botón de Calculadora Forense
  Widget _buildHeader(ColorScheme colorScheme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 14,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: isDark ? 0.25 : 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.shield_outlined,
                  color: colorScheme.primary,
                  size: 30,
                ),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Módulo 7: Evaluación Inteligente de Riesgos',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Matriz cuantitativa y cualitativa ISO 31000 conectada a PostgreSQL | MDNC',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                ],
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    _errorMessage = null;
                    _selectedProbFilter = null;
                    _selectedImpactFilter = null;
                  });
                  _fetchRisks();
                },
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Actualizar'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: () => _showNewRiskDialog(context),
                icon: const Icon(Icons.calculate_outlined, size: 20),
                label: const Text('Calculadora Forense (Nuevo Riesgo)'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2E7D32),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  elevation: 2,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Banner de alerta para errores de red o servidor
  Widget _buildErrorBanner(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFD32F2F).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFD32F2F).withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFD32F2F), size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _errorMessage!,
              style: const TextStyle(color: Color(0xFFD32F2F), fontSize: 13),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18, color: Color(0xFFD32F2F)),
            onPressed: () => setState(() => _errorMessage = null),
          ),
        ],
      ),
    );
  }

  /// KPIs Corporativos en Row / Wrap: Total Hallazgos, Riesgos Críticos, Exposición Económica Total
  Widget _buildKpiSection(ColorScheme colorScheme, bool isDark) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = constraints.maxWidth < 800
            ? constraints.maxWidth
            : (constraints.maxWidth - 32) / 3;

        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            // KPI 1: Total de Hallazgos
            SizedBox(
              width: cardWidth,
              child: _buildKpiCard(
                title: 'Total de Hallazgos',
                value: '$_totalFindings',
                subtitle: 'Hallazgos forenses y normativos',
                icon: Icons.fact_check_outlined,
                accentColor: const Color(0xFF003366),
                isDark: isDark,
              ),
            ),

            // KPI 2: Riesgos Críticos (Nivel "Crítico")
            SizedBox(
              width: cardWidth,
              child: _buildKpiCard(
                title: 'Riesgos Críticos',
                value: '$_criticalRisksCount',
                subtitle: 'Score ≥ 20 (Acción prioritaria)',
                icon: Icons.warning_amber_rounded,
                accentColor: const Color(0xFFD32F2F),
                isDark: isDark,
              ),
            ),

            // KPI 3: Exposición Económica Total
            SizedBox(
              width: cardWidth,
              child: _buildKpiCard(
                title: 'Exposición Económica Total',
                value: _formattedTotalExposure,
                subtitle: 'Sumatoria financial_exposure',
                icon: Icons.monetization_on_outlined,
                accentColor: const Color(0xFF2E7D32),
                isDark: isDark,
              ),
            ),
          ],
        );
      },
    );
  }

  /// Tarjeta KPI individual con microestilos y accesibilidad
  Widget _buildKpiCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: isDark ? 0.2 : 0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: accentColor, size: 28),
          ),
          const SizedBox(width: 16),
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
                    color: isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.grey.shade500 : const Color(0xFF94A3B8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Matriz de Calor Interactiva (Heatmap ISO 31000: 5x5)
  /// Degradado desde Verde (abajo-izquierda 1x1) a Rojo (arriba-derecha 5x5)
  Widget _buildHeatmapCard(ColorScheme colorScheme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFE2E8F0),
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
          // Título y Leyenda de la Matriz
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.grid_on_rounded, color: colorScheme.primary, size: 22),
                  const SizedBox(width: 10),
                  Text(
                    'Matriz de Calor Interactiva (Heatmap ISO 31000)',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '5x5',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
              // Leyenda de Nivel ISO 31000
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildLegendItem('Bajo (1-5)', const Color(0xFF4CAF50)),
                  const SizedBox(width: 12),
                  _buildLegendItem('Medio (6-10)', const Color(0xFFFBC02D)),
                  const SizedBox(width: 12),
                  _buildLegendItem('Alto (12-16)', const Color(0xFFFB8C00)),
                  const SizedBox(width: 12),
                  _buildLegendItem('Crítico (20-25)', const Color(0xFFE53935)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Haga clic en cualquier cuadrante para filtrar la tabla inferior por combinación exacta de Probabilidad e Impacto.',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontWeight: FontWeight.w500,
                ),
          ),
          const SizedBox(height: 16),

          // Banner de filtro activo de cuadrante
          if (_selectedProbFilter != null && _selectedImpactFilter != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF003366).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF003366).withValues(alpha: 0.2)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.filter_alt, size: 18, color: Color(0xFF003366)),
                      const SizedBox(width: 8),
                      Text(
                        'Filtro de Matriz Activo: Probabilidad $_selectedProbFilter × Impacto $_selectedImpactFilter (Score: ${_selectedProbFilter! * _selectedImpactFilter!}) — ${_filteredRisks.length} hallazgo(s)',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF003366),
                        ),
                      ),
                    ],
                  ),
                  TextButton.icon(
                    onPressed: _clearQuadrantFilter,
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text('Limpiar filtro'),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFD32F2F),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Visualización Responsiva de la Matriz 5x5
          LayoutBuilder(
            builder: (context, constraints) {
              final contentWidth = constraints.maxWidth > 650 ? constraints.maxWidth : 650.0;
              final cellWidth = (contentWidth - 146) / 5;

              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: contentWidth,
                  child: _buildHeatmapGrid(isDark, cellWidth),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  /// Construye la leyenda de colores de la matriz
  Widget _buildLegendItem(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  /// Cuadrícula 5x5: Impacto (5 a 1 en vertical) vs Probabilidad (1 a 5 en horizontal)
  Widget _buildHeatmapGrid(bool isDark, double cellWidth) {
    const impactLabels = [
      '5. Catastrófico',
      '4. Mayor',
      '3. Moderado',
      '2. Menor',
      '1. Insignificante',
    ];

    const probLabels = [
      '1. Raro',
      '2. Improbable',
      '3. Posible',
      '4. Probable',
      '5. Frecuente',
    ];

    return Column(
      children: [
        // Filas de la matriz (Impacto 5 hacia abajo hasta 1)
        for (int i = 5; i >= 1; i--)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                // Etiqueta vertical del eje Y (Impacto)
                SizedBox(
                  width: 130,
                  child: Text(
                    impactLabels[5 - i],
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.grey.shade300 : const Color(0xFF334155),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // 5 celdas de probabilidad (1 a 5)
                for (int p = 1; p <= 5; p++)
                  _buildHeatmapCell(p: p, i: i, isDark: isDark, cellWidth: cellWidth),
              ],
            ),
          ),

        const SizedBox(height: 8),

        // Cabecera horizontal del eje X (Probabilidad)
        Row(
          children: [
            const SizedBox(width: 142), // Espacio del label del eje Y
            for (int p = 1; p <= 5; p++)
              SizedBox(
                width: cellWidth,
                child: Center(
                  child: Text(
                    probLabels[p - 1],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.grey.shade300 : const Color(0xFF334155),
                    ),
                  ),
                ),
              ),
          ],
        ),

        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Eje Horizontal: Probabilidad de Ocurrencia (ISO 31000)',
              style: TextStyle(
                fontSize: 11,
                fontStyle: FontStyle.italic,
                color: isDark ? Colors.grey.shade500 : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Celda individual del cuadrante en la Matriz ISO 31000
  Widget _buildHeatmapCell({required int p, required int i, required bool isDark, required double cellWidth}) {
    final score = p * i;
    final isSelected = (_selectedProbFilter == p && _selectedImpactFilter == i);

    // Contar cuántos riesgos caen en esta celda
    final cellRisks = _allRisks.where((r) => r.riskProbability == p && r.riskImpact == i).toList();
    final count = cellRisks.length;

    // Color de celda según degradado ISO 31000:
    // Verde abajo-izquierda (1x1 = 1) -> Rojo arriba-derecha (5x5 = 25)
    final Color cellColor = _getHeatmapColor(score, isDark);

    return SizedBox(
      width: cellWidth,
      child: Tooltip(
        message: 'Probabilidad $p × Impacto $i\nScore: $score (${_getRiskLevelName(score)})\nHallazgos registrados: $count',
        child: InkWell(
          onTap: () => _toggleQuadrantFilter(p, i),
          borderRadius: BorderRadius.circular(8),
          child: Container(
            height: 52,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: isSelected
                  ? cellColor.withValues(alpha: 0.95)
                  : cellColor.withValues(alpha: isDark ? 0.75 : 0.85),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isSelected
                    ? (isDark ? Colors.white : const Color(0xFF003366))
                    : Colors.white.withValues(alpha: 0.3),
                width: isSelected ? 3 : 1,
              ),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 6,
                        spreadRadius: 1,
                      )
                    ]
                  : null,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Score de la celda
                Text(
                  '$score',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    shadows: [
                      Shadow(
                        blurRadius: 2,
                        color: Colors.black45,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
                // Badge con contador de hallazgos si hay
                if (count > 0)
                  Positioned(
                    top: 4,
                    right: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 3,
                          ),
                        ],
                      ),
                      child: Text(
                        '$count',
                        style: const TextStyle(
                          color: Color(0xFF003366),
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Retorna el color del degradado según el score cuantitativo (1 a 25)
  Color _getHeatmapColor(int score, bool isDark) {
    if (score >= 20) {
      // Nivel Crítico (Rojo)
      return const Color(0xFFD32F2F);
    } else if (score >= 12) {
      // Nivel Alto (Naranja)
      return const Color(0xFFF57C00);
    } else if (score >= 6) {
      // Nivel Medio (Ámbar / Amarillo)
      return const Color(0xFFFBC02D);
    } else {
      // Nivel Bajo (Verde)
      return const Color(0xFF388E3C);
    }
  }

  /// Nombre del nivel según el score
  String _getRiskLevelName(int score) {
    if (score >= 20) return 'Crítico';
    if (score >= 12) return 'Alto';
    if (score >= 6) return 'Medio';
    return 'Bajo';
  }

  /// Tabla Central (Responsiva y con Scroll)
  /// Columnas: Código, Empleado, Prob/Impacto, Nivel de Riesgo (Chips rojo/amarillo/verde), Exposición (Dinero), Estrategia.
  Widget _buildCentralTableCard(ColorScheme colorScheme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFE2E8F0),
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Cabecera de la tabla con búsqueda y filtro de severidad
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.table_chart_rounded, color: colorScheme.primary, size: 22),
                  const SizedBox(width: 10),
                  Text(
                    'Registro Consolidado de Hallazgos y Riesgos (${_filteredRisks.length})',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // Filtro por Nivel
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade400),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedLevelFilter,
                        items: const [
                          DropdownMenuItem(value: 'Todos', child: Text('Nivel: Todos')),
                          DropdownMenuItem(value: 'Crítico', child: Text('Nivel: Crítico')),
                          DropdownMenuItem(value: 'Alto', child: Text('Nivel: Alto')),
                          DropdownMenuItem(value: 'Medio', child: Text('Nivel: Medio')),
                          DropdownMenuItem(value: 'Bajo', child: Text('Nivel: Bajo')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _selectedLevelFilter = val);
                            _applyFilters();
                          }
                        },
                      ),
                    ),
                  ),
                  // Búsqueda por texto
                  SizedBox(
                    width: 220,
                    height: 40,
                    child: TextField(
                      controller: _searchController,
                      onChanged: (_) => _applyFilters(),
                      decoration: InputDecoration(
                        hintText: 'Buscar código o empleado...',
                        prefixIcon: const Icon(Icons.search, size: 18),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 16),
                                onPressed: () {
                                  _searchController.clear();
                                  _applyFilters();
                                },
                              )
                            : null,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Tabla con scroll horizontal garantizado y respeto al ancho dinámico (Solución de Layout)
          _filteredRisks.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(Icons.search_off, size: 48, color: Colors.grey.shade400),
                        const SizedBox(height: 12),
                        Text(
                          'No se encontraron hallazgos con los filtros seleccionados.',
                          style: TextStyle(
                            fontSize: 14,
                            color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                          ),
                        ),
                        if (_selectedProbFilter != null || _selectedLevelFilter != 'Todos') ...[
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () {
                              _clearQuadrantFilter();
                              setState(() {
                                _selectedLevelFilter = 'Todos';
                                _searchController.clear();
                              });
                              _applyFilters();
                            },
                            child: const Text('Restablecer todos los filtros'),
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    return SizedBox(
                      width: constraints.maxWidth,
                      child: Scrollbar(
                        controller: _horizontalScrollController,
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          controller: _horizontalScrollController,
                          scrollDirection: Axis.horizontal,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minWidth: constraints.maxWidth),
                            child: DataTable(
                              headingRowColor: WidgetStateProperty.all(
                                isDark ? const Color(0xFF252525) : const Color(0xFFF8FAFC),
                              ),
                              dataRowMinHeight: 56,
                              dataRowMaxHeight: 68,
                              horizontalMargin: 16,
                              columnSpacing: 22,
                              columns: const [
                                DataColumn(
                                  label: Text(
                                    'Código',
                                    style: TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'Empleado',
                                    style: TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'Prob / Impacto',
                                    style: TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'Nivel de Riesgo',
                                    style: TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'Exposición (Dinero)',
                                    style: TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'Estrategia',
                                    style: TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'Acciones',
                                    style: TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                              rows: _filteredRisks.map((risk) {
                                return DataRow(
                                  cells: [
                                    // Código
                                    DataCell(
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF003366).withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          risk.findingCode,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF003366),
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ),
                                    // Empleado
                                    DataCell(
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            risk.employeeFullname,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13,
                                            ),
                                          ),
                                          if (risk.employeeDni != null)
                                            Text(
                                              'DNI: ${risk.employeeDni}${risk.employmentRegime != null ? " • Régimen ${risk.employmentRegime}" : ""}',
                                              style: TextStyle(
                                                color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                                                fontSize: 11,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    // Prob / Impacto
                                    DataCell(
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'P: ${risk.riskProbability} × I: ${risk.riskImpact}',
                                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: _getHeatmapColor(risk.riskScore, isDark).withValues(alpha: 0.15),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              '${risk.riskScore}',
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: _getHeatmapColor(risk.riskScore, isDark),
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    // Nivel de Riesgo (Chips rojo/amarillo/verde)
                                    DataCell(
                                      _buildRiskLevelChip(risk, isDark),
                                    ),
                                    // Exposición (Dinero)
                                    DataCell(
                                      Text(
                                        risk.formattedExposure,
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: risk.financialExposure > 0
                                              ? (isDark ? const Color(0xFF81C784) : const Color(0xFF2E7D32))
                                              : (isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    // Estrategia
                                    DataCell(
                                      _buildStrategyChip(risk.responseStrategy, isDark),
                                    ),
                                    // Acciones
                                    DataCell(
                                      IconButton(
                                        icon: const Icon(Icons.visibility_outlined, size: 20),
                                        tooltip: 'Ver detalle forense ISO 31000',
                                        onPressed: () => _openRiskCalculatorModal(context, risk),
                                      ),
                                    ),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ],
      ),
    );
  }

  /// Chip para el nivel de riesgo con semaforización ISO 31000
  Widget _buildRiskLevelChip(RiskModel risk, bool isDark) {
    Color bg;
    Color fg;

    if (risk.isCritical) {
      bg = const Color(0xFFD32F2F).withValues(alpha: isDark ? 0.25 : 0.12);
      fg = const Color(0xFFD32F2F);
    } else if (risk.isHigh) {
      bg = const Color(0xFFF57C00).withValues(alpha: isDark ? 0.25 : 0.12);
      fg = const Color(0xFFF57C00);
    } else if (risk.isMedium) {
      bg = const Color(0xFFFBC02D).withValues(alpha: isDark ? 0.25 : 0.18);
      fg = isDark ? const Color(0xFFFFD54F) : const Color(0xFFB78103);
    } else {
      bg = const Color(0xFF388E3C).withValues(alpha: isDark ? 0.25 : 0.12);
      fg = const Color(0xFF388E3C);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fg.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: fg,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            risk.riskLevel,
            style: TextStyle(
              color: fg,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  /// Chip para la estrategia de respuesta al riesgo
  Widget _buildStrategyChip(String strategy, bool isDark) {
    Color bg = const Color(0xFF003366).withValues(alpha: isDark ? 0.2 : 0.08);
    Color fg = isDark ? const Color(0xFF90CAF9) : const Color(0xFF003366);

    final stratUpper = strategy.toUpperCase();
    if (stratUpper.contains('MITIG')) {
      bg = const Color(0xFF1976D2).withValues(alpha: isDark ? 0.25 : 0.12);
      fg = const Color(0xFF1976D2);
    } else if (stratUpper.contains('EVIT')) {
      bg = const Color(0xFF7B1FA2).withValues(alpha: isDark ? 0.25 : 0.12);
      fg = const Color(0xFF7B1FA2);
    } else if (stratUpper.contains('TRANSF')) {
      bg = const Color(0xFF00796B).withValues(alpha: isDark ? 0.25 : 0.12);
      fg = const Color(0xFF00796B);
    } else if (stratUpper.contains('ACEPT')) {
      bg = const Color(0xFF689F38).withValues(alpha: isDark ? 0.25 : 0.12);
      fg = const Color(0xFF689F38);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        strategy,
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }

  /// Detalle Forense e Interactivo del Hallazgo en Diálogo (Calculadora)
  void _openRiskCalculatorModal(BuildContext context, RiskModel risk) {
    double currentProb = (risk.riskProbability).toDouble();
    double currentImpact = (risk.riskImpact).toDouble();
    bool isSaving = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            int score = (currentProb * currentImpact).toInt();
            String nivelText = _getRiskLevelName(score);
            Color nivelColor = _getHeatmapColor(score, false);

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  const Icon(Icons.description_outlined, color: Color(0xFF003366)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Evaluar Hallazgo: ${risk.findingCode}',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 580,
                // Usamos un SingleChildScrollView por si la pantalla es pequeña
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 1. SECCIÓN INFORMATIVA ORIGINAL (Lo que te gustaba)
                      _buildDetailRow('Servidor Municipal:', '${risk.employeeFullname} (${risk.employeeDni ?? "S/N"})'),
                      _buildDetailRow('Exposición Financiera:', risk.formattedExposure),
                      _buildDetailRow('Estrategia Actual:', risk.responseStrategy),
                      const Divider(height: 20),
                      _buildDetailSection('1. Condición (Lo que es):', risk.conditionText),
                      const SizedBox(height: 10),
                      _buildDetailSection('2. Criterio (Lo que debe ser):', risk.criteriaText),
                      const SizedBox(height: 10),
                      _buildDetailSection('3. Causa (Origen):', risk.causeText ?? 'Bajo evaluación de control interno'),
                      const SizedBox(height: 10),
                      _buildDetailSection('4. Efecto (Consecuencia):', risk.effectText ?? 'Perjuicio económico potencial a la entidad'),
                      const Divider(height: 24),

                      // 2. NUEVA SECCIÓN: CALCULADORA ISO 31000
                      const Text('Evaluación Cuantitativa (ISO 31000)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF2E7D32))),
                      const SizedBox(height: 16),
                      Text('Probabilidad de Ocurrencia: ${currentProb.toInt()}', style: const TextStyle(fontWeight: FontWeight.w600)),
                      Slider(
                        value: currentProb,
                        min: 1,
                        max: 5,
                        divisions: 4,
                        activeColor: const Color(0xFF1976D2),
                        label: currentProb.toInt().toString(),
                        onChanged: (val) {
                          setModalState(() {
                            currentProb = val;
                          });
                        },
                      ),
                      const SizedBox(height: 10),

                      Text('Impacto Financiero/Legal: ${currentImpact.toInt()}', style: const TextStyle(fontWeight: FontWeight.w600)),
                      Slider(
                        value: currentImpact,
                        min: 1,
                        max: 5,
                        divisions: 4,
                        activeColor: const Color(0xFFE65100),
                        label: currentImpact.toInt().toString(),
                        onChanged: (val) {
                          setModalState(() {
                            currentImpact = val;
                          });
                        },
                      ),
                      const SizedBox(height: 16),

                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: nivelColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: nivelColor.withValues(alpha: 0.5)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Score Cuantitativo (P x I):', style: TextStyle(fontWeight: FontWeight.bold)),
                            Text(
                              '$score - $nivelText',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: nivelColor),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancelar', style: TextStyle(color: Colors.grey)),
                ),
                ElevatedButton.icon(
                  onPressed: isSaving
                      ? null
                      : () async {
                          setModalState(() => isSaving = true);
                          await _saveRiskEvaluation(
                            risk.id, 
                            currentProb.toInt(), 
                            currentImpact.toInt(),
                            nivelText,
                          );
                          if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                        },
                  icon: isSaving
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.save),
                  label: Text(isSaving ? 'Guardando...' : 'Guardar Evaluación ISO 31000'),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2E7D32), foregroundColor: Colors.white),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// Función para guardar los valores editados en el backend
  Future<void> _saveRiskEvaluation(String riskId, int prob, int impact, String nivel) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? await AuthService.getToken();

      // Aquí utilizamos la URL base de tu módulo (_apiBaseUrl) y le añadimos el ID del riesgo
      final url = Uri.parse('${ApiConfig.apiV1}/findings/$riskId/risk');
      
      final response = await http.patch(
        url,
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'risk_probability': prob,
          'risk_impact': impact,
          'risk_level': nivel,
        }),
      );

      if (response.statusCode == 200) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Riesgo actualizado con éxito.'), backgroundColor: Color(0xFF2E7D32)),
          );
          // Refrescamos toda la pantalla llamando a la función fetch original
          await _fetchRisks(); 
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error al guardar riesgo: ${response.body}'), backgroundColor: const Color(0xFFD32F2F)),
          );
        }
      }
    } catch (e) {
      debugPrint('Error de red al guardar la evaluación de riesgo: $e');
    }
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 180,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailSection(String title, String content) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF003366)),
        ),
        const SizedBox(height: 4),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.grey.withOpacity(0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(content, style: const TextStyle(fontSize: 13)),
        ),
      ],
    );
  }

  // =========================================================================
  // CALCULADORA FORENSE (MODAL DE NUEVO RIESGO - ISO 31000)
  // =========================================================================
  void _showNewRiskDialog(BuildContext context) {
    final formKey = GlobalKey<FormState>();

    final conditionCtrl = TextEditingController();
    final criteriaCtrl = TextEditingController();
    final causeCtrl = TextEditingController();
    final effectCtrl = TextEditingController();
    final exposureCtrl = TextEditingController(text: '0.00');

    double probVal = 3.0;
    double impactVal = 3.0;
    String selectedStrategy = 'Mitigar';
    bool isSubmitting = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final int currentScore = (probVal.round() * impactVal.round());
            final String currentLevel = _getRiskLevelName(currentScore);
            final Color currentScoreColor = _getHeatmapColor(currentScore, false);

            return Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Container(
                constraints: BoxConstraints(
                  maxWidth: 640,
                  maxHeight: MediaQuery.of(context).size.height * 0.9,
                ),
                padding: const EdgeInsets.all(24),
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Cabecera del modal
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFF2E7D32).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.calculate_outlined,
                                color: Color(0xFF2E7D32),
                                size: 26,
                              ),
                            ),
                            const SizedBox(width: 14),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Calculadora Forense ISO 31000',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF003366),
                                    ),
                                  ),
                                  Text(
                                    'Evaluación cuantitativa de probabilidad, impacto y exposición económica',
                                    style: TextStyle(fontSize: 12, color: Colors.grey),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => Navigator.pop(dialogCtx),
                            ),
                          ],
                        ),
                        const Divider(height: 24),

                        // Score Dinámico en Tiempo Real
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: currentScoreColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: currentScoreColor.withValues(alpha: 0.4)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Score Cuantitativo ISO 31000:',
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                    ),
                                    Text(
                                      'Probabilidad ${probVal.round()} × Impacto ${impactVal.round()} = $currentScore',
                                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                decoration: BoxDecoration(
                                  color: currentScoreColor,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  'Nivel: $currentLevel',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Dos Sliders (1 a 5) para Probabilidad e Impacto
                        Row(
                          children: [
                            // Slider Probabilidad (1 a 5)
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Expanded(
                                        child: Text(
                                          'Probabilidad (1 a 5):',
                                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                        ),
                                      ),
                                      Text(
                                        '${probVal.round()}',
                                        style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF003366)),
                                      ),
                                    ],
                                  ),
                                  Slider(
                                    value: probVal,
                                    min: 1.0,
                                    max: 5.0,
                                    divisions: 4,
                                    activeColor: currentScoreColor,
                                    label: '${probVal.round()}',
                                    onChanged: (val) {
                                      setModalState(() => probVal = val);
                                    },
                                  ),
                                  Center(
                                    child: Text(
                                      _getProbLabel(probVal.round()),
                                      style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 16),
                            // Slider Impacto (1 a 5)
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Expanded(
                                        child: Text(
                                          'Impacto (1 a 5):',
                                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                        ),
                                      ),
                                      Text(
                                        '${impactVal.round()}',
                                        style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF003366)),
                                      ),
                                    ],
                                  ),
                                  Slider(
                                    value: impactVal,
                                    min: 1.0,
                                    max: 5.0,
                                    divisions: 4,
                                    activeColor: currentScoreColor,
                                    label: '${impactVal.round()}',
                                    onChanged: (val) {
                                      setModalState(() => impactVal = val);
                                    },
                                  ),
                                  Center(
                                    child: Text(
                                      _getImpactLabel(impactVal.round()),
                                      style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Controles Financieros y Estratégicos
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Input Numérico para Exposición Financiera
                            Expanded(
                              flex: 3,
                              child: TextFormField(
                                controller: exposureCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: const InputDecoration(
                                  labelText: 'Impacto Económico Estimado (Exposición Financiera)',
                                  prefixText: 'S/ ',
                                  hintText: 'Ej. 1200.00',
                                  border: OutlineInputBorder(),
                                ),
                                validator: (val) {
                                  if (val == null || val.trim().isEmpty) {
                                    return 'Ingrese un monto';
                                  }
                                  final numVal = double.tryParse(val.replaceAll(',', ''));
                                  if (numVal == null || numVal < 0) {
                                    return 'Monto inválido';
                                  }
                                  return null;
                                },
                              ),
                            ),
                            const SizedBox(width: 14),
                            // Dropdown Estrategia de Respuesta
                            Expanded(
                              flex: 2,
                              child: DropdownButtonFormField<String>(
                                initialValue: selectedStrategy,
                                decoration: const InputDecoration(
                                  labelText: 'Estrategia de Respuesta',
                                  border: OutlineInputBorder(),
                                ),
                                items: const [
                                  DropdownMenuItem(value: 'Mitigar', child: Text('Mitigar')),
                                  DropdownMenuItem(value: 'Evitar', child: Text('Evitar')),
                                  DropdownMenuItem(value: 'Transferir', child: Text('Transferir')),
                                  DropdownMenuItem(value: 'Aceptar', child: Text('Aceptar')),
                                ],
                                onChanged: (val) {
                                  if (val != null) {
                                    setModalState(() => selectedStrategy = val);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // TextFields: Condición y Criterio
                        TextFormField(
                          controller: conditionCtrl,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Condición (Lo que es - Hecho observado)',
                            hintText: 'Ej. Pago indebido de S/ 1,500 en bonificaciones sin sustento...',
                            border: OutlineInputBorder(),
                          ),
                          validator: (val) =>
                              (val == null || val.trim().isEmpty) ? 'La condición es obligatoria' : null,
                        ),
                        const SizedBox(height: 12),

                        TextFormField(
                          controller: criteriaCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Criterio (Lo que debe ser - Norma o estándar legal)',
                            hintText: 'Ej. Directiva Interna N° 003-2026-MDNC / D.L. 1057',
                            border: OutlineInputBorder(),
                          ),
                          validator: (val) =>
                              (val == null || val.trim().isEmpty) ? 'El criterio normativo es obligatorio' : null,
                        ),
                        const SizedBox(height: 12),

                        // TextFields: Causa y Efecto
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: causeCtrl,
                                maxLines: 2,
                                decoration: const InputDecoration(
                                  labelText: 'Causa (Origen o falla de control)',
                                  hintText: 'Ej. Inadecuada segregación de funciones...',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextFormField(
                                controller: effectCtrl,
                                maxLines: 2,
                                decoration: const InputDecoration(
                                  labelText: 'Efecto (Consecuencia institucional)',
                                  hintText: 'Ej. Riesgo de perjuicio económico patrimonial...',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),

                        // Botones de acción del Modal
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: isSubmitting ? null : () => Navigator.pop(dialogCtx),
                              child: const Text('Cancelar'),
                            ),
                            const SizedBox(width: 12),
                            ElevatedButton.icon(
                              onPressed: isSubmitting
                                  ? null
                                  : () async {
                                      if (!formKey.currentState!.validate()) return;

                                      setModalState(() => isSubmitting = true);

                                      final expAmount =
                                          double.tryParse(exposureCtrl.text.replaceAll(',', '')) ?? 0.0;

                                      final scaffoldMessenger = ScaffoldMessenger.of(context);
                                      final success = await _submitNewRisk(
                                        prob: probVal.round(),
                                        impact: impactVal.round(),
                                        level: currentLevel,
                                        exposure: expAmount,
                                        strategy: selectedStrategy,
                                        condition: conditionCtrl.text.trim(),
                                        criteria: criteriaCtrl.text.trim(),
                                        cause: causeCtrl.text.trim(),
                                        effect: effectCtrl.text.trim(),
                                      );

                                      if (!mounted) return;
                                      setModalState(() => isSubmitting = false);
                                      if (success) {
                                        if (dialogCtx.mounted) {
                                          Navigator.pop(dialogCtx);
                                        }
                                        scaffoldMessenger.showSnackBar(
                                          const SnackBar(
                                            content: Text('Riesgo ISO 31000 registrado con éxito en PostgreSQL.'),
                                            backgroundColor: Color(0xFF2E7D32),
                                          ),
                                        );
                                        _fetchRisks();
                                      }
                                    },
                              icon: isSubmitting
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Icon(Icons.save_outlined, size: 20),
                              label: Text(isSubmitting ? 'Guardando...' : 'Guardar Hallazgo ISO 31000'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF2E7D32),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _getProbLabel(int p) {
    switch (p) {
      case 1:
        return '1: Raro (< 10%)';
      case 2:
        return '2: Improbable (10 - 30%)';
      case 3:
        return '3: Posible (31 - 60%)';
      case 4:
        return '4: Probable (61 - 85%)';
      case 5:
        return '5: Frecuente (> 85%)';
      default:
        return '';
    }
  }

  String _getImpactLabel(int i) {
    switch (i) {
      case 1:
        return '1: Insignificante';
      case 2:
        return '2: Menor';
      case 3:
        return '3: Moderado';
      case 4:
        return '4: Mayor';
      case 5:
        return '5: Catastrófico';
      default:
        return '';
    }
  }

  /// Envía la petición POST al backend para registrar un nuevo riesgo
  Future<bool> _submitNewRisk({
    required int prob,
    required int impact,
    required String level,
    required double exposure,
    required String strategy,
    required String condition,
    required String criteria,
    required String cause,
    required String effect,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? await AuthService.getToken();

      if (token == null || token.isEmpty) {
        if (!mounted) return false;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No hay sesión activa para registrar el riesgo.'),
            backgroundColor: Color(0xFFD32F2F),
          ),
        );
        return false;
      }

      final url = Uri.parse(_apiBaseUrl);
      final activeAuditId = AuditSessionProvider.instance.activeAuditId;
      final body = jsonEncode({
        if (activeAuditId != null && activeAuditId.isNotEmpty)
          'audit_id': activeAuditId,
        'finding_code': 'AUTO',
        'finding_type': 'Normativo',
        'risk_probability': prob,
        'risk_impact': impact,
        'risk_level': level,
        'financial_exposure': exposure,
        'response_strategy': strategy,
        'condition_text': condition,
        'criteria_text': criteria,
        'cause_text': cause.isNotEmpty ? cause : null,
        'effect_text': effect.isNotEmpty ? effect : null,
      });

      final response = await http.post(
        url,
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: body,
      );

      if (response.statusCode == 201 || response.statusCode == 200) {
        return true;
      } else {
        if (!mounted) return false;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al guardar riesgo (${response.statusCode}): ${response.body}'),
            backgroundColor: const Color(0xFFD32F2F),
          ),
        );
        return false;
      }
    } catch (e) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error de conexión: $e'),
          backgroundColor: const Color(0xFFD32F2F),
        ),
      );
      return false;
    }
  }
}
