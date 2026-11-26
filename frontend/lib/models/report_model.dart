/// Modelo de datos para la Inteligencia Generativa de Informes y Dictámenes
/// Módulo 10: Informes con IA, Control de Versiones e Inmutabilidad (ISO 27001)
/// Municipalidad Distrital de Nueva Cajamarca (MDNC)
library;

class ReportChangeLogModel {
  final String id;
  final String reportId;
  final String auditorName;
  final String changeDescription;
  final DateTime? changedAt;

  const ReportChangeLogModel({
    required this.id,
    required this.reportId,
    required this.auditorName,
    required this.changeDescription,
    this.changedAt,
  });

  factory ReportChangeLogModel.fromJson(Map<String, dynamic> json) {
    return ReportChangeLogModel(
      id: json['id']?.toString() ?? '',
      reportId: json['report_id']?.toString() ?? '',
      auditorName: json['auditor_name']?.toString() ?? 'Auditor',
      changeDescription: json['change_description']?.toString() ?? '',
      changedAt: json['changed_at'] != null ? DateTime.tryParse(json['changed_at'].toString()) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'report_id': reportId,
      'auditor_name': auditorName,
      'change_description': changeDescription,
      'changed_at': changedAt?.toIso8601String(),
    };
  }
}

class ReportModel {
  final String id;
  final String auditId;
  final String reportTitle;
  final String executiveSummary;
  final String fullReportContent;
  final String modelUsed;
  final DateTime? generatedAt;
  final String reportVersion;
  final String reportStatus;
  final bool isFrozen;
  final String? finalPdfHash;
  final DateTime? signedAt;
  final List<ReportChangeLogModel> changelogs;

  const ReportModel({
    required this.id,
    required this.auditId,
    required this.reportTitle,
    required this.executiveSummary,
    required this.fullReportContent,
    this.modelUsed = 'GPT-4o (Audit-Tuned)',
    this.generatedAt,
    this.reportVersion = 'v1.0',
    this.reportStatus = 'Borrador IA',
    this.isFrozen = false,
    this.finalPdfHash,
    this.signedAt,
    this.changelogs = const [],
  });

  bool get isSigned => isFrozen || reportStatus.toLowerCase().contains('firmado');
  bool get isDraft => reportStatus.toLowerCase().contains('borrador');
  bool get isInReview =>
      reportStatus.toLowerCase().contains('revisión') ||
      reportStatus.toLowerCase().contains('revision');

  factory ReportModel.fromJson(Map<String, dynamic> json) {
    var rawLogs = json['changelogs'];
    List<ReportChangeLogModel> logsList = [];
    if (rawLogs is List) {
      logsList = rawLogs
          .map((item) => ReportChangeLogModel.fromJson(item as Map<String, dynamic>))
          .toList();
    }

    return ReportModel(
      id: json['id']?.toString() ?? '',
      auditId: json['audit_id']?.toString() ?? '',
      reportTitle: json['report_title']?.toString() ?? 'Dictamen Final de Auditoría',
      executiveSummary: json['executive_summary']?.toString() ?? '',
      fullReportContent: json['full_report_content']?.toString() ?? '',
      modelUsed: json['model_used']?.toString() ?? 'GPT-4o (Audit-Tuned)',
      generatedAt: json['generated_at'] != null ? DateTime.tryParse(json['generated_at'].toString()) : null,
      reportVersion: json['report_version']?.toString() ?? 'v1.0',
      reportStatus: json['report_status']?.toString() ?? 'Borrador IA',
      isFrozen: json['is_frozen'] == true,
      finalPdfHash: json['final_pdf_hash']?.toString(),
      signedAt: json['signed_at'] != null ? DateTime.tryParse(json['signed_at'].toString()) : null,
      changelogs: logsList,
    );
  }

  ReportModel copyWith({
    String? id,
    String? auditId,
    String? reportTitle,
    String? executiveSummary,
    String? fullReportContent,
    String? modelUsed,
    DateTime? generatedAt,
    String? reportVersion,
    String? reportStatus,
    bool? isFrozen,
    String? finalPdfHash,
    DateTime? signedAt,
    List<ReportChangeLogModel>? changelogs,
  }) {
    return ReportModel(
      id: id ?? this.id,
      auditId: auditId ?? this.auditId,
      reportTitle: reportTitle ?? this.reportTitle,
      executiveSummary: executiveSummary ?? this.executiveSummary,
      fullReportContent: fullReportContent ?? this.fullReportContent,
      modelUsed: modelUsed ?? this.modelUsed,
      generatedAt: generatedAt ?? this.generatedAt,
      reportVersion: reportVersion ?? this.reportVersion,
      reportStatus: reportStatus ?? this.reportStatus,
      isFrozen: isFrozen ?? this.isFrozen,
      finalPdfHash: finalPdfHash ?? this.finalPdfHash,
      signedAt: signedAt ?? this.signedAt,
      changelogs: changelogs ?? this.changelogs,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'audit_id': auditId,
      'report_title': reportTitle,
      'executive_summary': executiveSummary,
      'full_report_content': fullReportContent,
      'model_used': modelUsed,
      'generated_at': generatedAt?.toIso8601String(),
      'report_version': reportVersion,
      'report_status': reportStatus,
      'is_frozen': isFrozen,
      'final_pdf_hash': finalPdfHash,
      'signed_at': signedAt?.toIso8601String(),
      'changelogs': changelogs.map((l) => l.toJson()).toList(),
    };
  }
}
