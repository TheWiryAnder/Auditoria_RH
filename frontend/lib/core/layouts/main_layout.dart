import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme/app_theme.dart';
import '../theme/theme_provider.dart';
import '../../services/auth_service.dart';
import '../../modules/audits/audit_management_screen.dart';
import '../../modules/inventory/system_inventory_screen.dart';
import '../../modules/evidence/evidence_collection_screen.dart';
import '../../modules/analysis/ai_analysis_screen.dart';
import '../../modules/rules/rules_engine_screen.dart';
import '../../modules/anomalies/ml_anomalies_screen.dart';
import '../../modules/risks/risk_evaluation_screen.dart';
import '../../modules/dashboard/risk_dashboard_screen.dart';
import '../../modules/findings/findings_management_screen.dart';
import '../../modules/reports/ai_reports_screen.dart';
import '../../services/audit_session_provider.dart';

/// Modelo de datos para representar cada uno de los 10 módulos de la plataforma
class ModuleItem {
  final String title;
  final IconData icon;
  final String subtitle;

  const ModuleItem({
    required this.title,
    required this.icon,
    required this.subtitle,
  });
}

/// Catálogo oficial de los 10 módulos solicitados para la Plataforma de Inteligencia Artificial
/// Municipalidad Distrital de Nueva Cajamarca (MDNC)
const List<ModuleItem> platformModules = [
  ModuleItem(
    title: 'Administración de auditorías',
    icon: Icons.folder_shared,
    subtitle: 'Planificación, alcance, asignación de equipos y expedientes',
  ),
  ModuleItem(
    title: 'Inventario',
    icon: Icons.storage,
    subtitle: 'Inventario de activos de TI, bases de datos y repositorios de RRHH',
  ),
  ModuleItem(
    title: 'Evidencias',
    icon: Icons.attachment,
    subtitle: 'Ingesta y hash SHA-256 de planillas, contratos y marcaciones biométricas',
  ),
  ModuleItem(
    title: 'Análisis IA',
    icon: Icons.auto_awesome,
    subtitle: 'Cruce algorítmico y validaciones automáticas de datos',
  ),
  ModuleItem(
    title: 'Motor reglas',
    icon: Icons.rule,
    subtitle: 'Verificación de directivas normativas y límites legales de remuneración',
  ),
  ModuleItem(
    title: 'Motor anomalías',
    icon: Icons.query_stats,
    subtitle: 'Modelos no supervisados de Machine Learning para detección de atípicos',
  ),
  ModuleItem(
    title: 'Evaluación riesgos',
    icon: Icons.warning_amber,
    subtitle: 'Matriz cuantitativa y cualitativa de probabilidad e impacto',
  ),
  ModuleItem(
    title: 'Panel de riesgo',
    icon: Icons.dashboard,
    subtitle: 'Dashboard ejecutivo de KPIs de auditoría interna y alertas tempranas',
  ),
  ModuleItem(
    title: 'Hallazgos',
    icon: Icons.fact_check,
    subtitle: 'Condición, criterio, causa, efecto y recomendaciones del auditor',
  ),
  ModuleItem(
    title: 'IA generativa',
    icon: Icons.psychology,
    subtitle: 'Generación asistida con IA de resúmenes ejecutivos y dictámenes finales',
  ),
];

/// Layout principal responsivo de la plataforma.
/// 
/// Incorpora un NavigationRail responsivo con soporte de accesibilidad para adultos mayores
/// (fontSize: 16, fontWeight: FontWeight.w600), logotipo de Nueva Cajamarca en el leading,
/// alternador de tema claro/oscuro con `Consumer<ThemeProvider>` y botón de cierre de sesión en el trailing.
class MainLayout extends StatefulWidget {
  const MainLayout({super.key});

