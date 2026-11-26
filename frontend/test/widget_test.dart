import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:frontend/core/theme/theme_provider.dart';
import 'package:frontend/main.dart';
import 'package:frontend/models/analysis_result_model.dart';
import 'package:frontend/models/audit_model.dart';
import 'package:frontend/models/evidence_file_model.dart';
import 'package:frontend/models/rule_model.dart';
import 'package:frontend/models/system_asset_model.dart';
import 'package:frontend/modules/analysis/ai_analysis_screen.dart';
import 'package:frontend/modules/audits/audit_management_screen.dart';
import 'package:frontend/modules/evidence/evidence_collection_screen.dart';
import 'package:frontend/modules/inventory/system_inventory_screen.dart';
import 'package:frontend/modules/main/main_screen.dart';
import 'package:frontend/modules/rules/rules_engine_screen.dart';
import 'package:frontend/models/anomaly_model.dart';
import 'package:frontend/modules/anomalies/ml_anomalies_screen.dart';
import 'package:frontend/models/risk_model.dart';
import 'package:frontend/modules/risks/risk_evaluation_screen.dart';
import 'package:frontend/models/dashboard_model.dart';
import 'package:frontend/modules/dashboard/risk_dashboard_screen.dart';
import 'package:frontend/models/finding_model.dart';
import 'package:frontend/modules/findings/findings_management_screen.dart';
import 'package:frontend/models/report_model.dart';
import 'package:frontend/modules/reports/ai_reports_screen.dart';
import 'package:frontend/services/evidence_session_service.dart';
import 'package:fl_chart/fl_chart.dart';

