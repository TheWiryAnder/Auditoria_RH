import 'package:shared_preferences/shared_preferences.dart';
import 'package:frontend/services/evidence_session_service.dart';

/// Servicio para la persistencia y gestión del token JWT de sesión
/// utilizando `shared_preferences`.
class AuthService {
  static const String _tokenKey = 'jwt_token';
  static String? _cachedToken;

  /// Guarda el token JWT de acceso tras un inicio de sesión exitoso.
  static Future<void> saveToken(String token) async {
    _cachedToken = token;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tokenKey, token);
    } catch (_) {
      // Fallback a caché en memoria si SharedPreferences no está disponible
    }
  }

  /// Recupera el token JWT almacenado.
  static Future<String?> getToken() async {
    if (_cachedToken != null && _cachedToken!.isNotEmpty) {
      return _cachedToken;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      _cachedToken = prefs.getString(_tokenKey);
      return _cachedToken;
    } catch (_) {
      return _cachedToken;
    }
  }

  /// Elimina el token de sesión (logout) y resetea la evidencia activa.
  static Future<void> clearToken() async {
    _cachedToken = null;
    EvidenceSessionService.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_tokenKey);
    } catch (_) {
      // Ignorar error al limpiar
    }
  }

  /// Verifica si existe una sesión activa con token.
  static Future<bool> hasToken() async {
    final token = await getToken();
    return token != null && token.isNotEmpty;
  }
}
