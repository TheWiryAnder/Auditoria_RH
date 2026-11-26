/// Modelo de entidad de Activo de Información / Sistema Auditado
/// Alineado a las directrices de inventario de activos ISO/IEC 27001
/// y la Ley de Protección de Datos Personales (Ley N° 29733) para la MDNC.
class SystemAssetModel {
  final String id;
  final String name;
  final String systemType; // 'ERP', 'Planillas', 'Biométrico', 'Gestor Documental'
  final String databaseEngine; // 'PostgreSQL', 'SQL Server', 'Oracle', 'CSV'
  final String criticality; // 'Crítico', 'Alto', 'Medio', 'Bajo'
  final bool hasSensitiveData; // PII (Datos Personales / Sensibles)
  final bool isConnectionSecure; // Conexión TLS/SSL validada
  final String status; // 'Conectado', 'Desconectado'
  final String location; // 'On-Premise', 'Nube Pública', 'SaaS'
  final String extractionFrequency; // 'Tiempo Real', 'Diario', 'Semanal', 'Mensual'
  final String description;
  final String ipOrHost;
  final DateTime? lastSync;

  const SystemAssetModel({
    required this.id,
    required this.name,
    required this.systemType,
    required this.databaseEngine,
    required this.criticality,
    required this.hasSensitiveData,
    required this.isConnectionSecure,
    required this.status,
    required this.location,
    required this.extractionFrequency,
    required this.description,
    required this.ipOrHost,
    this.lastSync,
  });

  /// Determina si el sistema representa un riesgo de exposición crítica de datos
  bool get isCriticalOrExposed {
    final isCrit = criticality.toLowerCase().contains('crítico') || criticality.toLowerCase().contains('critico');
    final isUnsecuredPII = hasSensitiveData && (!isConnectionSecure || status != 'Conectado');
    return isCrit || isUnsecuredPII;
  }

  factory SystemAssetModel.fromJson(Map<String, dynamic> json) {
    final statusStr = json['connection_status']?.toString() ?? json['status']?.toString() ?? 'Desconectado';
    final isConnSecure = statusStr.toLowerCase() == 'conectado';
    final piiVal = json['contains_pii'] ?? json['has_sensitive_data'];
    final bool hasSensitive = piiVal == true || piiVal?.toString() == 'true';

    return SystemAssetModel(
      id: json['id']?.toString() ?? '',
      name: json['system_name']?.toString() ?? json['name']?.toString() ?? '',
      systemType: json['system_type']?.toString() ?? 'ERP',
      databaseEngine: json['database_engine']?.toString() ?? 'PostgreSQL',
      criticality: json['criticality_level']?.toString() ?? json['criticality']?.toString() ?? 'Medio',
      hasSensitiveData: hasSensitive,
      isConnectionSecure: json['is_connection_secure'] != null
          ? (json['is_connection_secure'] == true || json['is_connection_secure']?.toString() == 'true')
          : isConnSecure,
      status: statusStr,
      location: json['hosting_location']?.toString() ?? json['location']?.toString() ?? 'On-Premise',
      extractionFrequency: json['sync_frequency']?.toString() ?? json['extraction_frequency']?.toString() ?? 'Diario',
      description: json['description']?.toString() ?? (json['data_owner'] != null ? 'Custodio: ${json['data_owner']}' : ''),
      ipOrHost: json['ip_or_host']?.toString() ?? (json['hosting_location'] == 'On-Premise' ? '192.168.10.x (Local)' : 'Cloud/SaaS'),
      lastSync: json['last_extraction_date'] != null
          ? DateTime.tryParse(json['last_extraction_date'].toString())
          : (json['last_sync'] != null ? DateTime.tryParse(json['last_sync'].toString()) : null),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'system_type': systemType,
      'database_engine': databaseEngine,
      'criticality': criticality,
      'has_sensitive_data': hasSensitiveData,
      'is_connection_secure': isConnectionSecure,
      'status': status,
      'location': location,
      'extraction_frequency': extractionFrequency,
      'description': description,
      'ip_or_host': ipOrHost,
      'last_sync': lastSync?.toIso8601String(),
    };
  }

  Map<String, dynamic> toApiJson() {
    return {
      'system_name': name,
      'system_type': systemType,
      'database_engine': databaseEngine,
      'criticality_level': criticality,
      'contains_pii': hasSensitiveData,
      'connection_status': status,
      'hosting_location': location,
      'sync_frequency': extractionFrequency,
      'data_owner': description.isNotEmpty ? description : 'Subgerencia de Recursos Humanos',
    };
  }

  SystemAssetModel copyWith({
    String? id,
    String? name,
    String? systemType,
    String? databaseEngine,
    String? criticality,
    bool? hasSensitiveData,
    bool? isConnectionSecure,
    String? status,
    String? location,
    String? extractionFrequency,
    String? description,
    String? ipOrHost,
    DateTime? lastSync,
  }) {
    return SystemAssetModel(
      id: id ?? this.id,
      name: name ?? this.name,
      systemType: systemType ?? this.systemType,
      databaseEngine: databaseEngine ?? this.databaseEngine,
      criticality: criticality ?? this.criticality,
      hasSensitiveData: hasSensitiveData ?? this.hasSensitiveData,
      isConnectionSecure: isConnectionSecure ?? this.isConnectionSecure,
      status: status ?? this.status,
      location: location ?? this.location,
      extractionFrequency: extractionFrequency ?? this.extractionFrequency,
      description: description ?? this.description,
      ipOrHost: ipOrHost ?? this.ipOrHost,
      lastSync: lastSync ?? this.lastSync,
    );
  }
}
