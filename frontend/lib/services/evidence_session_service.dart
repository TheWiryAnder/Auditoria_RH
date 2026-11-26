/// Servicio para la gestión de la sesión de evidencia activa en memoria.
/// Almacena de forma global el ID del archivo de evidencia cargado y firmado
/// en el Módulo 3 durante la sesión actual del auditor.
class EvidenceSessionService {
  static String? _currentEvidenceId;
  static String? _currentEvidenceFileName;

  /// Retorna el ID de la evidencia cargada en la sesión actual, o null si no se ha cargado ninguna.
  static String? get currentEvidenceId => _currentEvidenceId;

  /// Retorna el nombre del archivo de evidencia cargado en la sesión actual.
  static String? get currentEvidenceFileName => _currentEvidenceFileName;

  /// Establece la evidencia activa tras subir y firmar un archivo en el Módulo 3.
  static void setEvidence({required String evidenceId, String? fileName}) {
    _currentEvidenceId = evidenceId.trim().isEmpty ? null : evidenceId.trim();
    _currentEvidenceFileName = fileName;
  }

  /// Limpia la evidencia activa (por ejemplo, al cerrar sesión o iniciar un nuevo ciclo).
  static void clear() {
    _currentEvidenceId = null;
    _currentEvidenceFileName = null;
  }

  /// Indica si existe una evidencia activa cargada en la sesión actual.
  static bool get hasActiveEvidence =>
      _currentEvidenceId != null && _currentEvidenceId!.trim().isNotEmpty;
}
