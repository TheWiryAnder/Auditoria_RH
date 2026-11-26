import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/config/api_config.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../../services/auth_service.dart';

/// Pantalla moderna y responsiva de inicio de sesión para la
/// Plataforma de Inteligencia Artificial para Auditoría de Sistemas (RRHH)
/// Municipalidad Distrital de Nueva Cajamarca.
/// 
/// Integra el asset institucional logo_mdnc.png, tipografía aumentada para alta
/// accesibilidad y autenticación real vía HTTP (x-www-form-urlencoded).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isPasswordVisible = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Realiza la petición POST HTTP real hacia el backend FastAPI
  /// enviando credenciales en formato x-www-form-urlencoded (OAuth2).
  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    final username = _usernameController.text.trim();
    final password = _passwordController.text;

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.apiV1}/login'),
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
          'Accept': 'application/json',
        },
        body: {
          'username': username,
          'password': password,
        },
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(utf8.decode(response.bodyBytes));
        final token = data['access_token'];

        // Guardar el Token JWT en SharedPreferences
        if (token != null) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('jwt_token', token.toString());
          await AuthService.saveToken(token.toString());
        }

        // Imprimir token en consola según requerimiento
        // ignore: avoid_print
        print('Token de autenticación recibido y guardado en SharedPreferences: $token');

        if (!mounted) return;

        // Navegar a la pantalla principal
        Navigator.pushReplacementNamed(context, '/main');
      } else {
        // Extraer mensaje de error devuelto por FastAPI si existe
        String errorMessage = 'Error al iniciar sesión (${response.statusCode})';
        try {
          final errorData = json.decode(utf8.decode(response.bodyBytes));
          if (errorData is Map && errorData.containsKey('detail')) {
            errorMessage = errorData['detail'].toString();
          }
        } catch (_) {
          // Si no es JSON legible, mantener mensaje general
        }

        _showErrorSnackBar(errorMessage);
      }
    } catch (e) {
      if (!mounted) return;
      _showErrorSnackBar('No se pudo conectar con el servidor: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.white, size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: Colors.white),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFFD32F2F),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth >= 900;

          return Stack(
            children: [
              // Contenido principal responsivo
              Center(
                child: isDesktop
                    ? _buildDesktopLayout(colorScheme, isDark)
                    : _buildMobileLayout(colorScheme, isDark),
              ),

              // Botón flotante para alternar modo claro / oscuro
              Positioned(
                top: 24,
                right: 24,
                child: Consumer<ThemeProvider>(
                  builder: (context, themeProvider, _) {
                    return IconButton.filledTonal(
                      iconSize: 24,
                      icon: Icon(
                        themeProvider.isDarkMode
                            ? Icons.light_mode_outlined
                            : Icons.dark_mode_outlined,
                      ),
                      tooltip: themeProvider.isDarkMode
                          ? 'Cambiar a modo claro'
                          : 'Cambiar a modo oscuro',
                      onPressed: () {
                        themeProvider.toggleTheme(!themeProvider.isDarkMode);
                      },
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Vista de escritorio (dos columnas: identidad institucional + formulario)
  Widget _buildDesktopLayout(ColorScheme colorScheme, bool isDark) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 40, vertical: 30),
      constraints: const BoxConstraints(maxWidth: 1080, maxHeight: 680),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.08),
            blurRadius: 32,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Row(
          children: [
            // Columna Izquierda: Banner Institucional con Logo Oficial
            Expanded(
              flex: 5,
              child: _buildInstitutionalBanner(isDark),
            ),

            // Columna Derecha: Formulario de Autenticación
            Expanded(
              flex: 5,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 40),
                child: Center(
                  child: SingleChildScrollView(
                    child: _buildLoginForm(colorScheme, isDark),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Vista compacta para móviles y tablets
  Widget _buildMobileLayout(ColorScheme colorScheme, bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 460),
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Logo oficial de la Municipalidad Distrital de Nueva Cajamarca
              _buildMunicipalLogo(height: 95),
              const SizedBox(height: 18),
              Text(
                'MUNICIPALIDAD DISTRITAL\nDE NUEVA CAJAMARCA',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  height: 1.25,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Plataforma de Inteligencia Artificial\npara Auditoría de Sistemas (RRHH)',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                  color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                ),
              ),
              const SizedBox(height: 28),
              _buildLoginForm(colorScheme, isDark),
            ],
          ),
        ),
      ),
    );
  }

  /// Banner Institucional con degradado y diseño integrado en un solo bloque central corporativo
  Widget _buildInstitutionalBanner(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 36),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  const Color(0xFF1B2C15),
                  const Color(0xFF131D0F),
                ]
              : [
                  const Color(0xFF7CB342),
                  const Color(0xFF558B2F),
                ],
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 1. Logo imponente de la Municipalidad (100 - 120 px de alto)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.18),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: _buildMunicipalLogo(height: 110),
          ),
          const SizedBox(height: 20),

          // 2. Nombre de la Municipalidad en fuente grande (24pt), en negrita y centrado
          const Text(
            'MUNICIPALIDAD DISTRITAL\nDE NUEVA CAJAMARCA',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
              height: 1.25,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 14),

          // 3. Subtítulo elegante justo debajo (20pt)
          const Text(
            'Plataforma de Inteligencia Artificial\npara Auditoría de Sistemas',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
              height: 1.3,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 12),

          // Distintivo de auditoría de RRHH
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
            ),
            child: const Text(
              'Gestión de Recursos Humanos (RRHH)',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 28),

          // 4. Chips informativos en la parte inferior del bloque central
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              _buildFeatureChip('10 Módulos Integrados'),
              _buildFeatureChip('Machine Learning'),
              _buildFeatureChip('Control RBAC'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Colors.white),
      ),
    );
  }

  /// Logo institucional cargado desde assets con fallback seguro
  Widget _buildMunicipalLogo({required double height}) {
    return Image.asset(
      'assets/images/logo_mdnc.png',
      height: height,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) {
        // Fallback elegante en caso de problemas con la imagen
        return Icon(
          Icons.account_balance,
          size: height,
          color: Theme.of(context).colorScheme.primary,
        );
      },
    );
  }

  /// Formulario de Login con tipografía aumentada (+2 a +4 pt)
  Widget _buildLoginForm(ColorScheme colorScheme, bool isDark) {
    final textPrimary = colorScheme.onSurface;
    final textSecondary = isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary;

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Título principal con tipografía aumentada
          Text(
            'Iniciar Sesión',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: textPrimary,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Ingrese sus credenciales de auditor para acceder al sistema.',
            style: TextStyle(
              fontSize: 16,
              color: textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 32),

          // Campo de Usuario con tipografía aumentada
          Text(
            'Usuario',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _usernameController,
            enabled: !_isLoading,
            style: TextStyle(fontSize: 17, color: textPrimary),
            decoration: const InputDecoration(
              hintText: 'Ej. auditor.principal',
              prefixIcon: Icon(Icons.person_outline, size: 24),
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Por favor ingrese su nombre de usuario';
              }
              return null;
            },
          ),
          const SizedBox(height: 24),

          // Campo de Contraseña con tipografía aumentada
          Text(
            'Contraseña',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _passwordController,
            obscureText: !_isPasswordVisible,
            enabled: !_isLoading,
            style: TextStyle(fontSize: 17, color: textPrimary),
            decoration: InputDecoration(
              hintText: '••••••••',
              prefixIcon: const Icon(Icons.lock_outline, size: 24),
              suffixIcon: IconButton(
                iconSize: 24,
                icon: Icon(
                  _isPasswordVisible
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () {
                  setState(() {
                    _isPasswordVisible = !_isPasswordVisible;
                  });
                },
              ),
            ),
            onFieldSubmitted: (_) => _handleLogin(),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Por favor ingrese su contraseña';
              }
              return null;
            },
          ),
          const SizedBox(height: 36),

          // Botón "Ingresar" con tipografía aumentada y estado de carga
          SizedBox(
            height: 56,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _handleLogin,
              child: _isLoading
                  ? const SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                        strokeWidth: 3.0,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.login, size: 22),
                        SizedBox(width: 12),
                        Text(
                          'Ingresar',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
