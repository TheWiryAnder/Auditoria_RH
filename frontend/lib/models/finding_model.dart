/// Modelo de datos para la Gestión de Hallazgos y Workflow de Auditoría
/// Módulo 9: Gestión de Hallazgos (ISO 31000 y Control de Plazos)
/// Municipalidad Distrital de Nueva Cajamarca (MDNC)
library;

class FindingLogModel {
  final String id;
  final String findingId;
  final String author;
  final String authorName;
  final String action;
  final String actionType;
  final String comment;
  final String commentText;
  final DateTime? createdAt;

  const FindingLogModel({
    required this.id,
    required this.findingId,
    required this.author,
    required this.authorName,
    required this.action,
    required this.actionType,
    required this.comment,
    required this.commentText,
    this.createdAt,
  });

  factory FindingLogModel.fromJson(Map<String, dynamic> json) {
    return FindingLogModel(
      id: json['id']?.toString() ?? '',
      findingId: json['finding_id']?.toString() ?? '',
      author: json['author']?.toString() ?? json['author_name']?.toString() ?? 'Auditor Líder',
      authorName: json['author_name']?.toString() ?? json['author']?.toString() ?? 'Auditor Líder',
      action: json['action']?.toString() ?? json['action_type']?.toString() ?? 'Actualización',
      actionType: json['action_type']?.toString() ?? json['action']?.toString() ?? 'Actualización',
      comment: json['comment']?.toString() ?? json['comment_text']?.toString() ?? '',
      commentText: json['comment_text']?.toString() ?? json['comment']?.toString() ?? '',
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'finding_id': findingId,
      'author': author,
      'author_name': authorName,
      'action': action,
      'action_type': actionType,
      'comment': comment,
      'comment_text': commentText,
      'created_at': createdAt?.toIso8601String(),
    };
  }
}

class FindingModel {
  final String id;
  final String auditId;
  final String? payrollEvidenceId;
  final String findingCode;
  final String findingType;
  final int riskProbability;
  final int riskImpact;
  final String riskLevel;
  final String conditionText;
  final String criteriaText;
  final String? causeText;
  final String? effectText;
  final String? recommendationText;
  final String status;
  final String assignedOffice;
  final DateTime? createdAt;
  final double financialExposure;
  final String responseStrategy;

  // Fechas y control de plazos
  final DateTime? notificationDate;
  final DateTime? deadlineDate;
  final String? remediationPdfHash;

  // Datos enriquecidos del servidor público
  final String employeeName;
  final String? employeeDni;
  final String departmentArea;
  final String? jobPosition;

  // Métricas calculadas
  final int? daysRemaining;
  final bool isOverdue;

  // Historial inmutable
  final List<FindingLogModel> logs;

  const FindingModel({
    required this.id,
    required this.auditId,
    this.payrollEvidenceId,
    required this.findingCode,
    this.findingType = 'Normativo',
    this.riskProbability = 1,
    this.riskImpact = 1,
    this.riskLevel = 'Medio',
    required this.conditionText,
    required this.criteriaText,
    this.causeText,
    this.effectText,
    this.recommendationText,
    this.status = 'Abierto',
    this.assignedOffice = 'Subgerencia de RRHH',
    this.createdAt,
    this.financialExposure = 0.0,
    this.responseStrategy = 'Mitigar',
    this.notificationDate,
    this.deadlineDate,
    this.remediationPdfHash,
    this.employeeName = 'Servidor Municipal General',
    this.employeeDni,
    this.departmentArea = 'Auditoría General',
    this.jobPosition,
    this.daysRemaining,
    this.isOverdue = false,
    this.logs = const [],
  });

  /// Indica si el hallazgo ya se encuentra formalmente cerrado con resolución/sustento
  bool get isClosed => status.toLowerCase() == 'cerrado' || status.toLowerCase() == 'solucionado' || status.toLowerCase() == 'subsanado';

  /// Indica si el hallazgo está en proceso activo
  bool get isInProcess => status.toLowerCase() == 'en proceso' || status.toLowerCase() == 'en tratamiento';

  /// Indica si el hallazgo está vencido (en proceso y con plazo expirado)
  bool get isPastDeadline {
    if (isClosed) return false;
    if (daysRemaining != null && daysRemaining! < 0) return true;
    if (deadlineDate != null && deadlineDate!.isBefore(DateTime.now())) return true;
    return isOverdue;
  }