  @override
  State<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends State<MainLayout> {
  int _selectedIndex = 0;
  int _navVersion = 0;
  bool _isExtended = true;

  void _onDestinationSelected(int index) {
    setState(() {
      _selectedIndex = index;
      _navVersion++;
    });
  }

  Future<void> _handleLogout() async {
    await AuthService.clearToken();
    if (mounted) {
      Navigator.pushReplacementNamed(context, '/login');
    }
  }

  /// Construye la pantalla activa asegurando el refresco de datos (fetchData) al seleccionar en el menú
  Widget _buildActiveModuleScreen(
    int index,
    ModuleItem selectedModule,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    switch (index) {
      case 0:
        return const AuditManagementScreen();
      case 1:
        return const SystemInventoryScreen();
      case 2:
        return const EvidenceCollectionScreen();
      case 3:
        return const AIAnalysisScreen();
      case 4:
        return const RulesEngineScreen();
      case 5:
        return const MLAnomaliesScreen();
      case 6:
        // Regenera el widget y su State con una nueva clave para forzar la recarga limpia de datos
        return RiskEvaluationScreen(key: ValueKey('risk_evaluation_$_navVersion'));
      case 7:
        // Regenera el widget y su State con una nueva clave para forzar la recarga limpia de KPIs
        return RiskDashboardScreen(key: ValueKey('risk_dashboard_$_navVersion'));
      case 8:
        return const FindingsManagementScreen();
      case 9:
        AuditSessionProvider? session;
        try {
          session = Provider.of<AuditSessionProvider?>(context);
        } catch (_) {}
        final activeId = session?.activeAuditId;
        return AIReportsScreen(
          key: ValueKey('ai_reports_${activeId ?? "default"}_$_navVersion'),
          auditId: activeId,
        );
      default:
        return _buildDynamicContentArea(selectedModule, colorScheme, isDark);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 900;
        final selectedModule = platformModules[_selectedIndex];

        // En pantallas móviles usamos Scaffold con Drawer
        if (isMobile) {
          return Scaffold(
            appBar: AppBar(
              title: Text(
                selectedModule.title,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              centerTitle: false,
              actions: [
                Consumer<ThemeProvider>(
                  builder: (context, themeProvider, _) {
                    return IconButton(
                      icon: Icon(
                        themeProvider.isDarkMode ? Icons.light_mode : Icons.dark_mode,
                      ),
                      tooltip: themeProvider.isDarkMode ? 'Modo Claro' : 'Modo Oscuro',
                      onPressed: () => themeProvider.toggleTheme(!themeProvider.isDarkMode),
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.logout),
                  tooltip: 'Cerrar sesión',
                  onPressed: _handleLogout,
                ),
              ],
            ),
            drawer: _buildMobileDrawer(colorScheme, isDark),
            body: _buildActiveModuleScreen(_selectedIndex, selectedModule, colorScheme, isDark),
          );
        }

        // En pantallas medianas y de escritorio usamos Row con NavigationRail y Expanded
        final autoExtend = constraints.maxWidth >= 1200;
        final showExtended = autoExtend && _isExtended;

        return Scaffold(
          body: Row(
            children: [
              // Barra de navegación lateral (NavigationRail responsivo)
              _buildNavigationRailSection(
                showExtended: showExtended,
                colorScheme: colorScheme,
                isDark: isDark,
              ),

              // Divisor vertical
              VerticalDivider(
                width: 1,
                thickness: 1,
                color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
              ),

              // Área de contenido dinámico principal con recarga forzada
              Expanded(
                child: _buildActiveModuleScreen(_selectedIndex, selectedModule, colorScheme, isDark),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Construye la sección del NavigationRail integrada directamente en el Row
  Widget _buildNavigationRailSection({
    required bool showExtended,
    required ColorScheme colorScheme,
    required bool isDark,
  }) {
    return NavigationRail(
      selectedIndex: _selectedIndex,
      onDestinationSelected: _onDestinationSelected,
      extended: showExtended,
      minWidth: 88,
      minExtendedWidth: 320,
      backgroundColor: colorScheme.surface,
      indicatorColor: colorScheme.primary.withValues(alpha: isDark ? 0.25 : 0.18),
      selectedIconTheme: IconThemeData(color: colorScheme.primary, size: 26),
      unselectedIconTheme: IconThemeData(
        color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
        size: 24,
      ),
      // MEJORA DE ACCESIBILIDAD PARA ADULTOS MAYORES (fontSize: 16, fontWeight: FontWeight.w600)
      selectedLabelTextStyle: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: colorScheme.primary,
      ),
      unselectedLabelTextStyle: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
      ),
      // LEADING CON LOGO OFICIAL
      leading: _buildRailLeading(showExtended, colorScheme, isDark),
      // TRAILING CON ALTERNADOR DE TEMA Y BOTÓN CERRAR SESIÓN
      trailing: Expanded(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: _buildRailTrailing(showExtended, colorScheme, isDark),
        ),
      ),
      // LOS 10 MÓDULOS DE LA PLATAFORMA
      destinations: platformModules.map((module) {
        return NavigationRailDestination(
          icon: Icon(module.icon),
          selectedIcon: Icon(module.icon),
          label: Text(module.title),
          padding: const EdgeInsets.symmetric(vertical: 4),
        );
      }).toList(),
    );
  }

  /// Cabecera del NavigationRail con Logo oficial de la Municipalidad (assets/images/logo_mdnc.png)
  Widget _buildRailLeading(bool showExtended, ColorScheme colorScheme, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      child: showExtended
          ? SizedBox(
              width: 290,
              child: Row(
                children: [
                  // Logo oficial de la municipalidad con fondo protector de contraste
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.1),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Image.asset(
                      'assets/images/logo_mdnc.png',
                      height: 40,
                      width: 40,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) =>
                          Icon(Icons.account_balance, color: colorScheme.primary, size: 30),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'NUEVA CAJAMARCA',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            color: colorScheme.primary,
                          ),
                        ),
                        Text(
                          'Auditoría RRHH • IA',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(_isExtended ? Icons.menu_open : Icons.menu, size: 22),
                    tooltip: _isExtended ? 'Colapsar menú' : 'Expandir menú',
                    onPressed: () {
                      setState(() {
                        _isExtended = !_isExtended;
                      });
                    },
                  ),
                ],
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Image.asset(
                    'assets/images/logo_mdnc.png',
                    height: 36,
                    width: 36,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) =>
                        Icon(Icons.account_balance, color: colorScheme.primary, size: 28),
                  ),
                ),
                const SizedBox(height: 6),
                IconButton(
                  icon: const Icon(Icons.menu, size: 22),
                  tooltip: 'Expandir menú',
                  onPressed: () {
                    setState(() {
                      _isExtended = true;
                    });
                  },
                ),
              ],
            ),
    );
  }

