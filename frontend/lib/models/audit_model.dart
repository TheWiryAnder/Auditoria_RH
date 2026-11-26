/// Modelo de entidad de Auditoría alineado a la tabla PostgreSQL `audits`
/// y sus metadatos operativos en la Municipalidad Distrital de Nueva Cajamarca.
class AuditModel {
  final String id;
  final String auditCode;
  final String title;
  final String entityName;
  final String targetArea;
  final int fiscalYear;
  final String leaderName;
  final String auditStatus; // 'EN_PROCESO', 'BORRADOR', 'FINALIZADO', 'EN_REVISION'
  final double progress; // 0.0 a 1.0 (o 0 a 100)
  final int criticalRisksCount;
  final String objective;
  final String scope;
  final String regulation;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const AuditModel({
    required this.id,
    required this.auditCode,
    required this.title,
    required this.entityName,
    required this.targetArea,
    required this.fiscalYear,
    required this.leaderName,
    required this.auditStatus,
    required this.progress,
    required this.criticalRisksCount,
    required this.objective,
    required this.scope,
    required this.regulation,
    required this.createdAt,
    this.updatedAt,
  });

  /// Crea una instancia a partir del JSON devuelto por FastAPI / PostgreSQL
  factory AuditModel.fromJson(Map<String, dynamic> json) {
    final status = json['audit_status']?.toString() ?? 'BORRADOR';
    final normalizedStatus = status.toUpperCase();

    // Cálculo inteligente de avance cuando no viene en el JSON de la BD
    double computedProgress;
    if (json['progress'] != null) {
      computedProgress = json['progress'] is num
          ? (json['progress'] as num).toDouble()
          : double.tryParse(json['progress'].toString()) ?? 0.0;
    } else {
      if (normalizedStatus.contains('FINAL') || normalizedStatus.contains('COMPLET')) {
        computedProgress = 1.0;
      } else if (normalizedStatus.contains('PROCES') ||
          normalizedStatus.contains('EXECUTION') ||
          normalizedStatus.contains('PROGRESS')) {
        computedProgress = 0.68;
      } else if (normalizedStatus.contains('BORRADOR') ||
          normalizedStatus.contains('DRAFT')) {
        computedProgress = 0.20;
      } else {
        computedProgress = 0.35;
      }
    }

    // Riesgos críticos por defecto si no están en la tabla
    int computedRisks;
    if (json['critical_risks_count'] != null) {
      computedRisks = json['critical_risks_count'] is int
          ? json['critical_risks_count']
          : int.tryParse(json['critical_risks_count'].toString()) ?? 0;
    } else {
      if (normalizedStatus.contains('PROCES') || normalizedStatus.contains('EXECUTION')) {
        computedRisks = 3;
      } else {
        computedRisks = 1;
      }
    }

    final title = json['title']?.toString() ?? '';

    return AuditModel(
      id: json['id']?.toString() ?? '',
      auditCode: json['audit_code']?.toString() ?? '',
      title: title,
      entityName: json['entity_name']?.toString() ?? 'Municipalidad Distrital de Nueva Cajamarca',
      targetArea: json['target_area']?.toString() ?? 'Recursos Humanos',
      fiscalYear: json['fiscal_year'] is int
          ? json['fiscal_year']
          : int.tryParse(json['fiscal_year']?.toString() ?? '2026') ?? 2026,
      leaderName: json['leader_name']?.toString() ?? 'CPCC. Roberto Silva Paredes',
      auditStatus: status,
      progress: computedProgress,
      criticalRisksCount: computedRisks,
      objective: (json['objective'] != null && json['objective'].toString().isNotEmpty)
          ? json['objective'].toString()
          : (title.isNotEmpty ? 'Examen especial: $title' : 'Verificación de legalidad y cumplimiento de normativas'),
      scope: (json['scope'] != null && json['scope'].toString().isNotEmpty)
          ? json['scope'].toString()
          : 'Personal administrativo, contratos y planillas del ejercicio fiscal.',
      regulation: json['regulation']?.toString() ?? 'Directiva N° 006-2019-CG/PROD (CGR)',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }

  /// Serializa a JSON para peticiones HTTP hacia FastAPI
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'audit_code': auditCode,
      'title': title,
      'entity_name': entityName,
      'target_area': targetArea,
      'fiscal_year': fiscalYear,
      'leader_name': leaderName,
      'audit_status': auditStatus,
      'progress': progress,
      'critical_risks_count': criticalRisksCount,
      'objective': objective,
      'scope': scope,
      'regulation': regulation,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
    };
  }

  AuditModel copyWith({
    String? id,
    String? auditCode,
    String? title,
    String? entityName,
    String? targetArea,
    int? fiscalYear,
    String? leaderName,
    String? auditStatus,
    double? progress,
    int? criticalRisksCount,
    String? objective,
    String? scope,
    String? regulation,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return AuditModel(
      id: id ?? this.id,
      auditCode: auditCode ?? this.auditCode,
      title: title ?? this.title,
      entityName: entityName ?? this.entityName,
      targetArea: targetArea ?? this.targetArea,
      fiscalYear: fiscalYear ?? this.fiscalYear,
      leaderName: leaderName ?? this.leaderName,
      auditStatus: auditStatus ?? this.auditStatus,
      progress: progress ?? this.progress,
      criticalRisksCount: criticalRisksCount ?? this.criticalRisksCount,
      objective: objective ?? this.objective,
      scope: scope ?? this.scope,
      regulation: regulation ?? this.regulation,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
