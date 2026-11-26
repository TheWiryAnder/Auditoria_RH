import 'package:flutter/foundation.dart';
import '../models/audit_model.dart';

/// Provider de estado global para la gestión del expediente de auditoría activo (Módulo 1 a 10).
/// Permite mantener sincronizado el `activeAuditId` y `activeAuditCode` a lo largo
/// de la navegación entre los distintos módulos del sistema (ISO 27001 / ISO 31000).
class AuditSessionProvider extends ChangeNotifier {
  static AuditSessionProvider? _globalInstance;

  String? _activeAuditId;
  String? _activeAuditCode;
  AuditModel? _activeAudit;

  AuditSessionProvider() {
    _globalInstance = this;
  }

  /// Instancia estática singleton opcional para interoperabilidad directa sin BuildContext
  static AuditSessionProvider get instance => _globalInstance ??= AuditSessionProvider();

  /// Retorna el ID del expediente de auditoría activo en la sesión actual
  String? get activeAuditId => _activeAuditId;

  /// Retorna el código visible del expediente activo (ej. 'AUD-2026-005')
  String? get activeAuditCode => _activeAuditCode;

  /// Retorna el modelo completo del expediente activo si está disponible
  AuditModel? get activeAudit => _activeAudit;

  /// Indica si existe un expediente activo seleccionado
  bool get hasActiveAudit => _activeAuditId != null && _activeAuditId!.trim().isNotEmpty;

  /// Establece el expediente activo a partir de un modelo completo de auditoría
  void setActiveAudit(AuditModel audit) {
    _activeAudit = audit;
    _activeAuditId = audit.id;
    _activeAuditCode = audit.auditCode;
    notifyListeners();
  }

  /// Establece el ID de auditoría activo directamente (con código opcional)
  void setActiveAuditId(String auditId, {String? auditCode, AuditModel? audit}) {
    _activeAuditId = auditId.trim().isEmpty ? null : auditId.trim();
    _activeAuditCode = auditCode ?? audit?.auditCode;
    _activeAudit = audit;
    notifyListeners();
  }

  /// Limpia la selección del expediente activo
  void clear() {
    _activeAuditId = null;
    _activeAuditCode = null;
    _activeAudit = null;
    notifyListeners();
  }
}
