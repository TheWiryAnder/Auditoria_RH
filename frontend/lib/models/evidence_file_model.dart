/// Modelo de datos para Archivos de Evidencia Forense Digital
/// Diseñado bajo directrices de Cadena de Custodia (ISO/IEC 27037 e ISO/IEC 27001)
/// para la Municipalidad Distrital de Nueva Cajamarca (MDNC).
class EvidenceFileModel {
  final String id;
  final String auditId;
  final String auditCode;
  final String? auditStatus;
  final String systemOrigin;
  final String fileName;
  final double fileSizeMb;
  final String responsibleAuditor;
  final String providerOfficial;
  final DateTime extractionDate;
  final String status; // 'Cargado', 'Procesando', 'Verificado', 'Error de Formato'
  final String sha256Hash; // Hash SHA-256 de 64 caracteres
  final int totalRecords;
  final int corruptRecords;
  final DateTime createdAt;
  final List<String> schemaColumns;
  final String encoding;

  const EvidenceFileModel({
    required this.id,
    required this.auditId,
    required this.auditCode,
    this.auditStatus,
    required this.systemOrigin,
    required this.fileName,
    required this.fileSizeMb,
    required this.responsibleAuditor,
    required this.providerOfficial,
    required this.extractionDate,
    required this.status,
    required this.sha256Hash,
    required this.totalRecords,
    this.corruptRecords = 0,
    required this.createdAt,
    this.schemaColumns = const [],
    this.encoding = 'UTF-8',
  });

  /// Retorna los primeros 8 caracteres del hash SHA-256 para visualización compacta
  String get shortHash {
    if (sha256Hash.isEmpty) return '--------';
    return sha256Hash.length >= 8 ? sha256Hash.substring(0, 8) : sha256Hash;
  }

  /// Indica si el archivo presenta alertas de integridad o formato corrupto
  bool get hasIntegrityAlert {
    return status == 'Error de Formato' || corruptRecords > 0;
  }

  factory EvidenceFileModel.fromJson(Map<String, dynamic> json) {
    return EvidenceFileModel(
      id: json['id']?.toString() ?? '',
      auditId: json['audit_id']?.toString() ?? '',
      auditCode: json['audit_code']?.toString() ?? 'AUD-2026-001',
      auditStatus: json['audit_status']?.toString(),
      systemOrigin: json['system_name']?.toString() ?? json['system_origin']?.toString() ?? 'SIAF - Planillas (PostgreSQL)',
      fileName: json['file_name']?.toString() ?? '',
      fileSizeMb: (json['file_size_mb'] is num)
          ? (json['file_size_mb'] as num).toDouble()
          : 0.0,
      responsibleAuditor: json['responsible_auditor']?.toString() ?? 'CPCC. Roberto Silva Paredes',
      providerOfficial: json['provider_official']?.toString() ?? 'Subgerencia de Recursos Humanos',
      extractionDate: json['extraction_date'] != null
          ? (DateTime.tryParse(json['extraction_date'].toString()) ?? DateTime.now())
          : DateTime.now(),
      status: json['status']?.toString() ?? 'Verificado',
      sha256Hash: json['file_hash_sha256']?.toString() ?? json['sha256_hash']?.toString() ?? '',
      totalRecords: (json['total_records'] is num)
          ? (json['total_records'] as num).toInt()
          : int.tryParse(json['total_records']?.toString() ?? '0') ?? 0,
      corruptRecords: (json['corrupt_records'] is num)
          ? (json['corrupt_records'] as num).toInt()
          : int.tryParse(json['corrupt_records']?.toString() ?? '0') ?? 0,
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString())?.toLocal() ?? DateTime.now())
          : DateTime.now(),
      schemaColumns: json['schema_columns'] is List
          ? List<String>.from(json['schema_columns'])
          : const [],
      encoding: json['encoding']?.toString() ?? 'UTF-8',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'audit_id': auditId,
      'audit_code': auditCode,
      'audit_status': auditStatus,
      'system_origin': systemOrigin,
      'file_name': fileName,
      'file_size_mb': fileSizeMb,
      'responsible_auditor': responsibleAuditor,
      'provider_official': providerOfficial,
      'extraction_date': extractionDate.toIso8601String(),
      'status': status,
      'file_hash_sha256': sha256Hash,
      'total_records': totalRecords,
      'corrupt_records': corruptRecords,
      'created_at': createdAt.toIso8601String(),
      'schema_columns': schemaColumns,
      'encoding': encoding,
    };
  }

  EvidenceFileModel copyWith({
    String? id,
    String? auditId,
    String? auditCode,
    String? auditStatus,
    String? systemOrigin,
    String? fileName,
    double? fileSizeMb,
    String? responsibleAuditor,
    String? providerOfficial,
    DateTime? extractionDate,
    String? status,
    String? sha256Hash,
    int? totalRecords,
    int? corruptRecords,
    DateTime? createdAt,
    List<String>? schemaColumns,
    String? encoding,
  }) {
    return EvidenceFileModel(
      id: id ?? this.id,
      auditId: auditId ?? this.auditId,
      auditCode: auditCode ?? this.auditCode,
      auditStatus: auditStatus ?? this.auditStatus,
      systemOrigin: systemOrigin ?? this.systemOrigin,
      fileName: fileName ?? this.fileName,
      fileSizeMb: fileSizeMb ?? this.fileSizeMb,
      responsibleAuditor: responsibleAuditor ?? this.responsibleAuditor,
      providerOfficial: providerOfficial ?? this.providerOfficial,
      extractionDate: extractionDate ?? this.extractionDate,
      status: status ?? this.status,
      sha256Hash: sha256Hash ?? this.sha256Hash,
      totalRecords: totalRecords ?? this.totalRecords,
      corruptRecords: corruptRecords ?? this.corruptRecords,
      createdAt: createdAt ?? this.createdAt,
      schemaColumns: schemaColumns ?? this.schemaColumns,
      encoding: encoding ?? this.encoding,
    );
  }
}