void main() {
  testWidgets('Carga inicial de LoginScreen en AuditoriaApp con logo institucional', (WidgetTester tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const AuditoriaApp(),
      ),
    );

    await tester.pumpAndSettle();

    // Verificar que se muestre el logo institucional en imagen y elementos principales
    expect(find.byType(Image), findsWidgets);
    expect(find.text('Iniciar Sesión'), findsOneWidget);
    expect(find.text('Ingresar'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
  });

  testWidgets('AuditManagementScreen muestra CircularProgressIndicator mientras sincroniza', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: Scaffold(
            body: AuditManagementScreen(autoFetch: true),
          ),
        ),
      ),
    );

    // Solo un pump inicial para ver el estado de carga
    await tester.pump();

    // Debe mostrar CircularProgressIndicator mientras carga
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Consultando tabla audits en PostgreSQL...'), findsOneWidget);
  });

  testWidgets('AuditManagementScreen mapea y renderiza DataTable con valores reales', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockData = [
      AuditModel.fromJson({
        'id': '9679874f-6c5d-4bb8-85db-0eb73db9435b',
        'audit_code': 'AUD-2026-001',
        'title': 'Revisión de Planillas CAS Semestre I',
        'entity_name': 'Municipalidad Distrital de Nueva Cajamarca',
        'target_area': 'Recursos Humanos',
        'fiscal_year': 2026,
        'audit_status': 'En Proceso',
      }),
      AuditModel.fromJson({
        'id': 'aab04e9b-4c06-4ac9-be58-f77c47884d3b',
        'audit_code': 'AUD-2026-002',
        'title': 'Auditoría de Control Biométrico',
        'entity_name': 'Municipalidad Distrital de Nueva Cajamarca',
        'target_area': 'Recursos Humanos',
        'fiscal_year': 2026,
        'audit_status': 'Borrador',
      }),
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: AuditManagementScreen(
              initialAudits: mockData,
              autoFetch: false,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Validar KPIs
    expect(find.text('Total Auditorías'), findsOneWidget);
    expect(find.text('Riesgos Críticos Detectados'), findsOneWidget);
    expect(find.text('Tasa de Avance Promedio'), findsOneWidget);

    // Validar columnas requeridas del DataTable (audit_code, target_area, audit_status, fiscal_year)
    expect(find.text('Código'), findsOneWidget);
    expect(find.text('Área'), findsOneWidget);
    expect(find.text('Estado'), findsOneWidget);
    expect(find.text('Año'), findsOneWidget);
    expect(find.text('Auditor Líder'), findsOneWidget);
    expect(find.text('Progreso (%)'), findsOneWidget);
    expect(find.text('Acciones'), findsOneWidget);

    // Validar datos mapeados en las celdas
    expect(find.text('AUD-2026-001'), findsOneWidget);
    expect(find.text('AUD-2026-002'), findsOneWidget);
    expect(find.text('2026'), findsWidgets);
    expect(find.text('En Proceso'), findsOneWidget);
    expect(find.text('Borrador'), findsOneWidget);

    // Validar arquitectura Anti-Overflow exacta en AuditManagementScreen
    final dataTableFinder = find.byType(DataTable);
    expect(dataTableFinder, findsOneWidget);

    final constrainedBoxFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byType(ConstrainedBox),
    );
    expect(constrainedBoxFinder, findsWidgets);

    final horizontalScrollViewFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byWidgetPredicate(
        (w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
      ),
    );
    expect(horizontalScrollViewFinder, findsOneWidget);

    final scrollbarFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byType(Scrollbar),
    );
    expect(scrollbarFinder, findsWidgets);

    final layoutBuilderFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byType(LayoutBuilder),
    );
    expect(layoutBuilderFinder, findsWidgets);

    final expandedFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byType(Expanded),
    );
    expect(expandedFinder, findsWidgets);

    // Validar restricción de ancho (SizedBox width: 250) y ellipsis en celda de Título/Área
    final sizedBox250Finder = find.byWidgetPredicate(
      (w) => w is SizedBox && w.width == 250,
    );
    expect(sizedBox250Finder, findsWidgets);

    final titleFinder = find.text('Revisión de Planillas CAS Semestre I');
    expect(titleFinder, findsOneWidget);
    final Text titleWidget = tester.widget(titleFinder);
    expect(titleWidget.maxLines, equals(2));
    expect(titleWidget.overflow, equals(TextOverflow.ellipsis));

    // Validar UX del botón PDF en la tabla (habilitado para 'En Proceso', deshabilitado para 'Borrador')
    final pdfButtons = find.ancestor(
      of: find.byIcon(Icons.picture_as_pdf_outlined),
      matching: find.byType(IconButton),
    );
    expect(pdfButtons, findsNWidgets(2));

    final IconButton pdfBtnEnProceso = tester.widget(pdfButtons.at(0));
    final IconButton pdfBtnBorrador = tester.widget(pdfButtons.at(1));

    expect(pdfBtnEnProceso.onPressed, isNotNull);
    expect(pdfBtnBorrador.onPressed, isNull);

    // Tocar el botón PDF habilitado muestra SnackBar "Generando Dossier Profesional..."
    await tester.tap(pdfButtons.at(0));
    await tester.pump();
    expect(find.text('Generando Dossier Profesional...'), findsOneWidget);
  });

  testWidgets('MainScreen carga MainLayout con NavigationRail y 10 módulos', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: MainScreen(),
        ),
      ),
    );

    await tester.pump();

    // Validar presencia de NavigationRail
    expect(find.byType(NavigationRail), findsOneWidget);

    // Validar módulos requeridos en el menú
    expect(find.text('Administración de auditorías'), findsWidgets);
    expect(find.text('Inventario'), findsWidgets);
    expect(find.text('Evidencias'), findsWidgets);
    expect(find.text('Análisis IA'), findsWidgets);
    expect(find.text('Motor reglas'), findsWidgets);
    expect(find.text('Motor anomalías'), findsWidgets);
    expect(find.text('Evaluación riesgos'), findsWidgets);
    expect(find.text('Hallazgos'), findsWidgets);
    expect(find.text('Panel de riesgo'), findsWidgets);
    expect(find.text('IA generativa'), findsWidgets);

    // Validar trailing: Alternador de tema y Cerrar sesión
    expect(find.byType(Switch), findsWidgets);
    expect(find.text('Cerrar sesión'), findsOneWidget);
  });

  testWidgets('SystemInventoryScreen muestra CircularProgressIndicator mientras sincroniza', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: Scaffold(
            body: SystemInventoryScreen(autoFetch: true),
          ),
        ),
      ),
    );

    await tester.pump();

    // Debe mostrar CircularProgressIndicator mientras carga
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Consultando inventario en PostgreSQL...'), findsOneWidget);
  });

  testWidgets('SystemInventoryScreen renders KPIs, security columns and action modal', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockAssets = [
      const SystemAssetModel(
        id: 'ast-2026-001',
        name: 'SIAF - Sistema Integrado de Planillas y RRHH',
        systemType: 'Planillas',
        databaseEngine: 'PostgreSQL',
        criticality: 'Crítico',
        hasSensitiveData: true,
        isConnectionSecure: true,
        status: 'Conectado',
        location: 'On-Premise',
        extractionFrequency: 'Diario',
        description: 'Base de datos principal de planillas CAS.',
        ipOrHost: '192.168.10.45:5432',
      ),
      const SystemAssetModel(
        id: 'ast-2026-002',
        name: 'Sistema de Control de Asistencia Biométrico (ZKTeco)',
        systemType: 'Biométrico',
        databaseEngine: 'SQL Server',
        criticality: 'Alto',
        hasSensitiveData: true,
        isConnectionSecure: false,
        status: 'Desconectado',
        location: 'On-Premise',
        extractionFrequency: 'Tiempo Real',
        description: 'Servidor de huellas dactilares.',
        ipOrHost: '192.168.10.88:1433',
      ),
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: SystemInventoryScreen(
              initialAssets: mockAssets,
              autoFetch: false,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. KPIs Superiores de Seguridad
    expect(find.text('Total Activos TI'), findsOneWidget);
    expect(find.text('Sistemas Críticos Expuestos'), findsOneWidget);
    expect(find.text('Conexiones Seguras'), findsOneWidget);

    // 2. Barra de Búsqueda y Acciones
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Registrar Activo TI'), findsOneWidget);
    expect(find.text('Criticidad: Todas'), findsOneWidget);

    // 3. Columnas de la Tabla Central
    expect(find.text('Sistema'), findsOneWidget);
    expect(find.text('Motor BD'), findsOneWidget);
    expect(find.text('Criticidad'), findsOneWidget);
    expect(find.text('Datos Sensibles (PII)'), findsOneWidget);
    expect(find.text('Estado'), findsOneWidget);
    expect(find.text('Acciones'), findsOneWidget);

    // 4. Registros renderizados en la tabla
    expect(find.text('SIAF - Sistema Integrado de Planillas y RRHH'), findsOneWidget);
    expect(find.text('Sistema de Control de Asistencia Biométrico (ZKTeco)'), findsOneWidget);
    expect(find.byIcon(Icons.cable), findsWidgets);
    expect(find.byIcon(Icons.manage_search), findsWidgets);

    // 5. Abrir Modal de Registro de Activo TI
    await tester.tap(find.text('Registrar Activo TI'));
    await tester.pumpAndSettle();

    expect(find.text('Registrar Activo TI (Sistema Auditado)'), findsOneWidget);
    expect(find.text('Nombre del Sistema *'), findsOneWidget);
    expect(find.text('Cancelar'), findsOneWidget);
    expect(find.text('Guardar'), findsOneWidget);

    // Cerrar modal
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('Registrar Activo TI (Sistema Auditado)'), findsNothing);
  });

  testWidgets('MainScreen navega al Módulo 2 Inventario al pulsar en el menú', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: MainScreen(),
        ),
      ),
    );

    await tester.pump();

    // Inicialmente está en Módulo 1 (Administración de auditorías)
    expect(find.byType(AuditManagementScreen), findsOneWidget);
    expect(find.byType(SystemInventoryScreen), findsNothing);

    // Pulsar en el destino de "Inventario" (índice 1)
    await tester.tap(find.text('Inventario').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Ahora debe mostrar SystemInventoryScreen
    expect(find.byType(SystemInventoryScreen), findsOneWidget);
    expect(find.text('Inventario del Sistema Auditado'), findsOneWidget);
    expect(find.text('Registrar Activo TI'), findsOneWidget);
  });

  testWidgets('EvidenceCollectionScreen muestra CircularProgressIndicator mientras sincroniza', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: Scaffold(
            body: EvidenceCollectionScreen(autoFetch: true),
          ),
        ),
      ),
    );

    // Solo un pump inicial para ver el estado de carga
    await tester.pump();

    // Debe mostrar CircularProgressIndicator mientras carga
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Consultando evidencias en PostgreSQL...'), findsOneWidget);
  });

  testWidgets('EvidenceCollectionScreen renders KPIs, Chain of Custody form and Forensic Table with semaphorized chips', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(2200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockEvidences = [
      EvidenceFileModel(
        id: 'ev-2026-001',
        auditId: '5522bb97-dc24-4416-8500-e8b0deaf8180',
        auditCode: 'AUD-2026-001',
        systemOrigin: 'SIAF - Módulo de Planillas (PostgreSQL)',
        fileName: 'planilla_cas_enero_2026.csv',
        fileSizeMb: 4.25,
        responsibleAuditor: 'auditor.principal (Auditor Líder)',
        providerOfficial: 'Ing. Carlos Mendoza (Subgerente de TI)',
        extractionDate: DateTime.now().subtract(const Duration(days: 2, hours: 3)),
        status: 'Verificado',
        sha256Hash: '42dfe764429d5a784618c414f5de73f7ca964e47e7fe9905da1176e0c572285a',
        totalRecords: 1240,
        corruptRecords: 0,
        createdAt: DateTime.now().subtract(const Duration(days: 2)),
      ),
      EvidenceFileModel(
        id: 'ev-2026-002',
        auditId: '5522bb97-dc24-4416-8500-e8b0deaf8180',
        auditCode: 'AUD-2026-002',
        systemOrigin: 'Sistema Biométrico ZKTeco (SQL Server)',
        fileName: 'marcaciones_zkteco_feb2026.xlsx',
        fileSizeMb: 1.80,
        responsibleAuditor: 'auditor.operativo (Auditor Asistente)',
        providerOfficial: 'Lic. Elena Rojas (Control de Asistencia)',
        extractionDate: DateTime.now().subtract(const Duration(hours: 6)),
        status: 'Error de Formato',
        sha256Hash: '8a7b3c2e1f9d4e5a6b7c8d9e0f1a2b3c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a',
        totalRecords: 0,
        corruptRecords: 35,
        createdAt: DateTime.now().subtract(const Duration(hours: 5)),
      ),
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: EvidenceCollectionScreen(
              initialEvidences: mockEvidences,
              autoFetch: false,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Título y Subtítulo Forense
    expect(find.text('Módulo 3: Recolección de Evidencias'), findsOneWidget);
    expect(find.text('Cadena de Custodia Forense • ISO/IEC 27037'), findsOneWidget);

    // 2. KPIs Superiores de Integridad
    expect(find.text('Total de Archivos Subidos'), findsOneWidget);
    expect(find.text('Registros Procesados'), findsOneWidget);
    expect(find.text('Alertas de Integridad'), findsOneWidget);

    // 3. Formulario de Carga Estricto (Cadena de Custodia)
    expect(find.text('Formulario de Ingesta & Cadena de Custodia Forense'), findsOneWidget);
    expect(find.text('Expediente de Auditoría *'), findsOneWidget);
    expect(find.text('Sistema de Origen *'), findsOneWidget);
    expect(find.text('Fecha de Extracción Real *'), findsOneWidget);
    expect(find.text('Funcionario que entregó la data *'), findsOneWidget);
    expect(find.text('Formatos permitidos: .CSV, .XLSX'), findsOneWidget);
    expect(find.text('Validar Estructura y Firmar Evidencia'), findsOneWidget);

    // 4. Tabla de Historial Forense (Columnas)
    expect(find.text('Archivo'), findsOneWidget);
    expect(find.text('Tamaño (MB)'), findsOneWidget);
    expect(find.text('Responsable (Auditor)'), findsOneWidget);
    expect(find.text('Estado'), findsOneWidget);
    expect(find.text('Firma SHA-256'), findsOneWidget);
    expect(find.text('Acciones'), findsOneWidget);

    // 5. Registros simulados con diseño semaforizado
    // Registro 1: Verificado (Verde)
    expect(find.text('planilla_cas_enero_2026.csv'), findsOneWidget);
    expect(find.text('4.25 MB'), findsOneWidget);
    expect(find.text('Verificado'), findsOneWidget);

    // Registro 2: Error de Formato (Rojo)
    expect(find.text('marcaciones_zkteco_feb2026.xlsx'), findsOneWidget);
    expect(find.text('1.80 MB'), findsOneWidget);
    expect(find.text('Error de Formato'), findsOneWidget);

    // 6. Test Botón Copiar Hash SHA-256
    final copyButtons = find.byIcon(Icons.content_copy);
    expect(copyButtons, findsWidgets);

    await tester.ensureVisible(copyButtons.first);
    await tester.tap(copyButtons.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Debe mostrar SnackBar con mensaje de confirmación forense
    expect(find.textContaining('copiada al portapapeles'), findsOneWidget);

    // 7. Acciones: Iconos para "Ver Estructura" y "Eliminar"
    expect(find.byIcon(Icons.schema), findsWidgets);
    expect(find.byIcon(Icons.delete_outline), findsWidgets);
  });

  testWidgets('EvidenceCollectionScreen bloquea eliminación de evidencias en expedientes que no son Borrador', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockAudits = [
      {
        'id': 'audit-active-1',
        'audit_code': 'AUD-2026-ACTIVE',
        'title': 'Auditoría en Ejecución',
        'audit_status': 'En Proceso',
      },
    ];

    final mockEvidences = [
      EvidenceFileModel(
        id: 'ev-active-1',
        auditId: 'audit-active-1',
        auditCode: 'AUD-2026-ACTIVE',
        systemOrigin: 'SIAF - Planillas',
        fileName: 'evidencia_en_proceso.csv',
        fileSizeMb: 2.5,
        responsibleAuditor: 'CPCC. Roberto Silva',
        providerOfficial: 'Lic. Juan Pérez',
        extractionDate: DateTime(2026, 1, 15, 10, 30),
        status: 'Verificado',
        sha256Hash: 'a1b2c3d4e5f67890a1b2c3d4e5f67890a1b2c3d4e5f67890a1b2c3d4e5f67890',
        totalRecords: 100,
        corruptRecords: 0,
        createdAt: DateTime(2026, 1, 15, 11, 0),
        schemaColumns: ['id', 'dni', 'nombre'],
      ),
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: EvidenceCollectionScreen(
              initialAudits: mockAudits,
              initialEvidences: mockEvidences,
              autoFetch: false,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final deleteButton = find.byIcon(Icons.delete_outline);
    expect(deleteButton, findsOneWidget);

    await tester.ensureVisible(deleteButton);
    await tester.tap(deleteButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.text('Bloqueo Forense: La eliminación está deshabilitada porque el expediente ya se encuentra en ejecución.'),
      findsOneWidget,
    );
  });

  testWidgets('MainScreen navega al Módulo 3 Evidencias al pulsar en el menú', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: MainScreen(),
        ),
      ),
    );

    await tester.pump();

    // Inicialmente está en Módulo 1 (Administración de auditorías)
    expect(find.byType(AuditManagementScreen), findsOneWidget);
    expect(find.byType(EvidenceCollectionScreen), findsNothing);

    // Pulsar en el destino de "Evidencias" (índice 2)
    await tester.tap(find.text('Evidencias').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Ahora debe mostrar EvidenceCollectionScreen en estado de carga global
    expect(find.byType(EvidenceCollectionScreen), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Consultando evidencias en PostgreSQL...'), findsOneWidget);
  });

  testWidgets('EvidenceCollectionScreen muestra advertencia roja cuando no hay archivo seleccionado', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: Scaffold(
            body: EvidenceCollectionScreen(
              autoFetch: false,
              initialEvidences: [],
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Dropzone en estado inicial vacío
    expect(find.text('Arrastre su archivo de auditoría aquí o haga clic para examinar'), findsOneWidget);
    expect(find.text('Formatos permitidos: .CSV, .XLSX'), findsOneWidget);

    // Intentar validar sin archivo seleccionado
    final btn = find.text('Validar Estructura y Firmar Evidencia');
    await tester.ensureVisible(btn);
    await tester.tap(btn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Debe mostrar SnackBar rojo de advertencia
    expect(find.text('Por favor adjunte un documento (.csv o .xlsx) antes de validar.'), findsOneWidget);
  });

  testWidgets('EvidenceCollectionScreen renderiza Chip verde con nombre real y tamaño en MB de PlatformFile y confirma con SnackBar verde', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockPlatformFile = PlatformFile(
      name: 'nomina_municipal_2026.csv',
      size: 1024 * 1024 * 3, // 3.00 MB
    );

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: EvidenceCollectionScreen(
              autoFetch: false,
              initialEvidences: const [],
              initialSelectedFile: mockPlatformFile,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Debe mostrar el Chip verde con el nombre real y el tamaño calculado en MB
    expect(find.text('nomina_municipal_2026.csv (3.00 MB)'), findsOneWidget);
    expect(find.text('Archivo seleccionado del sistema operativo'), findsOneWidget);

    // Pulsar botón de validar con archivo real presente
    final btn = find.text('Validar Estructura y Firmar Evidencia');
    await tester.ensureVisible(btn);
    await tester.tap(btn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Debe mostrar SnackBar verde de lectura de archivo real
    expect(find.textContaining('leído con éxito (3.00 MB)'), findsOneWidget);
  });

  testWidgets('AIAnalysisScreen muestra CircularProgressIndicator mientras sincroniza', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: Scaffold(
            body: AIAnalysisScreen(autoFetch: true),
          ),
        ),
      ),
    );

    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.textContaining('Ejecutando inferencia en PostgreSQL'), findsOneWidget);
  });

  testWidgets('AIAnalysisScreen renderiza Consola Híbrida, versiones, KPIs, filtros y tabla de anomalías', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockResults = [
      AnalysisResultModel(
        id: 'b0d31124-01dd-490c-8e60-bca55650e2b9',
        payrollEvidenceId: '0e7ffd85-4011-4e59-bdb6-04a4ff49f90e',
        ruleId: '5986e13d-d973-428b-ba6d-d73851e6fc59',
        auditId: '5522bb97-dc24-4416-8500-e8b0deaf8180',
        employeeDni: '76543210',
        employeeFullname: 'Carlos Mendoza',
        jobPosition: 'Subgerente TI',
        departmentArea: 'Gerencia TI',
        mlAnomalyScore: 92.5,
        isAnomalousMl: true,
        hasNormativeInfraction: true,
        ruleCode: 'R-HR-001',
        ruleTitle: 'Validación de Horas Extras',
        legalBasis: 'Directiva Interna 003 / Ley Servir',
        ruleSeverity: 'Crítico',
        priority: 'Crítico',
        detectedValue: 'S/ 1,200.00',
        expectedValue: 'S/ 0.00',
        explanation: 'Pago de horas extras sin registro biométrico que lo sustente',
        createdAt: DateTime.now(),
      ),
      AnalysisResultModel(
        id: 'c1d31124-01dd-490c-8e60-bca55650e2c0',
        payrollEvidenceId: '1e7ffd85-4011-4e59-bdb6-04a4ff49f90f',
        ruleId: '661c596e-42a7-48b4-8ff6-9ddf1ec38213',
        auditId: '5522bb97-dc24-4416-8500-e8b0deaf8180',
        employeeDni: '46309636',
        employeeFullname: 'BAUTISTA PEREZ, JOEL',
        jobPosition: 'SERENO MUNICIPAL',
        departmentArea: 'Seguridad Ciudadana',
        mlAnomalyScore: 88.6,
        isAnomalousMl: true,
        hasNormativeInfraction: false,
        ruleCode: 'IA-ML-001',
        ruleTitle: 'Detección de remuneraciones y bonificaciones anómalas',
        legalBasis: 'Directiva de Auditoría Forense N° 004-2026-MDNC',
        ruleSeverity: 'CRITICAL',
        priority: 'Crítico',
        detectedValue: 'S/ 101,320.13',
        expectedValue: 'S/ 1,800.00 - S/ 2,500.00',
        explanation: 'Anomalía crítica extrema detectada por Isolation Forest: Remuneración de S/ 101,320.13 en cargo de Sereno.',
        createdAt: DateTime.now(),
      ),
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: AIAnalysisScreen(
              autoFetch: false,
              initialResults: mockResults,
              initialTotalAnalyzed: 236,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Consola y versiones
    expect(find.text('Ejecutar Análisis Híbrido'), findsOneWidget);
    expect(find.text('Motor Normativo: v2026.3'), findsOneWidget);
    expect(find.text('Modelo ML: IsolationForest_v2.1'), findsOneWidget);

    // 2. KPIs
    expect(find.text('Registros Analizados'), findsOneWidget);
    expect(find.text('236'), findsOneWidget);
    expect(find.text('Alertas Críticas (>85%)'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Falsos Positivos'), findsOneWidget);

    // 3. Filtros
    expect(find.text('Score de Riesgo: '), findsOneWidget);
    expect(find.text('Todos'), findsOneWidget);

    // 4. Tabla y columnas
    expect(find.text('Empleado'), findsOneWidget);
    expect(find.text('Infracción (Código de la regla)'), findsOneWidget);
    expect(find.text('Score ML'), findsOneWidget);
    expect(find.text('Prioridad'), findsOneWidget);
    expect(find.text('Decisión del Auditor'), findsOneWidget);

    // Empleados y reglas mapeadas
    expect(find.text('Carlos Mendoza'), findsOneWidget);
    expect(find.text('BAUTISTA PEREZ, JOEL'), findsOneWidget);
    expect(find.text('R-HR-001'), findsOneWidget);
    expect(find.text('IA-ML-001'), findsOneWidget);
    expect(find.text('92.5%'), findsOneWidget);
    expect(find.text('88.6%'), findsOneWidget);
  });

  testWidgets('AIAnalysisScreen valida evidence_id de la sesión actual al presionar Ejecutar Análisis Híbrido', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    // 1. Asegurar que la sesión NO tenga evidencia cargada
    EvidenceSessionService.clear();

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: Scaffold(
            body: AIAnalysisScreen(
              autoFetch: false,
              initialResults: [],
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 2. Presionar el botón "Ejecutar Análisis Híbrido"
    final executeButton = find.text('Ejecutar Análisis Híbrido');
    expect(executeButton, findsOneWidget);
    await tester.tap(executeButton);
    await tester.pumpAndSettle();

    // 3. Debe mostrar el SnackBar rojo de error con el texto exacto requerido
    expect(
      find.text('Error: Debe cargar y firmar un archivo de evidencias en el Módulo 3 antes de iniciar el análisis'),
      findsOneWidget,
    );
  });

  testWidgets('AIAnalysisScreen abre Modal XAI con explicación de base de datos al presionar Ver Explicación IA', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockResults = [
      AnalysisResultModel(
        id: 'b0d31124-01dd-490c-8e60-bca55650e2b9',
        payrollEvidenceId: '0e7ffd85-4011-4e59-bdb6-04a4ff49f90e',
        ruleId: '5986e13d-d973-428b-ba6d-d73851e6fc59',
        auditId: '5522bb97-dc24-4416-8500-e8b0deaf8180',
        employeeDni: '76543210',
        employeeFullname: 'Carlos Mendoza',
        jobPosition: 'Subgerente TI',
        departmentArea: 'Gerencia TI',
        mlAnomalyScore: 92.5,
        ruleCode: 'R-HR-001',
        ruleTitle: 'Validación de Horas Extras',
        legalBasis: 'Directiva Interna 003 / Ley Servir',
        ruleSeverity: 'Crítico',
        priority: 'Crítico',
        detectedValue: 'S/ 1,200.00',
        expectedValue: 'S/ 0.00',
        explanation: 'Pago de horas extras sin registro biométrico que lo sustente',
        createdAt: DateTime.now(),
      ),
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: AIAnalysisScreen(
              autoFetch: false,
              initialResults: mockResults,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Buscar el botón de Ver Explicación IA (ícono de lupa)
    final searchBtn = find.byTooltip('Ver Explicación IA (XAI)');
    expect(searchBtn, findsOneWidget);

    await tester.tap(searchBtn);
    await tester.pumpAndSettle();

    // Debe abrir el AlertDialog con la explicación XAI
    expect(find.text('Explicabilidad IA (XAI)'), findsOneWidget);
    expect(find.text('Pago de horas extras sin registro biométrico que lo sustente'), findsOneWidget);
    expect(find.text('Base Legal: Directiva Interna 003 / Ley Servir'), findsOneWidget);
    expect(find.text('Valor Detectado:'), findsOneWidget);
    expect(find.text('S/ 1,200.00'), findsOneWidget);
    expect(find.text('Cerrar Explicación'), findsOneWidget);
  });

  testWidgets('AIAnalysisScreen renderiza Filtro de Historial (Dropdown) y controles de Paginación Server-Side', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockResults = [
      AnalysisResultModel(
        id: 'b0d31124-01dd-490c-8e60-bca55650e2b9',
        payrollEvidenceId: '0e7ffd85-4011-4e59-bdb6-04a4ff49f90e',
        ruleId: '5986e13d-d973-428b-ba6d-d73851e6fc59',
        auditId: '5522bb97-dc24-4416-8500-e8b0deaf8180',
        employeeDni: '76543210',
        employeeFullname: 'Carlos Mendoza',
        jobPosition: 'Subgerente TI',
        departmentArea: 'Gerencia TI',
        mlAnomalyScore: 92.5,
        ruleCode: 'R-HR-001',
        ruleTitle: 'Validación de Horas Extras',
        legalBasis: 'Directiva Interna 003 / Ley Servir',
        ruleSeverity: 'Crítico',
        priority: 'Crítico',
        detectedValue: 'S/ 1,200.00',
        expectedValue: 'S/ 0.00',
        explanation: 'Pago de horas extras sin registro biométrico que lo sustente',
        createdAt: DateTime.now(),
      ),
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: AIAnalysisScreen(
              autoFetch: false,
              initialResults: mockResults,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Verificar Dropdown de Historial en la cabecera de la tabla
    expect(find.text('Historial: '), findsOneWidget);
    expect(find.text('Pendientes'), findsOneWidget);

    // 2. Verificar Paginación Server-Side en el pie de la tabla
    expect(find.textContaining('Página 1 de 1'), findsOneWidget);
    expect(find.text('Anterior'), findsOneWidget);
    expect(find.text('Siguiente'), findsOneWidget);

    // 3. Verificar botones de Decisión del Auditor (🔴 y 🟡)
    expect(find.byTooltip('Confirmar Hallazgo (🔴)'), findsOneWidget);
    expect(find.byTooltip('Descartar Falso Positivo (🟡)'), findsOneWidget);
  });

  testWidgets('MainScreen navega al Módulo 4 Análisis IA al pulsar en el menú lateral', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: MainScreen(),
        ),
      ),
    );

    await tester.pump();

    // Inicialmente está en Módulo 1 (Administración de auditorías)
    expect(find.byType(AuditManagementScreen), findsOneWidget);
    expect(find.byType(AIAnalysisScreen), findsNothing);

    // Pulsar en el destino de "Análisis IA" (índice 3)
    await tester.tap(find.text('Análisis IA').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Ahora debe mostrar AIAnalysisScreen en estado de carga
    expect(find.byType(AIAnalysisScreen), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.textContaining('Ejecutando inferencia en PostgreSQL'), findsOneWidget);
  });

  testWidgets('RulesEngineScreen muestra CircularProgressIndicator mientras sincroniza', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: Scaffold(
            body: RulesEngineScreen(autoFetch: true),
          ),
        ),
      ),
    );

    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.textContaining('Consultando catálogo de reglas normativas en PostgreSQL'), findsOneWidget);
  });

  testWidgets('RulesEngineScreen renderiza KPIs, filtros, tabla con fórmula monospaced y chips de severidad', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockRules = [
      RuleModel(
        id: '72d58118-fe08-4f9e-92e2-528849cd7891',
        ruleCode: 'R-HR-001',
        ruleTitle: 'Validación de Horas Extras',
        legalBasis: 'Ley Servir / D.L. 1057',
        ruleSeverity: 'Crítico',
        isActive: true,
        ruleType: 'Automatizada',
        targetVariable: 'overtime_amount',
        logicalOperator: '>',
        limitValue: '0',
        ruleVersion: 'v1.0',
        executableFormula: 'IF [overtime_amount] > 0 -> ALERT',
      ),
      RuleModel(
        id: '14475d5c-78d5-4684-8c38-25fa1f2b0623',
        ruleCode: 'R-HR-002',
        ruleTitle: 'Aporte Obligatorio EsSalud',
        legalBasis: 'Ley N° 26790',
        ruleSeverity: 'Alto',
        isActive: true,
        ruleType: 'Automatizada',
        targetVariable: 'essalud_contribution',
        logicalOperator: '<',
        limitValue: '9%',
        ruleVersion: 'v2.1',
        executableFormula: 'IF [essalud_contribution] < 9% -> ALERT',
      ),
      RuleModel(
        id: '99999999-9999-9999-9999-999999999999',
        ruleCode: 'R-HR-003',
        ruleTitle: 'Regla Crítica Desactivada',
        legalBasis: 'D.Leg. 276',
        ruleSeverity: 'Crítico',
        isActive: false,
        ruleType: 'Manual',
        targetVariable: 'judicial_withholding',
        logicalOperator: '>',
        limitValue: '60%',
        ruleVersion: 'v1.1',
        executableFormula: 'IF [judicial_withholding] > 60% -> ALERT',
      ),
      RuleModel(
        id: '88888888-8888-8888-8888-888888888888',
        ruleCode: 'R-HR-004',
        ruleTitle: 'Control de Asistencia Biométrico',
        legalBasis: 'R.M. 021-2024-SERVIR',
        ruleSeverity: 'Medio',
        isActive: true,
        ruleType: 'Automatizada',
        targetVariable: 'biometric_overtime_hours',
        logicalOperator: '!=',
        limitValue: 'overtime_amount',
        ruleVersion: 'v1.3',
        executableFormula: 'IF [biometric_overtime_hours] != overtime_amount -> ALERT',
      ),
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: RulesEngineScreen(
              autoFetch: false,
              initialRules: mockRules,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. KPIs (Solo cuenta reglas activas para el total, y sólo activas con severidad Crítico para el KPI Críticas)
    expect(find.text('Total de Reglas Activas'), findsOneWidget);
    expect(find.text('3 de 4'), findsOneWidget);
    expect(find.text('Reglas Críticas'), findsOneWidget);
    expect(find.text('1'), findsOneWidget); // R-HR-001 (R-HR-003 está inactiva)
    expect(find.text('Regla más Infringida'), findsOneWidget);
    expect(find.text('R-HR-001: 65% de alertas'), findsOneWidget);

    // 2. Barra Superior
    expect(find.text('Nueva Regla Parametrizada'), findsOneWidget);
    expect(find.text('Tipo: '), findsOneWidget);

    // 3. Columnas de la tabla
    expect(find.text('Código'), findsOneWidget);
    expect(find.text('Título y Base Legal'), findsOneWidget);
    expect(find.text('Tipo'), findsOneWidget);
    expect(find.text('Fórmula Ejecutable'), findsOneWidget);
    expect(find.text('Severidad'), findsOneWidget);
    expect(find.text('Estado'), findsOneWidget);

    // Datos y Fórmulas
    expect(find.text('R-HR-001'), findsOneWidget);
    expect(find.text('v1.0'), findsOneWidget);
    expect(find.text('SI "Horas Extras" es MAYOR A 0 ENTONCES GENERAR ALERTA'), findsOneWidget);
    expect(find.text('R-HR-002'), findsOneWidget);
    expect(find.text('v2.1'), findsOneWidget);
    expect(find.text('SI "Aporte EsSalud" es MENOR A 9% ENTONCES GENERAR ALERTA'), findsOneWidget);
    expect(find.text('R-HR-004'), findsOneWidget);
    expect(find.text('SI "Horas Extras (Biométrico)" es DIFERENTE A "Horas Extras (Sistema)" ENTONCES GENERAR ALERTA'), findsOneWidget);
    expect(find.text('Crítico'), findsNWidgets(2));
    expect(find.text('Alto'), findsOneWidget);
    expect(find.text('Medio'), findsOneWidget);
  });

  testWidgets('RulesEngineScreen abre modal Low-Code con secciones legal y lógica y previsualización de fórmula', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: Scaffold(
            body: RulesEngineScreen(
              autoFetch: false,
              initialRules: [],
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Pulsar botón de Nueva Regla Parametrizada
    final addBtn = find.text('Nueva Regla Parametrizada');
    expect(addBtn, findsOneWidget);
    await tester.tap(addBtn);
    await tester.pumpAndSettle();

    // Debe abrir el modal Low-Code
    expect(find.text('Nueva Regla Parametrizada (Low-Code)'), findsOneWidget);
    expect(find.text('Sección 1: Sustento Legal y Parámetros Institucionales'), findsOneWidget);
    expect(find.text('Sección 2: Lógica de Evaluación Ejecutable'), findsOneWidget);
    expect(find.text('Previsualización de Fórmula Concatenada:'), findsOneWidget);
    expect(find.text('Horas Extras'), findsOneWidget);
    expect(find.text('SI "Horas Extras" es MAYOR A 0 ENTONCES GENERAR ALERTA'), findsOneWidget);
    expect(find.text('Guardar Regla Parametrizada'), findsOneWidget);
  });

  testWidgets('MainScreen navega al Módulo 5 Motor reglas al pulsar en el menú lateral', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: MainScreen(),
        ),
      ),
    );

    await tester.pump();

    // Inicialmente está en Módulo 1 (Administración de auditorías)
    expect(find.byType(AuditManagementScreen), findsOneWidget);
    expect(find.byType(RulesEngineScreen), findsNothing);

    // Pulsar en el destino de "Motor reglas" (índice 4)
    await tester.tap(find.text('Motor reglas').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Ahora debe mostrar RulesEngineScreen en estado de carga
    expect(find.byType(RulesEngineScreen), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.textContaining('Consultando catálogo de reglas normativas en PostgreSQL'), findsOneWidget);
  });

  testWidgets('MLAnomaliesScreen muestra CircularProgressIndicator mientras sincroniza', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: Scaffold(
            body: MLAnomaliesScreen(autoFetch: true),
          ),
        ),
      ),
    );

    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.textContaining('Ejecutando consultas al modelo Isolation Forest'), findsOneWidget);
  });

  testWidgets('MLAnomaliesScreen renderiza Gobernanza, KPIs, Gráfico de Dispersión y Outliers', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockAnomalies = [
      MLAnomalyModel(
        id: 'a1d31124-01dd-490c-8e60-bca55650e2a1',
        employeeDni: '99887766',
        employeeFullname: 'Jorge Ruiz',
        employmentRegime: 'CAS',
        jobPosition: 'Especialista Legal',
        departmentArea: 'Asesoría Jurídica',
        baseSalary: 1500.0,
        overtimeAmount: 4500.0,
        bonusesAmount: 2000.0,
        totalGrossIncome: 8000.0,
        pensionRetention: 800.0,
        essaludContribution: 720.0,
        judicialWithholding: 0.0,
        isAnomalousMl: true,
        mlAnomalyScore: 0.98,
        hasNormativeInfraction: true,
      ),
      MLAnomalyModel(
        id: 'a2d31124-01dd-490c-8e60-bca55650e2a2',
        employeeDni: '76543210',
        employeeFullname: 'Carlos Mendoza',
        employmentRegime: 'D.L. 276',
        jobPosition: 'Subgerente TI',
        departmentArea: 'Gerencia TI',
        baseSalary: 2500.0,
        overtimeAmount: 1200.0,
        bonusesAmount: 0.0,
        totalGrossIncome: 3700.0,
        pensionRetention: 370.0,
        essaludContribution: 333.0,
        judicialWithholding: 0.0,
        isAnomalousMl: true,
        mlAnomalyScore: 0.92,
        hasNormativeInfraction: true,
      ),
      MLAnomalyModel(
        id: 'a3d31124-01dd-490c-8e60-bca55650e2a3',
        employeeDni: '11223344',
        employeeFullname: 'Ana Silva',
        employmentRegime: 'CAS',
        jobPosition: 'Asistente Administrativo',
        departmentArea: 'Secretaría General',
        baseSalary: 2500.0,
        overtimeAmount: 0.0,
        bonusesAmount: 0.0,
        totalGrossIncome: 2500.0,
        pensionRetention: 250.0,
        essaludContribution: 225.0,
        judicialWithholding: 0.0,
        isAnomalousMl: false, // Inlier normal
        mlAnomalyScore: 0.15,
        hasNormativeInfraction: false,
      ),
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: MLAnomaliesScreen(
              autoFetch: false,
              initialRecords: mockAnomalies,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Cabecera de Gobernanza y Parametrización
    expect(find.text('Umbral de Alerta / Rigor del Análisis (Contaminación)'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    expect(find.text('Profundidad del Análisis (Árboles): '), findsOneWidget);
    expect(find.text('Granularidad de Muestra: '), findsOneWidget);
    expect(find.text('100'), findsAtLeastNWidgets(1));
    expect(find.text('Auto'), findsOneWidget);
    expect(find.text('Aprobar y Congelar Resultados de IA'), findsOneWidget);

    // 2. KPIs
    expect(find.text('Total Registros Analizados'), findsOneWidget);
    expect(find.text('3'), findsOneWidget); // 3 registros
    expect(find.text('Casos Atípicos Aislados'), findsOneWidget);
    expect(find.text('Registros con comportamiento financiero inusual'), findsOneWidget);
    expect(find.text('2'), findsOneWidget); // 2 anomalías
    expect(find.text('Monto Total en Observación'), findsOneWidget);
    expect(find.text('S/ 11700.00'), findsOneWidget); // 8000 + 3700 = 11700.00

    // 3. Gráfico de dispersión
    expect(find.text('Visor Científico de Dispersión Multidimensional'), findsOneWidget);
    expect(find.text('Inliers (Normales)'), findsOneWidget);
    expect(find.text('Outliers (Anomalías Aisladas)'), findsOneWidget);

    // 4. Tabla de Outliers (SOLO anomalías)
    expect(find.text('Registros que presentan desviaciones estadísticas severas según la Inteligencia Artificial. Requieren validación humana.'), findsOneWidget);
    expect(find.text('Ingreso Bruto Mensual'), findsOneWidget);
    expect(find.text('Nivel de Riesgo (IA)'), findsOneWidget);
    expect(find.text('99887766'), findsOneWidget);
    expect(find.text('Jorge Ruiz'), findsOneWidget);
    expect(find.text('S/ 8000.00'), findsOneWidget);
    expect(find.text('98.0%'), findsOneWidget); // Formato porcentaje
    expect(find.text('76543210'), findsOneWidget);
    expect(find.text('Carlos Mendoza'), findsOneWidget);
    expect(find.text('S/ 3700.00'), findsOneWidget);
    expect(find.text('92.0%'), findsOneWidget); // Formato porcentaje
    // El registro inlier no debe estar en la tabla de outliers
    expect(find.text('11223344'), findsNothing);

    // Acciones de validación
    expect(find.text('Confirmar Hallazgo'), findsNWidgets(2));
    expect(find.text('Caso Justificado'), findsNWidgets(2));

    // Validación de límites dinámicos de ScatterChart con margen 10% (Tarea 1)
    final scatterChartFinder = find.byType(ScatterChart);
    expect(scatterChartFinder, findsOneWidget);
    final ScatterChart scatterChart = tester.widget(scatterChartFinder);
    // Base salary (Var X): Jorge 1500, Carlos 2500, Ana 2500 -> Max = 2500.0 -> maxX = 2500 * 1.1 = 2750.0
    // Overtime amount (Var Y): Jorge 4500, Carlos 1200, Ana 0.0 -> Max = 4500.0 -> maxY = 4500 * 1.1 = 4950.0
    expect(scatterChart.data.maxX, closeTo(2750.0, 0.01));
    expect(scatterChart.data.maxY, closeTo(4950.0, 0.01));
    expect(scatterChart.data.minX, 0.0);
    expect(scatterChart.data.minY, 0.0);

    // Validación de scroll horizontal y Scrollbar en DataTable (Tarea 2)
    final horizontalScrollFinder = find.byWidgetPredicate(
      (widget) => widget is SingleChildScrollView && widget.scrollDirection == Axis.horizontal,
    );
    expect(horizontalScrollFinder, findsOneWidget);
    expect(find.byType(Scrollbar), findsWidgets);
  });

  testWidgets('MLAnomaliesScreen Slider envuelto en Expanded (Anti-Overflow) y reactividad en tiempo real', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockAnomalies = <MLAnomalyModel>[
      MLAnomalyModel(
        id: '1',
        employeeDni: '99887766',
        employeeFullname: 'Jorge Ruiz',
        employmentRegime: 'CAS',
        jobPosition: 'Contador General',
        departmentArea: 'Contabilidad',
        baseSalary: 1500.0,
        overtimeAmount: 4500.0,
        bonusesAmount: 2000.0,
        totalGrossIncome: 8000.0,
        pensionRetention: 800.0,
        essaludContribution: 720.0,
        judicialWithholding: 0.0,
        isAnomalousMl: true,
        mlAnomalyScore: 0.98,
        hasNormativeInfraction: true,
      ),
      MLAnomalyModel(
        id: '2',
        employeeDni: '76543210',
        employeeFullname: 'Carlos Mendoza',
        employmentRegime: 'D.L. 276',
        jobPosition: 'Especialista en Planillas',
        departmentArea: 'Recursos Humanos',
        baseSalary: 2500.0,
        overtimeAmount: 1200.0,
        bonusesAmount: 0.0,
        totalGrossIncome: 3700.0,
        pensionRetention: 370.0,
        essaludContribution: 333.0,
        judicialWithholding: 0.0,
        isAnomalousMl: true,
        mlAnomalyScore: 0.92,
        hasNormativeInfraction: true,
      ),
      MLAnomalyModel(
        id: '3',
        employeeDni: '11223344',
        employeeFullname: 'Ana Gómez',
        employmentRegime: 'D.L. 728',
        jobPosition: 'Asistente Administrativo',
        departmentArea: 'Secretaría',
        baseSalary: 2500.0,
        overtimeAmount: 0.0,
        bonusesAmount: 0.0,
        totalGrossIncome: 2500.0,
        pensionRetention: 250.0,
        essaludContribution: 225.0,
        judicialWithholding: 0.0,
        isAnomalousMl: false,
        mlAnomalyScore: 0.12,
        hasNormativeInfraction: false,
      ),
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: MLAnomaliesScreen(
              autoFetch: false,
              initialRecords: mockAnomalies,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Tarea 2: Verificar que el Slider esté envuelto en un widget Expanded para diseño responsivo
    final sliderFinder = find.byType(Slider);
    expect(sliderFinder, findsOneWidget);
    final sliderParentExpanded = find.ancestor(of: sliderFinder, matching: find.byType(Expanded)).first;
    final Expanded expandedWidget = tester.widget<Expanded>(sliderParentExpanded);
    expect(expandedWidget.child, isA<Slider>());

    // Estado inicial con umbral default (5%): 2 anomalías (Jorge 0.98 y Carlos 0.92)
    expect(find.text('2'), findsOneWidget); // Casos Atípicos Aislados
    expect(find.text('S/ 11700.00'), findsOneWidget); // Monto Total en Observación
    expect(find.text('Jorge Ruiz'), findsOneWidget);
    expect(find.text('Carlos Mendoza'), findsOneWidget);

    // 2. Tarea 1: Reactividad del Slider - Disminuir umbral de contaminación al mínimo (0.01 / 1%)
    final Slider sliderWidget = tester.widget(sliderFinder);
    sliderWidget.onChanged!(0.01);
    await tester.pumpAndSettle();

    // Con umbral 0.01, solo Jorge Ruiz supera el cutoff
    expect(find.text('1'), findsOneWidget); // Casos Atípicos Aislados recalculado
    expect(find.text('S/ 8000.00'), findsNWidgets(2)); // Monto Total recalculado en KPI y celda de tabla
    expect(find.text('Jorge Ruiz'), findsOneWidget);
    expect(find.text('Carlos Mendoza'), findsNothing); // Carlos ya no califica como anomalía

    // 3. Reactividad de Dropdowns: Profundidad del Análisis (n_estimators)
    final dropdownEstimatorsFinder = find.byWidgetPredicate(
      (w) => w is DropdownButton<int> && w.value == 100,
    );
    expect(dropdownEstimatorsFinder, findsOneWidget);
    final DropdownButton<int> estimatorsDropdown = tester.widget(dropdownEstimatorsFinder);
    estimatorsDropdown.onChanged!(500); // Eleva sensibilidad
    await tester.pumpAndSettle();

    // 4. Reactividad de Dropdowns: Granularidad de Muestra (max_samples)
    final dropdownSamplesFinder = find.byWidgetPredicate(
      (w) => w is DropdownButton<String> && w.value == 'Auto',
    );
    expect(dropdownSamplesFinder, findsOneWidget);
    final DropdownButton<String> samplesDropdown = tester.widget(dropdownSamplesFinder);
    samplesDropdown.onChanged!('100%');
    await tester.pumpAndSettle();

    // Volver a subir el slider a 0.05
    final Slider updatedSlider = tester.widget(sliderFinder);
    updatedSlider.onChanged!(0.05);
    updatedSlider.onChangeEnd!(0.05);
    await tester.pumpAndSettle();

    // Se recalculan de nuevo las 2 anomalías en tiempo real
    expect(find.text('2'), findsOneWidget);
    expect(find.text('S/ 11700.00'), findsOneWidget);
    expect(find.text('Carlos Mendoza'), findsOneWidget);
  });

  testWidgets('MLAnomaliesScreen tabla responde sin overflow horizontal al estrechar viewport', (WidgetTester tester) async {
    // Simula viewport estrecho cuando se expande NavigationRail / Drawer
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockAnomalies = [
      MLAnomalyModel(
        id: 'b1d31124-01dd-490c-8e60-bca55650e2a1',
        employeeDni: '44556677',
        employeeFullname: 'María Flores',
        employmentRegime: 'CAS',
        jobPosition: 'Tesorera',
        departmentArea: 'Finanzas',
        baseSalary: 3000.0,
        overtimeAmount: 800.0,
        bonusesAmount: 500.0,
        totalGrossIncome: 4300.0,
        pensionRetention: 430.0,
        essaludContribution: 387.0,
        judicialWithholding: 0.0,
        isAnomalousMl: true,
        mlAnomalyScore: 0.88,
        hasNormativeInfraction: false,
      ),
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: MLAnomaliesScreen(
              autoFetch: false,
              initialRecords: mockAnomalies,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Debe renderizar la tabla sin desbordamiento
    expect(find.text('Outliers Financieros Detectados (Solo Anomalías Aisladas)'), findsOneWidget);
    expect(find.text('María Flores'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MainScreen navega al Módulo 6 Motor anomalías al pulsar en el menú lateral', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: MainScreen(),
        ),
      ),
    );

    await tester.pump();

    // Inicialmente está en Módulo 1 (Administración de auditorías)
    expect(find.byType(AuditManagementScreen), findsOneWidget);
    expect(find.byType(MLAnomaliesScreen), findsNothing);

    // Pulsar en el destino de "Motor anomalías" (índice 5)
    await tester.tap(find.text('Motor anomalías').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Ahora debe mostrar MLAnomaliesScreen en estado de carga
    expect(find.byType(MLAnomaliesScreen), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.textContaining('Ejecutando consultas al modelo Isolation Forest'), findsOneWidget);
  });

  testWidgets('MLAnomaliesScreen actualiza estado visual al pulsar validaciones', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockAnomalies = [
      MLAnomalyModel(
        id: 'a1d31124-01dd-490c-8e60-bca55650e2a1',
        employeeDni: '99887766',
        employeeFullname: 'Jorge Ruiz',
        employmentRegime: 'CAS',
        jobPosition: 'Especialista Legal',
        departmentArea: 'Asesoría Jurídica',
        baseSalary: 1500.0,
        overtimeAmount: 4500.0,
        bonusesAmount: 2000.0,
        totalGrossIncome: 8000.0,
        pensionRetention: 800.0,
        essaludContribution: 720.0,
        judicialWithholding: 0.0,
        isAnomalousMl: true,
        mlAnomalyScore: 0.98,
        hasNormativeInfraction: true,
        validationStatus: 'CONFIRMADA',
      ),
      MLAnomalyModel(
        id: 'a2d31124-01dd-490c-8e60-bca55650e2a2',
        employeeDni: '76543210',
        employeeFullname: 'Carlos Mendoza',
        employmentRegime: 'D.L. 276',
        jobPosition: 'Subgerente TI',
        departmentArea: 'Gerencia TI',
        baseSalary: 2500.0,
        overtimeAmount: 1200.0,
        bonusesAmount: 0.0,
        totalGrossIncome: 3700.0,
        pensionRetention: 370.0,
        essaludContribution: 333.0,
        judicialWithholding: 0.0,
        isAnomalousMl: true,
        mlAnomalyScore: 0.92,
        hasNormativeInfraction: true,
        validationStatus: 'JUSTIFICADA',
      ),
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: MLAnomaliesScreen(
              autoFetch: false,
              initialRecords: mockAnomalies,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Debe mostrar los badges de estado correspondientes
    expect(find.text('Hallazgo Confirmado'), findsOneWidget);
    expect(find.text('Caso Justificado'), findsOneWidget);
  });

  testWidgets('RiskEvaluationScreen muestra CircularProgressIndicator mientras carga', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: Scaffold(
            body: RiskEvaluationScreen(autoFetch: true),
          ),
        ),
      ),
    );

    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.textContaining('Cargando Matriz de Riesgos ISO 31000'), findsOneWidget);
  });

  testWidgets('RiskEvaluationScreen renderiza KPIs Corporativos, Matriz ISO 31000 y Tabla Central', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockRisks = [
      const RiskModel(
        id: 'dc705cee-b31b-4604-aeee-b7789534a3ce',
        auditId: '5522bb97-dc24-4416-8500-e8b0deaf8180',
        payrollEvidenceId: '0e7ffd85-4011-4e59-bdb6-04a4ff49f90e',
        findingCode: 'HALL-2026-001',
        findingType: 'Normativo',
        riskProbability: 4,
        riskImpact: 5,
        riskScore: 20,
        riskLevel: 'Crítico',
        conditionText: 'Pago de S/ 1,200.00 por horas extras sin registro en el control biométrico.',
        criteriaText: 'Directiva Interna 003 / Ley Servir',
        causeText: 'Deficiencia en los controles previos de validación.',
        effectText: 'Perjuicio económico directo a los fondos.',
        recommendationText: 'Implementar un cruce automatizado con firma digital.',
        status: 'Evaluado',
        assignedOffice: 'Subgerencia de Recursos Humanos',
        financialExposure: 1200.0,
        responseStrategy: 'Mitigar',
        employeeFullname: 'Carlos Mendoza',
        employeeDni: '76543210',
        employmentRegime: 'CAS',
      ),
      const RiskModel(
        id: '8cc806db-7ad7-4dcb-b769-17bac5642ce1',
        auditId: '5522bb97-dc24-4416-8500-e8b0deaf8180',
        payrollEvidenceId: 'f0805e93-8210-4098-a2a3-2c1583c9b526',
        findingCode: 'HALL-2026-002',
        findingType: 'Estadístico (ML)',
        riskProbability: 3,
        riskImpact: 5,
        riskScore: 15,
        riskLevel: 'Alto',
        conditionText: 'Detección de ingreso bruto de S/ 8,000.00, cifra atípica.',
        criteriaText: 'Escala salarial municipal aprobada.',
        causeText: 'Posible error de digitación.',
        effectText: 'Distorsión en la ejecución del presupuesto.',
        recommendationText: 'Revisar el expediente de pagos del colaborador.',
        status: 'Evaluado',
        assignedOffice: 'Subgerencia de Recursos Humanos',
        financialExposure: 8000.0,
        responseStrategy: 'Investigar',
        employeeFullname: 'Jorge Ruiz',
        employeeDni: '99887766',
        employmentRegime: '728',
      ),
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: RiskEvaluationScreen(
              autoFetch: false,
              initialRisks: mockRisks,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Cabecera y Título del Módulo 7
    expect(find.text('Módulo 7: Evaluación Inteligente de Riesgos'), findsOneWidget);
    expect(find.text('Calculadora Forense (Nuevo Riesgo)'), findsOneWidget);

    // 2. KPIs Corporativos (Row)
    expect(find.text('Total de Hallazgos'), findsOneWidget);
    expect(find.text('2'), findsWidgets); // En KPI de total
    expect(find.text('Riesgos Críticos'), findsOneWidget);
    expect(find.text('1'), findsWidgets); // 1 riesgo crítico (HALL-2026-001)
    expect(find.text('Exposición Económica Total'), findsOneWidget);
    expect(find.text('S/ 9,200.00'), findsOneWidget); // 1200 + 8000 = 9200

    // 3. Matriz de Calor Interactiva (Heatmap ISO 31000)
    expect(find.text('Matriz de Calor Interactiva (Heatmap ISO 31000)'), findsOneWidget);
    expect(find.text('5. Catastrófico'), findsOneWidget);
    expect(find.text('1. Raro'), findsOneWidget);

    // 4. Tabla Central
    expect(find.textContaining('Registro Consolidado de Hallazgos y Riesgos (2)'), findsOneWidget);
    expect(find.text('HALL-2026-001'), findsOneWidget);
    expect(find.text('HALL-2026-002'), findsOneWidget);
    expect(find.text('Carlos Mendoza'), findsOneWidget);
    expect(find.text('Jorge Ruiz'), findsOneWidget);
    expect(find.text('S/ 1,200.00'), findsOneWidget);
    expect(find.text('S/ 8,000.00'), findsOneWidget);
    expect(find.text('Mitigar'), findsOneWidget);
    expect(find.text('Investigar'), findsOneWidget);
  });

  testWidgets('RiskEvaluationScreen abre Modal de Calculadora Forense ISO 31000', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: Scaffold(
            body: RiskEvaluationScreen(
              autoFetch: false,
              initialRisks: [],
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Pulsar botón de Calculadora Forense
    final calcBtn = find.text('Calculadora Forense (Nuevo Riesgo)');
    expect(calcBtn, findsOneWidget);
    await tester.tap(calcBtn);
    await tester.pumpAndSettle();

    // Debe abrir el Modal
    expect(find.text('Calculadora Forense ISO 31000'), findsOneWidget);
    expect(find.textContaining('Score Cuantitativo ISO 31000:'), findsOneWidget);
    expect(find.text('Probabilidad (1 a 5):'), findsOneWidget);
    expect(find.text('Impacto (1 a 5):'), findsOneWidget);
    expect(find.text('Impacto Económico Estimado (Exposición Financiera)'), findsOneWidget);
    expect(find.text('Estrategia de Respuesta'), findsOneWidget);
    expect(find.text('Guardar Hallazgo ISO 31000'), findsOneWidget);
  });

  testWidgets('MainScreen navega al Módulo 7 Evaluación riesgos al pulsar en el menú lateral', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: MainScreen(),
        ),
      ),
    );

    await tester.pump();

    // Inicialmente está en Módulo 1 (Administración de auditorías)
    expect(find.byType(AuditManagementScreen), findsOneWidget);
    expect(find.byType(RiskEvaluationScreen), findsNothing);

    // Pulsar en el destino de "Evaluación riesgos" (índice 6)
    await tester.tap(find.text('Evaluación riesgos').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Ahora debe mostrar RiskEvaluationScreen en estado de carga
    expect(find.byType(RiskEvaluationScreen), findsOneWidget);
  });

  testWidgets('MainScreen navega al Módulo 8 Panel de riesgo al pulsar en el menú lateral', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: MainScreen(),
        ),
      ),
    );

    await tester.pump();

    // Inicialmente está en Módulo 1 (Administración de auditorías)
    expect(find.byType(AuditManagementScreen), findsOneWidget);
    expect(find.byType(RiskDashboardScreen), findsNothing);

    // Pulsar en el destino de "Panel de riesgo" (índice 7)
    await tester.tap(find.text('Panel de riesgo').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Ahora debe mostrar RiskDashboardScreen
    expect(find.byType(RiskDashboardScreen), findsOneWidget);
  });

  testWidgets('MLAnomaliesScreen implementa la arquitectura de tabla con Expanded, LayoutBuilder, Scrollbar, SingleChildScrollView y ConstrainedBox', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockAnomalies = [
      MLAnomalyModel(
        id: 'c1d31124-01dd-490c-8e60-bca55650e2c1',
        employeeDni: '12345678',
        employeeFullname: 'Juan Perez',
        employmentRegime: 'CAS',
        jobPosition: 'Auditor',
        departmentArea: 'OCI',
        baseSalary: 3000.0,
        overtimeAmount: 1500.0,
        bonusesAmount: 200.0,
        totalGrossIncome: 4700.0,
        pensionRetention: 470.0,
        essaludContribution: 423.0,
        judicialWithholding: 0.0,
        isAnomalousMl: true,
        mlAnomalyScore: 0.95,
        hasNormativeInfraction: true,
      ),
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: MLAnomaliesScreen(
              autoFetch: false,
              initialRecords: mockAnomalies,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Validar subtítulo principal con fontSize >= 16.0 y FontWeight.w500
    final subtitleFinder = find.text('Análisis Multivariable no Supervisado de Planillas y Detección de Outliers Financieros');
    expect(subtitleFinder, findsOneWidget);
    final Text subtitleWidget = tester.widget(subtitleFinder);
    expect(subtitleWidget.style?.fontSize, greaterThanOrEqualTo(16.0));
    expect(subtitleWidget.style?.fontWeight, equals(FontWeight.w500));

    // Validar la arquitectura exacta de la tabla:
    // DataTable está envuelto en ConstrainedBox, SingleChildScrollView, Scrollbar, LayoutBuilder y Expanded
    final dataTableFinder = find.byType(DataTable);
    expect(dataTableFinder, findsOneWidget);

    final constrainedBoxFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byType(ConstrainedBox),
    );
    expect(constrainedBoxFinder, findsWidgets);

    final horizontalScrollViewFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byWidgetPredicate(
        (w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
      ),
    );
    expect(horizontalScrollViewFinder, findsOneWidget);

    final scrollbarFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byType(Scrollbar),
    );
    expect(scrollbarFinder, findsWidgets);

    final layoutBuilderFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byType(LayoutBuilder),
    );
    expect(layoutBuilderFinder, findsWidgets);

    final expandedFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byType(Expanded),
    );
    expect(expandedFinder, findsWidgets);
  });

  testWidgets('RiskDashboardScreen muestra CircularProgressIndicator mientras sincroniza analítica', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: Scaffold(
            body: RiskDashboardScreen(autoFetch: true),
          ),
        ),
      ),
    );

    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Sincronizando analítica ejecutiva desde PostgreSQL...'), findsOneWidget);
  });

  testWidgets('RiskDashboardScreen renderiza barra superior, KPIs, gráficos LineChart/PieChart/BarChart y tabla Anti-Overflow con Top 5 Riesgos', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const mockDashboard = ExecutiveDashboardModel(
      kpis: DashboardKpisModel(
        totalExposure: 52200.0,
        activeFindings: 7,
        mitigationRate: 60.0,
      ),
      trendData: [
        TrendPeriodModel(period: 'Q1', financialExposure: 14500.0, solvedCount: 2),
        TrendPeriodModel(period: 'Q2', financialExposure: 18200.0, solvedCount: 1),
        TrendPeriodModel(period: 'Q3', financialExposure: 9500.0, solvedCount: 3),
        TrendPeriodModel(period: 'Q4', financialExposure: 10000.0, solvedCount: 0),
      ],
      riskDistribution: [
        RiskDistributionModel(level: 'Crítico', count: 3, percentage: 30.0),
        RiskDistributionModel(level: 'Alto', count: 4, percentage: 40.0),
        RiskDistributionModel(level: 'Medio', count: 2, percentage: 20.0),
        RiskDistributionModel(level: 'Bajo', count: 1, percentage: 10.0),
      ],
      findingTypes: [
        FindingTypeModel(type: 'IA', count: 4),
        FindingTypeModel(type: 'Leyes', count: 6),
      ],
      top5Risks: [
        TopRiskModel(
          id: '8cc806db-7ad7-4dcb-b769-17bac5642ce1',
          findingCode: 'HALL-2026-003',
          findingType: 'Normativo',
          employeeName: 'Ing. Roberto Silva Cárdenas',
          departmentArea: 'Gerencia de Obras',
          detail: 'Liquidación indebida de horas extra en obra pública',
          financialExposure: 14500.0,
          riskLevel: 'Crítico',
          status: 'Evaluado',
        ),
        TopRiskModel(
          id: '5e6749d0-7f14-404b-878b-59791599adb7',
          findingCode: 'HALL-2026-006',
          findingType: 'Normativo',
          employeeName: 'Arq. Miguel Ángel Torres',
          departmentArea: 'Gerencia de Obras',
          detail: 'Bonificación de productividad por encima del límite presupuestal',
          financialExposure: 11000.0,
          riskLevel: 'Crítico',
          status: 'Evaluado',
        ),
        TopRiskModel(
          id: '3bc86180-9ead-43c4-bb12-3da7ef51424c',
          findingCode: 'HALL-2026-004',
          findingType: 'Normativo',
          employeeName: 'Cap. Fernando Morales Rios',
          departmentArea: 'Seguridad Ciudadana',
          detail: 'Doble percepción salarial en servicio de serenazgo',
          financialExposure: 9200.0,
          riskLevel: 'Alto',
          status: 'Evaluado',
        ),
        TopRiskModel(
          id: 'dc705cee-b31b-4604-aeee-b7789534a3ce',
          findingCode: 'HALL-2026-002',
          findingType: 'Estadístico (ML)',
          employeeName: 'Jorge Ruiz',
          departmentArea: 'Recursos Humanos',
          detail: 'Desviación estadística atípica en horas complementarias',
          financialExposure: 8000.0,
          riskLevel: 'Alto',
          status: 'Evaluado',
        ),
        TopRiskModel(
          id: '1e6ffd85-4011-4e59-bdb6-04a4ff49f90e',
          findingCode: 'HALL-2026-005',
          findingType: 'Estadístico (ML)',
          employeeName: 'Lic. Patricia Vega Luna',
          departmentArea: 'Recursos Humanos',
          detail: 'Asignación de bonificación extraordinaria sin sustento',
          financialExposure: 6500.0,
          riskLevel: 'Alto',
          status: 'En Proceso',
        ),
      ],
    );

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: Scaffold(
            body: RiskDashboardScreen(
              initialData: mockDashboard,
              autoFetch: false,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Verificar Barra Superior de Filtros y Acción
    expect(find.text('Panel de Riesgo (Dashboard Ejecutivo)'), findsOneWidget);
    expect(find.text('Todas'), findsOneWidget);
    expect(find.text('Año 2026'), findsOneWidget);
    expect(find.text('Exportar Reporte PDF'), findsOneWidget);

    // Probar el botón Exportar Reporte PDF y verificar SnackBar verde
    await tester.tap(find.text('Exportar Reporte PDF'));
    await tester.pump();
    expect(find.text('Generando Reporte Ejecutivo...'), findsOneWidget);

    // 2. Verificar KPIs
    expect(find.text('Exposición Financiera Activa'), findsOneWidget);
    expect(find.text('S/ 52,200.00'), findsOneWidget);
    expect(find.text('Hallazgos Activos'), findsOneWidget);
    expect(find.text('7'), findsWidgets);
    expect(find.text('Tasa de Subsanación'), findsOneWidget);
    expect(find.text('60.0%'), findsOneWidget);

    // 3. Verificar Gráficos
    expect(find.byType(LineChart), findsOneWidget);
    expect(find.byType(PieChart), findsOneWidget);
    expect(find.byType(BarChart), findsOneWidget);

    // 4. Verificar Tabla Inferior (Top 5 Riesgos Activos) y arquitectura Anti-Overflow
    expect(find.text('Top 5 Riesgos Activos con Mayor Impacto Económico'), findsOneWidget);
    expect(find.text('Tipo Hallazgo'), findsOneWidget);
    expect(find.text('Empleado'), findsOneWidget);
    expect(find.text('Área'), findsOneWidget);
    expect(find.text('Impacto Detallado'), findsOneWidget);
    expect(find.text('Monto en Riesgo'), findsOneWidget);

    // Verificar datos en las celdas
    expect(find.text('Ing. Roberto Silva Cárdenas'), findsOneWidget);
    expect(find.text('Gerencia de Obras'), findsNWidgets(2));
    expect(find.text('S/ 14,500.00'), findsOneWidget);

    // Validar arquitectura Anti-Overflow: Expanded > LayoutBuilder > Scrollbar > SingleChildScrollView(horizontal) > ConstrainedBox > DataTable
    final dataTableFinder = find.byType(DataTable);
    expect(dataTableFinder, findsOneWidget);

    final constrainedBoxFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byType(ConstrainedBox),
    );
    expect(constrainedBoxFinder, findsWidgets);

    final horizontalScrollViewFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byWidgetPredicate(
        (w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
      ),
    );
    expect(horizontalScrollViewFinder, findsOneWidget);

    final scrollbarFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byType(Scrollbar),
    );
    expect(scrollbarFinder, findsWidgets);

    final layoutBuilderFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byType(LayoutBuilder),
    );
    expect(layoutBuilderFinder, findsWidgets);

    final expandedFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byType(Expanded),
    );
    expect(expandedFinder, findsWidgets);
  });

  testWidgets('FindingsManagementScreen muestra estado de carga inicial', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: Scaffold(
            body: FindingsManagementScreen(autoFetch: true),
          ),
        ),
      ),
    );

    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Cargando expediente de hallazgos y bitácora de auditoría...'), findsOneWidget);
  });

  testWidgets('FindingsManagementScreen renderiza KPIs (Activos, En Proceso, Fuera de Plazo en Naranja) y tabla Anti-Overflow con datos mock', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockFindings = [
      FindingModel.fromJson({
        'id': 'f-001',
        'audit_id': 'aud-001',
        'finding_code': 'HAL-2026-001',
        'employee_name': 'Ing. Roberto Silva Cárdenas',
        'department_area': 'Gerencia de Obras',
        'finding_type': 'Pagos duplicados',
        'condition_text': 'Se identificó duplicidad de asignación presupuestal',
        'criteria_text': 'D.L. 1057 y Ley General del Sistema Nacional de Presupuesto',
        'cause_text': 'Falta de validación previa en planillas',
        'effect_text': 'Perjuicio económico al erario municipal',
        'financial_exposure': 14500.0,
        'risk_level': 'Alto',
        'status': 'En Proceso',
        'notification_date': '2026-09-10T00:00:00',
        'deadline_date': '2026-09-25T00:00:00',
        'remediation_pdf_hash': null,
        'days_remaining': -4,
        'is_overdue': true,
        'logs': [
          {
            'id': 'log-001',
            'finding_id': 'f-001',
            'author_name': 'Auditor Líder CPC',
            'action_type': 'NOTIFICACION',
            'comment_text': 'Se cursó memorando formal de descargo a Gerencia de Obras.',
            'created_at': '2026-09-10T10:30:00',
          },
        ],
      }),
      FindingModel.fromJson({
        'id': 'f-002',
        'audit_id': 'aud-001',
        'finding_code': 'HAL-2026-002',
        'employee_name': 'Abog. Carlos Mendoza Ríos',
        'department_area': 'Asesoría Jurídica',
        'finding_type': 'Bonificación indebida',
        'condition_text': 'Pago de concepto no remunerativo sin sustento',
        'criteria_text': 'Informe Técnico SERVIR N° 045-2023',
        'cause_text': 'Interpretación errónea de convenio colectivo',
        'effect_text': 'Desbalance en cuenta de remuneraciones',
        'financial_exposure': 8200.0,
        'risk_level': 'Medio',
        'status': 'En Proceso',
        'notification_date': '2026-09-20T00:00:00',
        'deadline_date': '2026-12-15T00:00:00',
        'remediation_pdf_hash': null,
        'days_remaining': 11,
        'is_overdue': false,
        'logs': [],
      }),
      FindingModel.fromJson({
        'id': 'f-003',
        'audit_id': 'aud-001',
        'finding_code': 'HAL-2026-003',
        'employee_name': 'Lic. María Elena Torres',
        'department_area': 'Desarrollo Social',
        'finding_type': 'Inasistencia injustificada',
        'condition_text': 'Omisión de descuento por tardanzas reiteradas',
        'criteria_text': 'Reglamento Interno de Servidores Civiles (RIS)',
        'cause_text': 'Falla en integración de reloj biométrico',
        'effect_text': 'Pago por horas no laboradas',
        'financial_exposure': 1200.0,
        'risk_level': 'Bajo',
        'status': 'Cerrado',
        'notification_date': '2026-08-01T00:00:00',
        'deadline_date': '2026-08-20T00:00:00',
        'remediation_pdf_hash': 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
        'days_remaining': null,
        'is_overdue': false,
        'logs': [],
      }),
      FindingModel.fromJson({
        'id': 'f-004',
        'audit_id': 'aud-001',
        'finding_code': 'HAL-2026-004',
        'employee_name': 'Econ. Pedro Gómez Saldaña',
        'department_area': 'Administración y Finanzas',
        'finding_type': 'Riesgo de control',
        'condition_text': 'Ausencia de firmas de visto bueno en boletas CAS',
        'criteria_text': 'Directiva de Control Interno N° 006-2019-CG',
        'cause_text': 'Sobrecarga laboral en el cierre mensual',
        'effect_text': 'Debilidad del control previo concurrente',
        'financial_exposure': 0.0,
        'risk_level': 'Bajo',
        'status': 'Abierto',
        'notification_date': '2026-10-01T00:00:00',
        'deadline_date': '2026-10-06T00:00:00',
        'remediation_pdf_hash': null,
        'days_remaining': 2,
        'is_overdue': false,
        'logs': [],
      }),
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: FindingsManagementScreen(
              initialFindings: mockFindings,
              autoFetch: false,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Verificar KPIs
    // "Hallazgos Activos": 3 (HAL-001, HAL-002, HAL-004)
    expect(find.text('Hallazgos Activos'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    // "En Proceso": 2 (HAL-001, HAL-002)
    expect(find.text('En Proceso'), findsWidgets);
    expect(find.text('2'), findsWidgets);

    // "Hallazgos Fuera de Plazo" (Card Naranja): 1 (HAL-001: status == 'En Proceso' y deadline_date < Hoy)
    expect(find.text('Hallazgos Fuera de Plazo'), findsOneWidget);
    expect(find.text('1'), findsWidgets);

    // 2. Columnas de la tabla
    expect(find.text('Código'), findsOneWidget);
    expect(find.text('Empleado'), findsOneWidget);
    expect(find.text('Impacto'), findsOneWidget);
    expect(find.text('Estado'), findsWidgets);
    expect(find.text('Plazo (Días Restantes)'), findsOneWidget);
    expect(find.text('Acciones'), findsOneWidget);

    // 3. Verificar datos de filas
    expect(find.text('HAL-2026-001'), findsOneWidget);
    expect(find.text('Ing. Roberto Silva Cárdenas'), findsOneWidget);
    expect(find.text('S/ 14500.00'), findsOneWidget);

    // Si días < 0, pinta el texto del plazo de Rojo
    final overdueTextFinder = find.text('-4 días (Vencido)');
    expect(overdueTextFinder, findsOneWidget);
    final textWidget = tester.widget<Text>(overdueTextFinder);
    expect(textWidget.style?.color, const Color(0xFFD32F2F));

    // 4. Validar arquitectura Anti-Overflow: Expanded > LayoutBuilder > Scrollbar > SingleChildScrollView(horizontal) > ConstrainedBox > DataTable
    final dataTableFinder = find.byType(DataTable);
    expect(dataTableFinder, findsOneWidget);

    final constrainedBoxFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byType(ConstrainedBox),
    );
    expect(constrainedBoxFinder, findsWidgets);

    final horizontalScrollViewFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byWidgetPredicate(
        (w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
      ),
    );
    expect(horizontalScrollViewFinder, findsOneWidget);

    final scrollbarFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byType(Scrollbar),
    );
    expect(scrollbarFinder, findsWidgets);

    final layoutBuilderFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byType(LayoutBuilder),
    );
    expect(layoutBuilderFinder, findsWidgets);

    final expandedFinder = find.ancestor(
      of: dataTableFinder,
      matching: find.byType(Expanded),
    );
    expect(expandedFinder, findsWidgets);
  });

  testWidgets('FindingsManagementScreen abre modal de workflow, muestra logs, y restringe el cierre sin PDF hash', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockFinding = FindingModel.fromJson({
      'id': 'f-001',
      'audit_id': 'aud-001',
      'finding_code': 'HAL-2026-001',
      'employee_name': 'Ing. Roberto Silva Cárdenas',
      'department_area': 'Gerencia de Obras',
      'finding_type': 'Pagos duplicados',
      'condition_text': 'Se identificó duplicidad de asignación presupuestal',
      'criteria_text': 'D.L. 1057 y Ley General del Sistema Nacional de Presupuesto',
      'cause_text': 'Falta de validación previa en planillas',
      'effect_text': 'Perjuicio económico al erario municipal',
      'financial_exposure': 14500.0,
      'risk_level': 'Alto',
      'status': 'En Proceso',
      'notification_date': '2026-09-10T00:00:00',
      'deadline_date': '2026-09-25T00:00:00',
      'remediation_pdf_hash': null,
      'days_remaining': -4,
      'is_overdue': true,
      'logs': [
        {
          'id': 'log-001',
          'finding_id': 'f-001',
          'author_name': 'Auditor Líder CPC',
          'action_type': 'NOTIFICACION',
          'comment_text': 'Se cursó memorando formal de descargo a Gerencia de Obras.',
          'created_at': '2026-09-10T10:30:00',
        },
      ],
    });

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: FindingsManagementScreen(
              initialFindings: [mockFinding],
              autoFetch: false,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Abrir modal haciendo clic en "Gestionar"
    final gestionarButtonFinder = find.widgetWithText(ElevatedButton, 'Gestionar');
    expect(gestionarButtonFinder, findsOneWidget);
    await tester.ensureVisible(gestionarButtonFinder);
    await tester.pumpAndSettle();
    await tester.tap(gestionarButtonFinder);
    await tester.pumpAndSettle();

    // 2. Verificar títulos del modal
    expect(find.text('Workflow y Bitácora del Hallazgo'), findsOneWidget);
    expect(find.text('Empleado: Ing. Roberto Silva Cárdenas'), findsOneWidget);
    expect(find.text('Condición: Se identificó duplicidad de asignación presupuestal'), findsOneWidget);

    // 3. Verificar sección de log inmutable tipo chat
    expect(find.text('Bitácora Inmutable de Auditoría (Historial de Logs)'), findsOneWidget);
    expect(find.text('Auditor Líder CPC'), findsOneWidget);
    expect(find.text('NOTIFICACION: Se cursó memorando formal de descargo a Gerencia de Obras.'), findsOneWidget);

    // 4. Cambiar Dropdown de Estado a "Cerrado"
    final statusDropdownFinder = find.byWidgetPredicate(
      (w) => w is DropdownButton<String> && w.value == 'En Proceso',
    );
    expect(statusDropdownFinder, findsOneWidget);
    await tester.tap(statusDropdownFinder);
    await tester.pumpAndSettle();

    // Seleccionar 'Cerrado' en el menú desplegable
    final cerradoItemFinder = find.widgetWithText(DropdownMenuItem<String>, 'Cerrado').last;
    await tester.tap(cerradoItemFinder);
    await tester.pumpAndSettle();

    // 5. Restricción de Cierre (UX):
    // Debe mostrar inmediatamente el botón visible "Cargar Resolución/Sustento en PDF"
    expect(find.text('Cargar Resolución/Sustento en PDF'), findsOneWidget);
    expect(find.text('Requisito de Control: Sustento Digital Criptográfico'), findsOneWidget);

    // El botón "Guardar y Registrar Log" debe permanecer DESHABILITADO (onPressed == null)
    final saveButtonFinder = find.widgetWithText(ElevatedButton, 'Guardar y Registrar Log');
    expect(saveButtonFinder, findsOneWidget);
    final saveButton = tester.widget<ElevatedButton>(saveButtonFinder);
    expect(saveButton.onPressed, isNull);
  });

  testWidgets('MainScreen navega a FindingsManagementScreen en el índice 8 (Hallazgos)', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: MainScreen(),
        ),
      ),
    );

    await tester.pump();

    // Inicialmente está en Módulo 1 (Administración de auditorías)
    expect(find.byType(AuditManagementScreen), findsOneWidget);
    expect(find.byType(FindingsManagementScreen), findsNothing);

    // Buscar y seleccionar el módulo "Hallazgos" en el NavigationRail
    final hallazgosDestFinder = find.text('Hallazgos');
    expect(hallazgosDestFinder, findsWidgets);

    await tester.tap(hallazgosDestFinder.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Debe renderizar la pantalla FindingsManagementScreen
    expect(find.byType(FindingsManagementScreen), findsOneWidget);
  });

  testWidgets('AIReportsScreen muestra CircularProgressIndicator mientras sincroniza', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: Scaffold(
            body: AIReportsScreen(autoFetch: true),
          ),
        ),
      ),
    );

    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Cargando expediente de informe de auditoría e historial...'), findsOneWidget);
  });

  testWidgets('AIReportsScreen renderiza KPIs (Versión, Estado, Huella SHA-256), Split View con parámetros IA y editor', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockReport = ReportModel(
      id: 'rep-001',
      auditId: 'aud-001',
      reportTitle: 'Dictamen Final: Auditoría de Planillas CAS y 728',
      executiveSummary: 'Resumen ejecutivo de prueba sintetizado por IA.',
      fullReportContent: '## 1. Introducción y Alcance\nEvaluación de cumplimiento normativo.',
      modelUsed: 'GPT-4o (Audit-Tuned)',
      reportVersion: 'v1.2',
      reportStatus: 'En Revisión Humana',
      isFrozen: false,
      finalPdfHash: null,
      changelogs: [
        ReportChangeLogModel(
          id: 'log-001',
          reportId: 'rep-001',
          auditorName: 'Auditor Líder CPC',
          changeDescription: 'Ajuste manual del auditor en el texto del informe.',
          changedAt: DateTime(2026, 10, 4, 10, 30),
        ),
      ],
    );

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: AIReportsScreen(
              initialReport: mockReport,
              autoFetch: false,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Verificar KPIs
    expect(find.text('Versión Actual'), findsOneWidget);
    expect(find.text('v1.2'), findsOneWidget);

    expect(find.text('Estado del Informe'), findsOneWidget);
    expect(find.text('En Revisión Humana'), findsOneWidget);

    expect(find.text('Huella Criptográfica SHA-256'), findsOneWidget);
    expect(find.text('Pendiente de Firma'), findsOneWidget);

    // 2. Panel Izquierdo: Parámetros IA y Resumen Ejecutivo
    expect(find.text('Parámetros de Síntesis IA'), findsOneWidget);
    expect(find.text('Generar Borrador IA'), findsOneWidget);
    expect(find.text('Resumen ejecutivo de prueba sintetizado por IA.'), findsOneWidget);

    // 3. Panel Derecho: Editor y advertencia ISO 27001
    expect(find.text('Editor del Dictamen Final de Auditoría'), findsOneWidget);
    expect(find.text('Toda edición manual será registrada en el Historial de Auditoría (ISO 27001)'), findsOneWidget);
    expect(find.text('## 1. Introducción y Alcance\nEvaluación de cumplimiento normativo.'), findsOneWidget);
    expect(find.text('Ver Historial de Cambios (1)'), findsOneWidget);

    // 4. Botones de acción inferior
    expect(find.text('Guardar Borrador'), findsOneWidget);
    expect(find.text('Firmar Digitalmente y Cerrar Expediente'), findsOneWidget);
  });

  testWidgets('AIReportsScreen abre modal de Historial de Cambios (report_changelogs)', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockReport = ReportModel(
      id: 'rep-001',
      auditId: 'aud-001',
      reportTitle: 'Dictamen Final',
      executiveSummary: 'Resumen',
      fullReportContent: 'Cuerpo',
      changelogs: [
        ReportChangeLogModel(
          id: 'log-001',
          reportId: 'rep-001',
          auditorName: 'Auditor Líder CPC',
          changeDescription: 'Ajuste manual del auditor en el texto del informe.',
          changedAt: DateTime(2026, 10, 4, 10, 30),
        ),
      ],
    );

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: AIReportsScreen(
              initialReport: mockReport,
              autoFetch: false,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final historyButtonFinder = find.text('Ver Historial de Cambios (1)');
    expect(historyButtonFinder, findsOneWidget);
    await tester.ensureVisible(historyButtonFinder);
    await tester.pumpAndSettle();
    await tester.tap(historyButtonFinder);
    await tester.pumpAndSettle();

    expect(find.text('Historial de Auditoría y Cambios (ISO 27001)'), findsOneWidget);
    expect(find.text('Auditor Líder CPC'), findsOneWidget);
    expect(find.text('Ajuste manual del auditor en el texto del informe.'), findsOneWidget);
  });

  testWidgets('AIReportsScreen aplica Lógica de Inmutabilidad (Read-Only) cuando el informe está firmado/congelado', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockReport = ReportModel(
      id: 'rep-001',
      auditId: 'aud-001',
      reportTitle: 'Dictamen Final Firmado',
      executiveSummary: 'Resumen cerrado.',
      fullReportContent: 'Cuerpo cerrado inmutable.',
      modelUsed: 'GPT-4o (Audit-Tuned)',
      reportVersion: 'v1.3',
      reportStatus: 'Firmado/Emitido',
      isFrozen: true,
      finalPdfHash: '59be30f9a94fc3bf657bb053c5b6311c19246c0279786fb8000e7c1ed6436b7e',
      signedAt: DateTime(2026, 10, 4, 10, 20),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: AIReportsScreen(
              initialReport: mockReport,
              autoFetch: false,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Banner de Inmutabilidad presente
    expect(find.text('EXPEDIENTE CERRADO E INMUTABLE (MODO SOLO LECTURA)'), findsOneWidget);

    // 2. Hash mostrado en KPI
    expect(find.text('59be30f9a94fc3bf...'), findsOneWidget);
    expect(find.text('Firmado/Emitido'), findsOneWidget);

    // 3. Botones de Generar, Guardar y Firmar deben estar OCULTOS
    expect(find.text('Generar Borrador IA'), findsNothing);
    expect(find.text('Guardar Borrador'), findsNothing);
    expect(find.text('Firmar Digitalmente y Cerrar Expediente'), findsNothing);

    // 4. Muestra únicamente el botón central para "Descargar PDF Firmado"
    expect(find.text('Descargar PDF Firmado y Certificado'), findsOneWidget);

    // 5. Los TextFields deben ser readOnly
    final textFields = tester.widgetList<TextField>(find.byType(TextField));
    for (final tf in textFields) {
      expect(tf.readOnly, isTrue);
    }
  });

  testWidgets('MainScreen navega a AIReportsScreen en el índice 9 (IA generativa)', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: MainScreen(),
        ),
      ),
    );

    await tester.pump();

    // Inicialmente está en Módulo 1 (Administración de auditorías)
    expect(find.byType(AuditManagementScreen), findsOneWidget);
    expect(find.byType(AIReportsScreen), findsNothing);

    // Buscar y seleccionar el módulo "IA generativa" en el NavigationRail
    final iaGenDestFinder = find.text('IA generativa');
    expect(iaGenDestFinder, findsWidgets);

    await tester.tap(iaGenDestFinder.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Debe renderizar la pantalla AIReportsScreen
    expect(find.byType(AIReportsScreen), findsOneWidget);
  });

  testWidgets('RiskEvaluationScreen botón Actualizar ejecuta llamada limpia de recarga', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockRisks = [
      RiskModel(
        id: '7b7b1234-abcd-4ef0-9123-123456789abc',
        auditId: '11111111-2222-3333-4444-555555555555',
        payrollEvidenceId: '22222222-3333-4444-5555-666666666666',
        findingCode: 'HALL-2026-001',
        findingType: 'Normativo',
        riskProbability: 3,
        riskImpact: 3,
        riskScore: 9,
        riskLevel: 'Medio',
        conditionText: 'Desviación en cálculo salarial',
        criteriaText: 'Directiva interna N° 004-2026',
        causeText: 'Falta de validación biométrica',
        effectText: 'Sobrepago de horas extras',
        recommendationText: 'Descontar en siguiente planilla',
        status: 'Activo',
        assignedOffice: 'Subgerencia de Recursos Humanos',
        financialExposure: 3500.0,
        responseStrategy: 'Mitigar',
        employeeFullname: 'RODRIGUEZ PEREZ, JUAN CARLOS',
        employeeDni: '44556677',
      )
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: RiskEvaluationScreen(
              autoFetch: false,
              initialRisks: mockRisks,
            ),
          ),
        ),
      ),
    );

    await tester.pump();

    // Localizar botón 'Actualizar'
    final refreshBtn = find.widgetWithText(OutlinedButton, 'Actualizar');
    expect(refreshBtn, findsOneWidget);

    await tester.tap(refreshBtn);
    await tester.pump();

    // El estado de carga se activa limpiamente
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('RiskDashboardScreen botón Actualizar ejecuta recarga limpia de KPIs', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const mockData = ExecutiveDashboardModel(
      kpis: DashboardKpisModel(
        totalExposure: 25400.0,
        activeFindings: 5,
        mitigationRate: 80.0,
      ),
      trendData: [
        TrendPeriodModel(period: 'Q1', financialExposure: 10000.0, solvedCount: 2),
      ],
      riskDistribution: [
        RiskDistributionModel(level: 'Crítico', count: 1, percentage: 20.0),
        RiskDistributionModel(level: 'Alto', count: 1, percentage: 20.0),
        RiskDistributionModel(level: 'Medio', count: 2, percentage: 40.0),
        RiskDistributionModel(level: 'Bajo', count: 1, percentage: 20.0),
      ],
      findingTypes: [
        FindingTypeModel(type: 'Normativo', count: 3),
      ],
      top5Risks: [],
    );

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: Scaffold(
            body: RiskDashboardScreen(
              autoFetch: false,
              initialData: mockData,
            ),
          ),
        ),
      ),
    );

    await tester.pump();

    // Localizar botón 'Actualizar'
    final refreshBtn = find.widgetWithText(OutlinedButton, 'Actualizar');
    expect(refreshBtn, findsOneWidget);

    await tester.tap(refreshBtn);
    await tester.pump();

    // El estado de carga se activa limpiamente
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('FindingsManagementScreen muestra Pendiente de notificación y activa plazo al gestionar estado', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockFindingWithoutNotif = FindingModel.fromJson({
      'id': 'f-002',
      'audit_id': 'aud-001',
      'finding_code': 'HAL-2026-002',
      'employee_name': 'Dra. María Gonzales Flores',
      'department_area': 'Recursos Humanos',
      'finding_type': 'Horas Extras Excesivas',
      'condition_text': 'Se detectaron 45 horas extras sin resolución previa',
      'criteria_text': 'Reglamento Interno de Trabajo',
      'cause_text': 'Falta de supervisión',
      'effect_text': 'Sobrecosto operativo',
      'financial_exposure': 3200.0,
      'risk_level': 'Medio',
      'status': 'Abierto',
      'notification_date': null,
      'deadline_date': null,
      'remediation_pdf_hash': null,
      'days_remaining': null,
      'is_overdue': false,
      'logs': [],
    });

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: FindingsManagementScreen(
              initialFindings: [mockFindingWithoutNotif],
              autoFetch: false,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Verificar que la tabla muestra 'Pendiente de notificación'
    expect(find.text('Pendiente de notificación'), findsOneWidget);

    // 2. Abrir modal
    final gestionarButtonFinder = find.widgetWithText(ElevatedButton, 'Gestionar');
    expect(gestionarButtonFinder, findsOneWidget);
    await tester.ensureVisible(gestionarButtonFinder);
    await tester.pumpAndSettle();
    await tester.tap(gestionarButtonFinder);
    await tester.pumpAndSettle();

    // 3. Modal muestra 'Notificado: Pendiente de notificación' y 'Plazo límite: Sin fecha límite'
    expect(find.text('Notificado: Pendiente de notificación'), findsOneWidget);
    expect(find.text('Plazo límite: Sin fecha límite'), findsOneWidget);
  });
}

