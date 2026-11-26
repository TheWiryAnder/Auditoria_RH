import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/config/api_config.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../models/dashboard_model.dart';
import '../../services/auth_service.dart';
import '../../services/audit_session_provider.dart';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';


/// Módulo 8: Panel de Riesgo (Dashboard Ejecutivo)
/// Diseñado como un centro de mando gerencial interactivo de Business Intelligence (BI).
/// Cumple estrictamente con las reglas de theming adaptable y arquitectura Anti-Overflow.
class RiskDashboardScreen extends StatefulWidget {
  final bool autoFetch;
  final ExecutiveDashboardModel? initialData;

  const RiskDashboardScreen({
    super.key,
    this.autoFetch = true,
    this.initialData,
  });

  @override
  State<RiskDashboardScreen> createState() => _RiskDashboardScreenState();
}

class _RiskDashboardScreenState extends State<RiskDashboardScreen> {
  static const String _apiBaseUrl = '${ApiConfig.apiV1}/dashboard/executive';

  bool _isLoading = true;
  bool _isExportingPdf = false;
  String? _errorMessage;

  // Filtros interactivos
  String _selectedArea = 'Todas';
  int _selectedYear = 2026;

  final List<String> _areaOptions = [
    'Todas',
    'Recursos Humanos',
    'Gerencia de Obras',
    'Seguridad Ciudadana',
  ];

  final List<int> _yearOptions = [2025, 2026];

  // Datos consolidados del dashboard
  ExecutiveDashboardModel? _dashboardData;