  /// Pie del NavigationRail con Alternador de Tema (`Consumer<ThemeProvider>`) y Botón "Cerrar sesión"
  Widget _buildRailTrailing(bool showExtended, ColorScheme colorScheme, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Alternador de Tema Claro / Oscuro con Consumer<ThemeProvider>
          Consumer<ThemeProvider>(
            builder: (context, themeProvider, _) {
              final isDarkMode = themeProvider.isDarkMode;

              if (showExtended) {
                return Container(
                  width: 290,
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF252525) : const Color(0xFFF0F0F0),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isDarkMode ? Icons.dark_mode : Icons.light_mode,
                            size: 20,
                            color: isDarkMode ? const Color(0xFFAED581) : const Color(0xFF689F38),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            isDarkMode ? 'Modo Oscuro' : 'Modo Claro',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      Switch(
                        value: isDarkMode,
                        activeThumbColor: const Color(0xFFAED581),
                        onChanged: (val) => themeProvider.toggleTheme(val),
                      ),
                    ],
                  ),
                );
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: IconButton(
                  icon: Icon(
                    isDarkMode ? Icons.dark_mode : Icons.light_mode,
                    color: isDarkMode ? const Color(0xFFAED581) : const Color(0xFF689F38),
                  ),
                  tooltip: isDarkMode ? 'Modo Oscuro (clic para Claro)' : 'Modo Claro (clic para Oscuro)',
                  onPressed: () => themeProvider.toggleTheme(!isDarkMode),
                ),
              );
            },
          ),

          // Botón "Cerrar sesión"
          if (showExtended)
            SizedBox(
              width: 290,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _handleLogout,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD32F2F).withValues(alpha: isDark ? 0.2 : 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFFD32F2F).withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.logout, size: 20, color: Color(0xFFD32F2F)),
                      SizedBox(width: 10),
                      Text(
                        'Cerrar sesión',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFD32F2F),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.logout, color: Color(0xFFD32F2F)),
              tooltip: 'Cerrar sesión',
              onPressed: _handleLogout,
            ),
        ],
      ),
    );
  }

  /// Drawer para dispositivos móviles
  Widget _buildMobileDrawer(ColorScheme colorScheme, bool isDark) {
    return Drawer(
      backgroundColor: colorScheme.surface,
      child: Column(
        children: [
          DrawerHeader(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [const Color(0xFF1B2C15), const Color(0xFF131D0F)]
                    : [const Color(0xFF7CB342), const Color(0xFF558B2F)],
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Image.asset(
                    'assets/images/logo_mdnc.png',
                    height: 52,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) =>
                        const Icon(Icons.account_balance, color: Colors.green, size: 40),
                  ),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'MUNICIPALIDAD',
                        style: TextStyle(fontSize: 11, color: Colors.white70, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'NUEVA CAJAMARCA',
                        style: TextStyle(fontSize: 16, color: Colors.white, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'Auditoría RRHH • IA',
                        style: TextStyle(fontSize: 12, color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: platformModules.length,
              itemBuilder: (context, index) {
                final module = platformModules[index];
                final isSelected = index == _selectedIndex;

                return ListTile(
                  leading: Icon(
                    module.icon,
                    color: isSelected
                        ? colorScheme.primary
                        : (isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary),
                  ),
                  title: Text(
                    module.title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: isSelected ? colorScheme.primary : colorScheme.onSurface,
                    ),
                  ),
                  selected: isSelected,
                  selectedTileColor: colorScheme.primary.withValues(alpha: 0.12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  onTap: () {
                    _onDestinationSelected(index);
                    Navigator.of(context).pop(); // Cierra el Drawer
                  },
                );
              },
            ),
          ),
          const Divider(height: 1),
          // Alternador en Drawer
          Consumer<ThemeProvider>(
            builder: (context, themeProvider, _) {
              return ListTile(
                leading: Icon(
                  themeProvider.isDarkMode ? Icons.dark_mode : Icons.light_mode,
                  color: colorScheme.primary,
                ),
                title: Text(
                  themeProvider.isDarkMode ? 'Modo Oscuro' : 'Modo Claro',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                ),
                trailing: Switch(
                  value: themeProvider.isDarkMode,
                  activeThumbColor: colorScheme.primary,
                  onChanged: (val) => themeProvider.toggleTheme(val),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.logout, color: Color(0xFFD32F2F)),
            title: const Text(
              'Cerrar sesión',
              style: TextStyle(color: Color(0xFFD32F2F), fontWeight: FontWeight.bold, fontSize: 16),
            ),
            onTap: _handleLogout,
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  /// Área provisional para los módulos 2 al 10 mientras se implementan
  Widget _buildDynamicContentArea(ModuleItem module, ColorScheme colorScheme, bool isDark) {
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      width: double.infinity,
      height: double.infinity,
      padding: const EdgeInsets.all(24),
      child: Center(
        child: SingleChildScrollView(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 720),
            padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 40),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Contenedor circular con el ícono del módulo
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: isDark ? 0.2 : 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: colorScheme.primary.withValues(alpha: 0.35),
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    module.icon,
                    size: 54,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 24),

                // Número de módulo e indicador
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'MÓDULO ${_selectedIndex + 1} DE 10',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.0,
                      color: colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Nombre del módulo
                Text(
                  module.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 12),

                // Subtítulo descriptivo
                Text(
                  module.subtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 28),

                // Badge informativo
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF2C2C2C) : const Color(0xFFF5F5F5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.info_outline, size: 18, color: Colors.blueAccent),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Módulo en desarrollo • Seleccione "Administración de auditorías" para interactuar',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
