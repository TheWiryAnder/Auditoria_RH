/// Modelo de datos para la Evaluación Inteligente de Riesgos y Hallazgos
/// Módulo 7: Evaluación Inteligente de Riesgos (ISO 31000)
/// Municipalidad Distrital de Nueva Cajamarca (MDNC)
class RiskModel {
  final String id;
  final String auditId;
  final String? payrollEvidenceId;
  final String findingCode;
  final String findingType;
  final int riskProbability; // 1 a 5
  final int riskImpact; // 1 a 5
  final int riskScore; // Probabilidad x Impacto (1 a 25)
  final String riskLevel; // 'Crítico', 'Alto', 'Medio', 'Bajo'
  final String conditionText;
  final String criteriaText;
  final String? causeText;
  final String? effectText;
  final String? recommendationText;
  final String status;
  final String assignedOffice;
  final double financialExposure; // Exposición económica estimada
  final String responseStrategy; // 'Mitigar', 'Evitar', 'Transferir', 'Aceptar'
  final DateTime? createdAt;

  // Datos del empleado enriquecidos vía JOIN con payroll_evidences
  final String employeeFullname;
  final String? employeeDni;
  final String? jobPosition;
  final String? employmentRegime;

  const RiskModel({
    required this.id,
    required this.auditId,
    this.payrollEvidenceId,
    required this.findingCode,
    this.findingType = 'Normativo',
    required this.riskProbability,
    required this.riskImpact,
    required this.riskScore,
    required this.riskLevel,
    required this.conditionText,
    required this.criteriaText,
    this.causeText,
    this.effectText,
    this.recommendationText,
    this.status = 'Evaluado',
    this.assignedOffice = 'Subgerencia de RRHH',
    this.financialExposure = 0.0,
    this.responseStrategy = 'Mitigar',
    this.createdAt,
    this.employeeFullname = 'Servidor Municipal General',
    this.employeeDni,
    this.jobPosition,
    this.employmentRegime,
  });

  /// Indica si el hallazgo tiene nivel Crítico
  bool get isCritical {
    final lvl = riskLevel.toLowerCase();
    return lvl.contains('crít') || lvl.contains('crit') || riskScore >= 20;
  }

  /// Indica si el hallazgo tiene nivel Alto
  bool get isHigh {
    final lvl = riskLevel.toLowerCase();
    return lvl.contains('alto') || (riskScore >= 12 && riskScore < 20);
  }

  /// Indica si el hallazgo tiene nivel Medio
  bool get isMedium {
    final lvl = riskLevel.toLowerCase();
    return lvl.contains('med') || (riskScore >= 6 && riskScore < 12);
  }

  /// Indica si el hallazgo tiene nivel Bajo
  bool get isLow {
    final lvl = riskLevel.toLowerCase();
    return lvl.contains('baj') || riskScore < 6;
  }

  /// Formatea la exposición económica en moneda local (Soles peruanos: S/ 9,200.00)
  String get formattedExposure {
    final parts = financialExposure.toStringAsFixed(2).split('.');
    final intPart = parts[0];
    final decPart = parts[1];
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    final formattedInt = intPart.replaceAllMapped(reg, (Match m) => '${m[1]},');
    return 'S/ $formattedInt.$decPart';
  }

  factory RiskModel.fromJson(Map<String, dynamic> json) {
    final prob = int.tryParse(json['risk_probability']?.toString() ?? '1') ?? 1;
    final imp = int.tryParse(json['risk_impact']?.toString() ?? '1') ?? 1;
    final score = int.tryParse(json['risk_score']?.toString() ?? '${prob * imp}') ?? (prob * imp);

    // Normalizar nivel de riesgo
    String level = json['risk_level']?.toString() ?? 'Medio';
    final lvlUpper = level.toUpperCase();
    if (lvlUpper.contains('CRIT')) {
      level = 'Crítico';
    } else if (lvlUpper.contains('ALTO') || lvlUpper.contains('HIGH')) {
      level = 'Alto';
    } else if (lvlUpper.contains('MED')) {
      level = 'Medio';
    } else if (lvlUpper.contains('BAJ') || lvlUpper.contains('LOW')) {
      level = 'Bajo';
    } else {
      if (score >= 20) {
        level = 'Crítico';
      } else if (score >= 12) {
        level = 'Alto';
      } else if (score >= 6) {
        level = 'Medio';
      } else {
        level = 'Bajo';
      }
    }

    final exposure = double.tryParse(json['financial_exposure']?.toString() ?? '0.0') ?? 0.0;

    DateTime? created;
    if (json['created_at'] != null) {
      created = DateTime.tryParse(json['created_at'].toString())?.toLocal();
    }

    return RiskModel(
      id: json['id']?.toString() ?? '',
      auditId: json['audit_id']?.toString() ?? '',
      payrollEvidenceId: json['payroll_evidence_id']?.toString(),
      findingCode: json['finding_code']?.toString() ?? 'HALL-2026-000',
      findingType: json['finding_type']?.toString() ?? 'Normativo',
      riskProbability: prob.clamp(1, 5),
      riskImpact: imp.clamp(1, 5),
      riskScore: score,
      riskLevel: level,
      conditionText: json['condition_text']?.toString() ?? '',
      criteriaText: json['criteria_text']?.toString() ?? '',
      causeText: json['cause_text']?.toString(),
      effectText: json['effect_text']?.toString(),
      recommendationText: json['recommendation_text']?.toString(),
      status: json['status']?.toString() ?? 'Evaluado',
      assignedOffice: json['assigned_office']?.toString() ?? 'Subgerencia de RRHH',
      financialExposure: exposure,
      responseStrategy: json['response_strategy']?.toString() ?? 'Mitigar',
      createdAt: created,
      employeeFullname: json['employee_fullname']?.toString() ?? 'Servidor Municipal General',
      employeeDni: json['employee_dni']?.toString(),
      jobPosition: json['job_position']?.toString(),
      employmentRegime: json['employment_regime']?.toString(),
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
      'risk_score': riskScore,
      'risk_level': riskLevel,
      'condition_text': conditionText,
      'criteria_text': criteriaText,
      'cause_text': causeText,
      'effect_text': effectText,
      'recommendation_text': recommendationText,
      'status': status,
      'assigned_office': assignedOffice,
      'financial_exposure': financialExposure,
      'response_strategy': responseStrategy,
      'created_at': createdAt?.toIso8601String(),
      'employee_fullname': employeeFullname,
      'employee_dni': employeeDni,
      'job_position': jobPosition,
      'employment_regime': employmentRegime,
    };
  }
}