  // Scroll controller para la tabla con Anti-Overflow
  final ScrollController _tableHorizontalScrollController = ScrollController();
  // Claves para capturar los gráficos en alta resolución para el PDF
  final GlobalKey _lineChartKey = GlobalKey();
  final GlobalKey _pieChartKey = GlobalKey();
  final GlobalKey _barChartKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.initialData != null) {
      _dashboardData = widget.initialData;
      _isLoading = false;
    } else if (widget.autoFetch) {
      _fetchDashboard();
    } else {
      _isLoading = false;
    }
  }

  @override
  void didUpdateWidget(covariant RiskDashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.autoFetch && widget.initialData == null) {
      _fetchDashboard();
    }
  }

  /// Función pública para recarga limpia de datos del dashboard desde la API (Módulo 8)
  Future<void> fetchData() async {
    await _fetchDashboard();
  }

  @override
  void dispose() {
    _tableHorizontalScrollController.dispose();
    super.dispose();
  }

  /// Consume el endpoint protegido por JWT con los Query Parameters seleccionados
  Future<void> _fetchDashboard() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final token = await AuthService.getToken();
      final activeAuditId = AuditSessionProvider.instance.activeAuditId;
      final uri = Uri.parse(_apiBaseUrl).replace(
        queryParameters: {
          'area': _selectedArea,
          'year': _selectedYear.toString(),
          if (activeAuditId != null && activeAuditId.isNotEmpty)
            'audit_id': activeAuditId,
        },
      );

      final headers = {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

      final response = await http.get(uri, headers: headers).timeout(
        const Duration(seconds: 12),
      );

      if (response.statusCode == 200) {
        final decoded = json.decode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        setState(() {
          _dashboardData = ExecutiveDashboardModel.fromJson(decoded);
          _isLoading = false;
        });
      } else {
        setState(() {
          _errorMessage = 'Error ${response.statusCode}: No se pudo cargar el panel ejecutivo.';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Error de conexión con el servidor: $e';
        _isLoading = false;
      });
    }
  }

  void _onAreaChanged(String? newArea) {
    if (newArea != null && newArea != _selectedArea) {
      setState(() {
        _selectedArea = newArea;
      });
      _fetchDashboard();
    }
  }

  void _onYearChanged(int? newYear) {
    if (newYear != null && newYear != _selectedYear) {
      setState(() {
        _selectedYear = newYear;
      });
      _fetchDashboard();
    }
  }

  /// Captura un widget (gráfico) como imagen PNG en alta resolución
  Future<Uint8List?> _captureChart(GlobalKey key) async {
    try {
      final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (e) {
      debugPrint('Error capturando gráfico: $e');
      return null;
    }
  }

  /// Helper para tarjetas KPI dentro del PDF
  pw.Widget _buildPdfKpiBox(String title, String value, String subtitle, PdfColor color) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          color: PdfColors.grey50,
          border: pw.Border.all(color: color, width: 1.2),
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(title, style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
            pw.SizedBox(height: 4),
            pw.Text(value, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: color)),
            pw.SizedBox(height: 2),
            pw.Text(subtitle, style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey600)),
          ],
        ),
      ),
    );
  }

  Future<void> _generarYDescargarPDF() async {
    if (_isExportingPdf) return;
    setState(() => _isExportingPdf = true);

    // Mostrar diálogo con círculo de carga verde institucional MDNC
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const PopScope(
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
                  color: Color(0xFF2E7D32), // Verde institucional MDNC
                  strokeWidth: 3.5,
                ),
                SizedBox(width: 20),
                Flexible(
                  child: Text(
                    'Generando Reporte Ejecutivo PDF...',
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
      // 0. Dejar que el diálogo se dibuje y el círculo empiece a girar antes de trabajar
      await Future.delayed(const Duration(milliseconds: 150));

      // 1. Capturar las 3 gráficas dando respiro al hilo visual para mantener el giro fluido
      final lineBytes = await _captureChart(_lineChartKey);
      await Future.delayed(const Duration(milliseconds: 50));

      final pieBytes = await _captureChart(_pieChartKey);
      await Future.delayed(const Duration(milliseconds: 50));

      final barBytes = await _captureChart(_barChartKey);
      await Future.delayed(const Duration(milliseconds: 50));

      // 2. Cargar el logo de la municipalidad (con fallback seguro si aún no se copia)
      Uint8List? logoBytes;
      try {
        final data = await rootBundle.load('assets/images/logo_mdnc.png');
        logoBytes = data.buffer.asUint8List();
      } catch (e) {
        debugPrint('Logo no encontrado en assets/images/logo_mdnc.png: $e');
      }

      final doc = pw.Document();
      final kpis = _dashboardData?.kpis ??
          const DashboardKpisModel(totalExposure: 0, activeFindings: 0, mitigationRate: 0);
      final fechaGeneracion = DateTime.now().toLocal().toString().split('.')[0];

      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          header: (pw.Context ctx) => pw.Column(
            children: [
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  if (logoBytes != null) ...[
                    pw.Image(pw.MemoryImage(logoBytes), width: 48, height: 48),
                    pw.SizedBox(width: 14),
                  ],
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'MUNICIPALIDAD DISTRITAL DE NUEVA CAJAMARCA',
                          style: pw.TextStyle(
                            fontSize: 13,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColor.fromHex('#003366'),
                          ),
                        ),
                        pw.Text(
                          'Órgano de Control Institucional (OCI) - Auditoría de Sistemas e IA',
                          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                        ),
                        pw.Text(
                          'Reporte Ejecutivo de Riesgos y Control Interno (ISO 31000)',
                          style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800),
                        ),
                      ],
                    ),
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: pw.BoxDecoration(
                      color: PdfColor.fromHex('#E8F5E9'),
                      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                      border: pw.Border.all(color: PdfColor.fromHex('#2E7D32'), width: 0.8),
                    ),
                    child: pw.Text(
                      'Área: $_selectedArea\nAño Fiscal: $_selectedYear',
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#1B5E20')),
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 8),
              pw.Divider(thickness: 1.5, color: PdfColor.fromHex('#003366')),
              pw.SizedBox(height: 10),
            ],
          ),
          footer: (pw.Context ctx) => pw.Column(
            children: [
              pw.Divider(color: PdfColors.grey400, thickness: 0.5),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Sistema Integral de Auditoría de Sistemas e Inteligencia Artificial - MDNC',
                    style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600),
                  ),
                  pw.Text(
                    'Página ${ctx.pageNumber} de ${ctx.pagesCount} | Generado el $fechaGeneracion',
                    style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600),
                  ),
                ],
              ),
            ],
          ),
          build: (pw.Context pdfContext) => [
            // 1. RESUMEN DE INDICADORES CLAVE (KPIs)
            pw.Text(
              '1. RESUMEN DE INDICADORES CLAVE (KPIs)',
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#003366')),
            ),
            pw.SizedBox(height: 8),
            pw.Row(
              children: [
                _buildPdfKpiBox(
                  'Exposición Financiera Activa',
                  'S/ ${_formatCurrency(kpis.totalExposure)}',
                  'Monto total en riesgo no subsanado',
                  PdfColor.fromHex('#D32F2F'),
                ),
                pw.SizedBox(width: 10),
                _buildPdfKpiBox(
                  'Hallazgos Activos',
                  '${kpis.activeFindings}',
                  'Alertas normativas y anomalías vigentes',
                  PdfColor.fromHex('#E65100'),
                ),
                pw.SizedBox(width: 10),
                _buildPdfKpiBox(
                  'Tasa de Subsanación',
                  '${kpis.mitigationRate.toStringAsFixed(1)}%',
                  'Efectividad en tratamiento y solución',
                  PdfColor.fromHex('#2E7D32'),
                ),
              ],
            ),
            pw.SizedBox(height: 18),

            // 2. GRÁFICA DE TENDENCIA TEMPORAL
            if (lineBytes != null) ...[
              pw.Text(
                '2. EVOLUCIÓN TEMPORAL DE EXPOSICIÓN FINANCIERA',
                style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#003366')),
              ),
              pw.SizedBox(height: 8),
              pw.Center(
                child: pw.Image(pw.MemoryImage(lineBytes), height: 175, fit: pw.BoxFit.contain),
              ),
              pw.SizedBox(height: 16),
            ],

            // 3. GRÁFICAS SECUNDARIAS (SEVERIDAD Y ORIGEN LADO A LADO)
            if (pieBytes != null || barBytes != null) ...[
              pw.Text(
                '3. ANÁLISIS DE SEVERIDAD Y ORIGEN DE HALLAZGOS',
                style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#003366')),
              ),
              pw.SizedBox(height: 8),
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (pieBytes != null)
                    pw.Expanded(
                      child: pw.Image(pw.MemoryImage(pieBytes), height: 160, fit: pw.BoxFit.contain),
                    ),
                  if (pieBytes != null && barBytes != null) pw.SizedBox(width: 12),
                  if (barBytes != null)
                    pw.Expanded(
                      child: pw.Image(pw.MemoryImage(barBytes), height: 160, fit: pw.BoxFit.contain),
                    ),
                ],
              ),
              pw.SizedBox(height: 18),
            ],

            // 4. TABLA TOP 5 RIESGOS ACTIVOS
            pw.Text(
              '4. TOP RIESGOS ACTIVOS PRIORITARIOS',
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#003366')),
            ),
            pw.SizedBox(height: 8),
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.6),
              headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#003366')),
              oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
              cellStyle: const pw.TextStyle(fontSize: 8),
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              columnWidths: {
                0: const pw.FlexColumnWidth(1.3),
                1: const pw.FlexColumnWidth(1.0),
                2: const pw.FlexColumnWidth(2.0),
                3: const pw.FlexColumnWidth(2.0),
                4: const pw.FlexColumnWidth(1.3),
                5: const pw.FlexColumnWidth(1.0),
              },
              headers: ['Código', 'Tipo', 'Empleado', 'Área', 'Exposición', 'Nivel'],
              data: (_dashboardData?.top5Risks ?? []).map((r) => [
                r.findingCode,
                r.findingType,
                r.employeeName,
                r.departmentArea,
                'S/ ${_formatCurrency(r.financialExposure)}',
                r.riskLevel,
              ]).toList(),
            ),
          ],
        ),
      );

      // Respiro antes de compilar el PDF final
      await Future.delayed(const Duration(milliseconds: 50));
      final pdfBytes = await doc.save();

      // Cerrar el diálogo de carga antes de abrir el visor de impresión
      if (mounted && Navigator.of(context, rootNavigator: true).canPop()) {
        Navigator.of(context, rootNavigator: true).pop();
      }

      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdfBytes,
        name: 'Reporte_Ejecutivo_Auditoria_${_selectedArea}_$_selectedYear.pdf',
      );
    } catch (e) {
      if (mounted && Navigator.of(context, rootNavigator: true).canPop()) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      debugPrint('Error al generar PDF: $e');
    } finally {
      if (mounted) {
        setState(() => _isExportingPdf = false);
      }
    }
  }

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
                      'Sincronizando analítica ejecutiva desde PostgreSQL...',
                      style: TextStyle(
                        fontSize: 16.0,
                        fontWeight: FontWeight.w500,
                        color: onSurface,
                      ),
                    ),
                  ],
                ),
              )
            : _errorMessage != null && _dashboardData == null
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
                              style: TextStyle(fontSize: 16.0, fontWeight: FontWeight.w500, color: onSurface),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: _fetchDashboard,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Reintentar conexión'),
                              style: ElevatedButton.styleFrom(backgroundColor: colorScheme.primary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : _buildDashboardContent(context),
      ),
    );
  }

  /// Construye la vista completa del panel gerencial
  Widget _buildDashboardContent(BuildContext context) {
    final data = _dashboardData ??
        const ExecutiveDashboardModel(
          kpis: DashboardKpisModel(totalExposure: 0, activeFindings: 0, mitigationRate: 0),
          trendData: [],
          riskDistribution: [],
          findingTypes: [],
          top5Risks: [],
        );

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Barra Superior de Filtros y Acción
          _buildTopFilterAndActionBar(context),
          const SizedBox(height: 20),

          // 2. Fila de KPIs Principales
          _buildKpisRow(context, data.kpis),
          const SizedBox(height: 24),

          // 3. Gráfico Principal de Tendencia Temporal (LineChart)
          _buildTrendLineChartCard(context, data.trendData),
          const SizedBox(height: 24),

          // 4. Gráficos Secundarios: Dona (Severidad) y Barras (IA vs Leyes)
          _buildSecondaryChartsRow(context, data.riskDistribution, data.findingTypes),
          const SizedBox(height: 24),

          // 5. Tabla Inferior: Top 5 Riesgos Activos con Arquitectura Anti-Overflow
          _buildTop5RisksTableCard(context, data.top5Risks),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  /// Barra superior de Filtro Área, Año Fiscal y Botón Exportar PDF
  Widget _buildTopFilterAndActionBar(BuildContext context) {
    final theme = Theme.of(context);
    final cardColor = theme.cardColor;
    final colorScheme = theme.colorScheme;
    final onSurface = colorScheme.onSurface;

    return Card(
      color: cardColor,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          children: [
            // Título y Subtítulo Informativo
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.dashboard_rounded, color: colorScheme.primary, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Panel de Riesgo (Dashboard Ejecutivo)',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Centro de mando gerencial y analítica de control interno bajo ISO 31000',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Selectores de Área y Año, Spacer() y botón Exportar Reporte PDF
            Row(
              children: [
                // Filtro Área
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colorScheme.outline.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.business_outlined, size: 18, color: colorScheme.primary),
                      const SizedBox(width: 8),
                      DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _selectedArea,
                          dropdownColor: cardColor,
                          icon: Icon(Icons.arrow_drop_down, color: colorScheme.primary),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: onSurface,
                          ),
                          onChanged: _onAreaChanged,
                          items: _areaOptions.map((area) {
                            return DropdownMenuItem<String>(
                              value: area,
                              child: Text(area),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),

                // Filtro Año Fiscal
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colorScheme.outline.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.calendar_today_outlined, size: 18, color: colorScheme.primary),
                      const SizedBox(width: 8),
                      DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          value: _selectedYear,
                          dropdownColor: cardColor,
                          icon: Icon(Icons.arrow_drop_down, color: colorScheme.primary),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: onSurface,
                          ),
                          onChanged: _onYearChanged,
                          items: _yearOptions.map((yr) {
                            return DropdownMenuItem<int>(
                              value: yr,
                              child: Text('Año $yr'),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                ),

                const Spacer(),

                // Botón Actualizar Datos
                OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      _errorMessage = null;
                    });
                    _fetchDashboard();
                  },
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Actualizar'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(width: 12),

                // Botón Destacado "Exportar Reporte PDF"
                ElevatedButton.icon(
                  onPressed: _generarYDescargarPDF,
                  icon: const Icon(Icons.picture_as_pdf_outlined, color: Colors.white, size: 18),
                  label: const Text(
                    'Exportar Reporte PDF',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2E7D32),
                    elevation: 2,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Fila de 3 tarjetas de KPIs ejecutivos: Exposición (Rojo), Hallazgos Activos (Naranja), Tasa de Subsanación (Verde)
  Widget _buildKpisRow(BuildContext context, DashboardKpisModel kpis) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 800;

        final kpi1 = _buildKpiCard(
          context: context,
          title: 'Exposición Financiera Activa',
          value: 'S/ ${_formatCurrency(kpis.totalExposure)}',
          subtitle: 'Monto total en riesgo no subsanado',
          icon: Icons.monetization_on_outlined,
          accentColor: const Color(0xFFD32F2F), // Rojo
        );

        final kpi2 = _buildKpiCard(
          context: context,
          title: 'Hallazgos Activos',
          value: '${kpis.activeFindings}',
          subtitle: 'Alertas normativas y anomalías vigentes',
          icon: Icons.warning_amber_rounded,
          accentColor: const Color(0xFFE65100), // Naranja
        );

        final kpi3 = _buildKpiCard(
          context: context,
          title: 'Tasa de Subsanación',
          value: '${kpis.mitigationRate.toStringAsFixed(1)}%',
          subtitle: 'Efectividad en tratamiento y solución',
          icon: Icons.check_circle_outline_rounded,
          accentColor: const Color(0xFF2E7D32), // Verde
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
        side: BorderSide(color: accentColor.withValues(alpha: 0.35), width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: accentColor, size: 30),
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
                      color: onSurface.withValues(alpha: 0.75),
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: accentColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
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

  /// Gráfico de Tendencia Temporal (LineChart)
  Widget _buildTrendLineChartCard(BuildContext context, List<TrendPeriodModel> trendData) {
    final theme = Theme.of(context);
    final cardColor = theme.cardColor;
    final colorScheme = theme.colorScheme;
    final onSurface = colorScheme.onSurface;

    // Calcular valores de la serie temporal (Q1..Q4)
    final periods = ['Q1', 'Q2', 'Q3', 'Q4'];
    final spots = <FlSpot>[];
    double maxExp = 0.0;

    for (int i = 0; i < periods.length; i++) {
      final pKey = periods[i];
      final item = trendData.firstWhere(
        (t) => t.period.toUpperCase() == pKey,
        orElse: () => TrendPeriodModel(period: pKey, financialExposure: 0.0, solvedCount: 0),
      );
      spots.add(FlSpot(i.toDouble(), item.financialExposure));
      if (item.financialExposure > maxExp) {
        maxExp = item.financialExposure;
      }
    }

    final double chartMaxY = maxExp > 0 ? (maxExp * 1.25) : 10000.0;

    return RepaintBoundary(
      key: _lineChartKey,
      child: Card(
      color: cardColor,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(22.0),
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
                        'Tendencia de Control Interno (Evolución Temporal de Riesgo)',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Comportamiento de la exposición financiera en riesgo a lo largo del ejercicio fiscal',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD32F2F).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFD32F2F).withValues(alpha: 0.3)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.show_chart, color: Color(0xFFD32F2F), size: 18),
                      SizedBox(width: 6),
                      Text(
                        'Impacto Financiero (S/)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFD32F2F),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            SizedBox(
              height: 280,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: 3,
                  minY: 0,
                  maxY: chartMaxY,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (value) => FlLine(
                      color: onSurface.withValues(alpha: 0.1),
                      strokeWidth: 1,
                    ),
                  ),
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 64,
                        interval: (chartMaxY / 4).clamp(1.0, double.infinity),
                        getTitlesWidget: (value, meta) {
                          if (value <= 0) {
                            return Text(
                              'S/ 0',
                              style: TextStyle(fontSize: 11, color: onSurface.withValues(alpha: 0.7)),
                            );
                          }
                          return Text(
                            value >= 1000
                                ? 'S/ ${(value / 1000).toStringAsFixed(1)}k'
                                : 'S/ ${value.toInt()}',
                            style: TextStyle(
                              fontSize: 11,
                              color: onSurface.withValues(alpha: 0.7),
                            ),
                          );
                        },
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 32,
                        interval: 1,
                        getTitlesWidget: (value, meta) {
                          final idx = value.toInt();
                          if (idx >= 0 && idx < periods.length) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 8.0),
                              child: Text(
                                '${periods[idx]} ($_selectedYear)',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color: onSurface,
                                ),
                              ),
                            );
                          }
                          return const SizedBox.shrink();
                        },
                      ),
                    ),
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: Border(
                      bottom: BorderSide(color: onSurface.withValues(alpha: 0.2)),
                      left: BorderSide(color: onSurface.withValues(alpha: 0.2)),
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: spots,
                      isCurved: true,
                      color: const Color(0xFFD32F2F),
                      barWidth: 3.5,
                      isStrokeCapRound: true,
                      dotData: FlDotData(
                        show: true,
                        getDotPainter: (spot, percent, barData, index) {
                          return FlDotCirclePainter(
                            radius: 5,
                            color: const Color(0xFFD32F2F),
                            strokeWidth: 2,
                            strokeColor: cardColor,
                          );
                        },
                      ),
                      belowBarData: BarAreaData(
                        show: true,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            const Color(0xFFD32F2F).withValues(alpha: 0.3),
                            const Color(0xFFD32F2F).withValues(alpha: 0.0),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  /// Fila de Gráficos Secundarios: Dona (Severidad) y Barras (Origen: IA vs Leyes)
  Widget _buildSecondaryChartsRow(
    BuildContext context,
    List<RiskDistributionModel> distribution,
    List<FindingTypeModel> types,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 900;

        final donutCard = _buildDonutChartCard(context, distribution);
        final barCard = _buildBarChartCard(context, types);

        if (isNarrow) {
          return Column(
            children: [
              donutCard,
              const SizedBox(height: 20),
              barCard,
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: donutCard),
            const SizedBox(width: 20),
            Expanded(child: barCard),
          ],
        );
      },
    );
  }

  /// Gráfico de Dona: Distribución por Severidad bajo ISO 31000
  Widget _buildDonutChartCard(BuildContext context, List<RiskDistributionModel> distribution) {
    final theme = Theme.of(context);
    final cardColor = theme.cardColor;
    final onSurface = theme.colorScheme.onSurface;

    final severityColors = {
      'Crítico': const Color(0xFFD32F2F),
      'Alto': const Color(0xFFF57C00),
      'Medio': const Color(0xFFFBC02D),
      'Bajo': const Color(0xFF388E3C),
    };

    final totalCount = distribution.fold<int>(0, (sum, item) => sum + item.count);

    final sections = <PieChartSectionData>[];
    if (totalCount == 0) {
      sections.add(
        PieChartSectionData(
          color: Colors.grey.withValues(alpha: 0.3),
          value: 100,
          title: 'Sin datos',
          radius: 32,
          titleStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: onSurface),
        ),
      );
    } else {
      for (final item in distribution) {
        if (item.count > 0) {
          final color = severityColors[item.level] ?? const Color(0xFF757575);
          sections.add(
            PieChartSectionData(
              color: color,
              value: item.count.toDouble(),
              title: '${item.percentage.toStringAsFixed(0)}%',
              radius: 34,
              titleStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          );
        }
      }
    }

    return RepaintBoundary(
      key: _pieChartKey,
      child: Card(
      color: cardColor,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(22.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Distribución por Severidad',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Clasificación de riesgo de auditoría interna bajo matriz ISO 31000',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 180,
              child: PieChart(
                PieChartData(
                  sectionsSpace: 3,
                  centerSpaceRadius: 46,
                  sections: sections,
                ),
              ),
            ),
            const SizedBox(height: 20),
            // Leyenda de severidades
            Wrap(
              spacing: 14,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: severityColors.entries.map((entry) {
                final count = distribution
                    .firstWhere(
                      (d) => d.level.toLowerCase() == entry.key.toLowerCase(),
                      orElse: () => RiskDistributionModel(level: entry.key, count: 0, percentage: 0),
                    )
                    .count;

                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: entry.value,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${entry.key} ($count)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: onSurface,
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ],
        ),
      ),
      ),
    );
  }

  /// Gráfico de Barras: Origen de Hallazgos (IA vs Leyes)
  Widget _buildBarChartCard(BuildContext context, List<FindingTypeModel> types) {
    final theme = Theme.of(context);
    final cardColor = theme.cardColor;
    final onSurface = theme.colorScheme.onSurface;

    final iaItem = types.firstWhere(
      (t) => t.type.toUpperCase() == 'IA',
      orElse: () => const FindingTypeModel(type: 'IA', count: 0),
    );
    final leyesItem = types.firstWhere(
      (t) => t.type.toUpperCase() == 'LEYES',
      orElse: () => const FindingTypeModel(type: 'Leyes', count: 0),
    );

    final double maxVal = math.max(iaItem.count.toDouble(), leyesItem.count.toDouble());
    final double barMaxY = maxVal > 0 ? (maxVal * 1.3) : 5.0;

    return RepaintBoundary(
      key: _barChartKey,
      child: Card(
      color: cardColor,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(22.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Origen de Hallazgos',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Detecciones por algoritmos de IA vs infracciones normativas/legales',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 180,
              child: BarChart(
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  maxY: barMaxY,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (value) => FlLine(
                      color: onSurface.withValues(alpha: 0.1),
                      strokeWidth: 1,
                    ),
                  ),
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 32,
                        interval: (barMaxY / 4).clamp(1.0, double.infinity),
                        getTitlesWidget: (value, meta) => Text(
                          value.toInt().toString(),
                          style: TextStyle(
                            fontSize: 11,
                            color: onSurface.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 32,
                        getTitlesWidget: (value, meta) {
                          final label = value.toInt() == 0 ? 'IA (${iaItem.count})' : 'Leyes (${leyesItem.count})';
                          return Padding(
                            padding: const EdgeInsets.only(top: 8.0),
                            child: Text(
                              label,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: onSurface,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: Border(
                      bottom: BorderSide(color: onSurface.withValues(alpha: 0.2)),
                      left: BorderSide(color: onSurface.withValues(alpha: 0.2)),
                    ),
                  ),
                  barGroups: [
                    BarChartGroupData(
                      x: 0,
                      barRods: [
                        BarChartRodData(
                          toY: iaItem.count.toDouble(),
                          color: const Color(0xFF00ACC1), // Cyan / Turquesa IA
                          width: 32,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                        ),
                      ],
                    ),
                    BarChartGroupData(
                      x: 1,
                      barRods: [
                        BarChartRodData(
                          toY: leyesItem.count.toDouble(),
                          color: const Color(0xFF5E35B1), // Violeta Leyes
                          width: 32,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 16,
              runSpacing: 8,
              children: [
                _buildLegendItem('Inteligencia Artificial', const Color(0xFF00ACC1), onSurface),
                _buildLegendItem('Marco Legal y Normativo', const Color(0xFF5E35B1), onSurface),
              ],
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildLegendItem(String label, Color color, Color textColor) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: textColor),
        ),
      ],
    );
  }

  /// Tabla Inferior: Top 5 Riesgos Activos con Arquitectura Anti-Overflow Estricta
  /// Architecture: Row > Expanded > LayoutBuilder > Scrollbar > SingleChildScrollView(horizontal) > ConstrainedBox(minWidth: constraints.maxWidth) > DataTable
  Widget _buildTop5RisksTableCard(BuildContext context, List<TopRiskModel> topRisks) {
    final theme = Theme.of(context);
    final cardColor = theme.cardColor;
    final colorScheme = theme.colorScheme;
    final onSurface = colorScheme.onSurface;

    return Card(
      color: cardColor,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(22.0),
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
                        'Top 5 Riesgos Activos con Mayor Impacto Económico',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Hallazgos de auditoría prioritarios que requieren intervención gerencial inmediata',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${topRisks.length} Riesgos Activos',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            if (topRisks.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: colorScheme.surface.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.verified_outlined, color: Colors.green.shade600, size: 40),
                      const SizedBox(height: 8),
                      Text(
                        'No se registran riesgos activos pendientes para el filtro seleccionado.',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              )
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
                                headingRowColor: WidgetStateProperty.all(
                                  colorScheme.surface.withValues(alpha: 0.7),
                                ),
                                dataRowMinHeight: 56,
                                dataRowMaxHeight: 68,
                                horizontalMargin: 16,
                                columnSpacing: 24,
                                columns: [
                                  DataColumn(
                                    label: Text(
                                      'Tipo Hallazgo',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: onSurface,
                                      ),
                                    ),
                                  ),
                                  DataColumn(
                                    label: Text(
                                      'Empleado',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: onSurface,
                                      ),
                                    ),
                                  ),
                                  DataColumn(
                                    label: Text(
                                      'Área',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: onSurface,
                                      ),
                                    ),
                                  ),
                                  DataColumn(
                                    label: Text(
                                      'Impacto Detallado',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: onSurface,
                                      ),
                                    ),
                                  ),
                                  DataColumn(
                                    label: Text(
                                      'Monto en Riesgo',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: onSurface,
                                      ),
                                    ),
                                  ),
                                ],
                                rows: topRisks.map((item) {
                                  return DataRow(
                                    cells: [
                                      // 1. Tipo Hallazgo con Badge
                                      DataCell(
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: item.findingType.toLowerCase().contains('ml') ||
                                                        item.findingType.toLowerCase().contains('ia') ||
                                                        item.findingType.toLowerCase().contains('estadístico')
                                                    ? const Color(0xFF00ACC1).withValues(alpha: 0.15)
                                                    : const Color(0xFF5E35B1).withValues(alpha: 0.15),
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                item.findingType,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: item.findingType.toLowerCase().contains('ml') ||
                                                          item.findingType.toLowerCase().contains('ia') ||
                                                          item.findingType.toLowerCase().contains('estadístico')
                                                      ? const Color(0xFF00838F)
                                                      : const Color(0xFF5E35B1),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              item.findingCode,
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: onSurface.withValues(alpha: 0.6),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),

                                      // 2. Empleado
                                      DataCell(
                                        Text(
                                          item.employeeName,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13,
                                            color: onSurface,
                                          ),
                                        ),
                                      ),

                                      // 3. Área
                                      DataCell(
                                        Text(
                                          item.departmentArea,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: onSurface.withValues(alpha: 0.85),
                                          ),
                                        ),
                                      ),

                                      // 4. Impacto Detallado
                                      DataCell(
                                        SizedBox(
                                          width: 320,
                                          child: Text(
                                            item.detail,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: onSurface.withValues(alpha: 0.8),
                                            ),
                                          ),
                                        ),
                                      ),

                                      // 5. Monto en Riesgo Semaforizado
                                      DataCell(
                                        _buildSemaforoMonto(item.financialExposure, item.riskLevel),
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

  /// Badge semaforizado para el monto en riesgo según impacto económico y severidad
  Widget _buildSemaforoMonto(double amount, String level) {
    Color badgeColor;
    Color textColor;

    final isCritical = level.toLowerCase().contains('crítico') || level.toLowerCase().contains('critico') || amount >= 10000;
    final isHigh = level.toLowerCase().contains('alto') || amount >= 5000;

    if (isCritical) {
      badgeColor = const Color(0xFFD32F2F); // Rojo crítico
      textColor = Colors.white;
    } else if (isHigh) {
      badgeColor = const Color(0xFFE65100); // Naranja alto
      textColor = Colors.white;
    } else {
      badgeColor = const Color(0xFFF9A825); // Ámbar medio/bajo
      textColor = Colors.black87;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: badgeColor,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: badgeColor.withValues(alpha: 0.3),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Text(
        'S/ ${_formatCurrency(amount)}',
        style: TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 13,
          color: textColor,
        ),
      ),
    );
  }

  String _formatCurrency(double amount) {
    final parts = amount.toStringAsFixed(2).split('.');
    final integerPart = parts[0];
    final decimalPart = parts[1];

    final buffer = StringBuffer();
    for (int i = 0; i < integerPart.length; i++) {
      if (i > 0 && (integerPart.length - i) % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(integerPart[i]);
    }

    return '${buffer.toString()}.$decimalPart';
  }
}