  factory FindingModel.fromJson(Map<String, dynamic> json) {
    final rawLogs = json['logs'] as List<dynamic>? ?? [];
    final logsList = rawLogs
        .map((e) => FindingLogModel.fromJson(e as Map<String, dynamic>))
        .toList();

    DateTime? notifDate;
    if (json['notification_date'] != null) {
      notifDate = DateTime.tryParse(json['notification_date'].toString());
    }

    DateTime? deadDate;
    if (json['deadline_date'] != null) {
      deadDate = DateTime.tryParse(json['deadline_date'].toString());
    }

    int? remaining = json['days_remaining'] as int?;
    if (remaining == null && deadDate != null) {
      final now = DateTime.now();
      remaining = deadDate.difference(DateTime(now.year, now.month, now.day)).inDays;
    }

    final stat = json['status']?.toString() ?? 'Abierto';
    final overdue = json['is_overdue'] == true || (stat == 'En Proceso' && remaining != null && remaining < 0);

    return FindingModel(
      id: json['id']?.toString() ?? '',
      auditId: json['audit_id']?.toString() ?? '',
      payrollEvidenceId: json['payroll_evidence_id']?.toString(),
      findingCode: json['finding_code']?.toString() ?? 'HALL-2026-000',
      findingType: json['finding_type']?.toString() ?? 'Normativo',
      riskProbability: json['risk_probability'] is int ? json['risk_probability'] : int.tryParse(json['risk_probability']?.toString() ?? '1') ?? 1,
      riskImpact: json['risk_impact'] is int ? json['risk_impact'] : int.tryParse(json['risk_impact']?.toString() ?? '1') ?? 1,
      riskLevel: json['risk_level']?.toString() ?? 'Medio',
      conditionText: json['condition_text']?.toString() ?? '',
      criteriaText: json['criteria_text']?.toString() ?? '',
      causeText: json['cause_text']?.toString(),
      effectText: json['effect_text']?.toString(),
      recommendationText: json['recommendation_text']?.toString(),
      status: stat,
      assignedOffice: json['assigned_office']?.toString() ?? 'Subgerencia de RRHH',
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
      financialExposure: (json['financial_exposure'] as num?)?.toDouble() ?? 0.0,
      responseStrategy: json['response_strategy']?.toString() ?? 'Mitigar',
      notificationDate: notifDate,
      deadlineDate: deadDate,
      remediationPdfHash: json['remediation_pdf_hash']?.toString(),
      employeeName: json['employee_name']?.toString() ?? 'Servidor Municipal General',
      employeeDni: json['employee_dni']?.toString(),
      departmentArea: json['department_area']?.toString() ?? 'Auditoría General',
      jobPosition: json['job_position']?.toString(),
      daysRemaining: remaining,
      isOverdue: overdue,
      logs: logsList,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'audit_id': auditId,
      'payroll_evidence_id': payrollEvidenceId,
      'finding_code': findingCode,
      'finding_type': findingType,
      'risk_probability': riskProbability,
      'risk_impact': riskImpact,
      'risk_level': riskLevel,
      'condition_text': conditionText,
      'criteria_text': criteriaText,
      'cause_text': causeText,
      'effect_text': effectText,
      'recommendation_text': recommendationText,
      'status': status,
      'assigned_office': assignedOffice,
      'created_at': createdAt?.toIso8601String(),
      'financial_exposure': financialExposure,
      'response_strategy': responseStrategy,
      'notification_date': notificationDate?.toIso8601String(),
      'deadline_date': deadlineDate?.toIso8601String(),
      'remediation_pdf_hash': remediationPdfHash,
      'employee_name': employeeName,
      'employee_dni': employeeDni,
      'department_area': departmentArea,
      'job_position': jobPosition,
      'days_remaining': daysRemaining,
      'is_overdue': isOverdue,
      'logs': logs.map((l) => l.toJson()).toList(),
    };
  }

  FindingModel copyWith({
    String? status,
    String? remediationPdfHash,
    List<FindingLogModel>? logs,
    int? daysRemaining,
    bool? isOverdue,
  }) {
    return FindingModel(
      id: id,
      auditId: auditId,
      payrollEvidenceId: payrollEvidenceId,
      findingCode: findingCode,
      findingType: findingType,
      riskProbability: riskProbability,
      riskImpact: riskImpact,
      riskLevel: riskLevel,
      conditionText: conditionText,
      criteriaText: criteriaText,
      causeText: causeText,
      effectText: effectText,
      recommendationText: recommendationText,
      status: status ?? this.status,
      assignedOffice: assignedOffice,
      createdAt: createdAt,
      financialExposure: financialExposure,
      responseStrategy: responseStrategy,
      notificationDate: notificationDate,
      deadlineDate: deadlineDate,
      remediationPdfHash: remediationPdfHash ?? this.remediationPdfHash,
      employeeName: employeeName,
      employeeDni: employeeDni,
      departmentArea: departmentArea,
      jobPosition: jobPosition,
      daysRemaining: daysRemaining ?? this.daysRemaining,
      isOverdue: isOverdue ?? this.isOverdue,
      logs: logs ?? this.logs,
    );
  }
}
