/// Modelo de datos para las anomalías e infracciones detectadas por el Motor Normativo e IA
/// Módulo 4: Análisis Automático mediante IA
/// Municipalidad Distrital de Nueva Cajamarca (MDNC)
class AnalysisResultModel {
  final String id;
  final String payrollEvidenceId;
  final String ruleId;
  final String auditId;

  // Datos del colaborador
  final String employeeDni;
  final String employeeFullname;
  final String jobPosition;
  final String departmentArea;
  final String employmentRegime;

  // Cifras financieras
  final double baseSalary;
  final double overtimeAmount;
  final double totalGrossIncome;

  // Machine Learning e Infracción Normativa
  final double mlAnomalyScore; // Porcentaje normalizado (ej. 92.5)
  final bool isAnomalousMl;
  final bool hasNormativeInfraction;

  // Catálogo de Reglas
  final String ruleCode;
  final String ruleTitle;
  final String legalBasis;
  final String ruleSeverity;
  final String priority; // 'Crítico', 'Alto', 'Medio', 'Bajo'

  // Evidencia Forense y Explicabilidad (XAI)
  final String detectedValue;
  final String expectedValue;
  final String explanation;
  final DateTime createdAt;

  // Decisión del auditor
  final String auditorDecision; // 'PENDIENTE', 'CONFIRMADO', 'DESCARTADO'

  const AnalysisResultModel({
    required this.id,
    required this.payrollEvidenceId,
    required this.ruleId,
    required this.auditId,
    required this.employeeDni,
    required this.employeeFullname,
    this.jobPosition = 'Sin Asignar',
    this.departmentArea = 'Recursos Humanos',
    this.employmentRegime = 'CAS',
    this.baseSalary = 0.0,
    this.overtimeAmount = 0.0,
    this.totalGrossIncome = 0.0,
    required this.mlAnomalyScore,
    this.isAnomalousMl = false,
    this.hasNormativeInfraction = false,
    required this.ruleCode,
    required this.ruleTitle,
    required this.legalBasis,
    this.ruleSeverity = 'MEDIUM',
    this.priority = 'Medio',
    required this.detectedValue,
    required this.expectedValue,
    required this.explanation,
    required this.createdAt,
    this.auditorDecision = 'PENDIENTE',
  });

  /// Determina si la alerta es clasificada como crítica (>85% o severidad Crítico)
  bool get isCritical => mlAnomalyScore >= 85.0 || priority == 'Crítico';

  factory AnalysisResultModel.fromJson(Map<String, dynamic> json) {
    // Normalizar score numérico
    double score = 0.0;
    if (json['ml_anomaly_score'] != null) {
      if (json['ml_anomaly_score'] is num) {
        score = (json['ml_anomaly_score'] as num).toDouble();
      } else {
        score = double.tryParse(json['ml_anomaly_score'].toString()) ?? 0.0;
      }
    }
    if (score <= 1.0 && score > 0.0) {
      score = score * 100.0;
    }

    // Normalizar prioridad
    String prio = json['priority']?.toString() ?? '';
    if (prio.isEmpty) {
      final sev = (json['rule_severity']?.toString() ?? '').toUpperCase();
      if (score >= 85.0 || sev.contains('CRITIC') || sev.contains('CRÍTICO')) {
        prio = 'Crítico';
      } else if (score >= 70.0 || sev.contains('HIGH') || sev == 'ALTO') {
        prio = 'Alto';
      } else if (score >= 50.0 || sev.contains('MED') || sev == 'MEDIO') {
        prio = 'Medio';
      } else {
        prio = 'Bajo';
      }
    }

    return AnalysisResultModel(
      id: json['id']?.toString() ?? '',
      payrollEvidenceId: json['payroll_evidence_id']?.toString() ?? '',
      ruleId: json['rule_id']?.toString() ?? '',
      auditId: json['audit_id']?.toString() ?? '',
      employeeDni: json['employee_dni']?.toString() ?? '--------',
      employeeFullname: json['employee_fullname']?.toString() ?? 'Desconocido',
      jobPosition: json['job_position']?.toString() ?? 'Sin Asignar',
      departmentArea: json['department_area']?.toString() ?? 'Recursos Humanos',
      employmentRegime: json['employment_regime']?.toString() ?? 'CAS',
      baseSalary: (json['base_salary'] is num)
          ? (json['base_salary'] as num).toDouble()
          : (double.tryParse(json['base_salary']?.toString() ?? '0') ?? 0.0),
      overtimeAmount: (json['overtime_amount'] is num)
          ? (json['overtime_amount'] as num).toDouble()
          : (double.tryParse(json['overtime_amount']?.toString() ?? '0') ?? 0.0),
      totalGrossIncome: (json['total_gross_income'] is num)
          ? (json['total_gross_income'] as num).toDouble()
          : (double.tryParse(json['total_gross_income']?.toString() ?? '0') ?? 0.0),
      mlAnomalyScore: score,
      isAnomalousMl: json['is_anomalous_ml'] == true,
      hasNormativeInfraction: json['has_normative_infraction'] == true,
      ruleCode: json['rule_code']?.toString() ?? 'N/A',
      ruleTitle: json['rule_title']?.toString() ?? 'Infracción no especificada',
      legalBasis: json['legal_basis']?.toString() ?? 'Normativa laboral vigente',
      ruleSeverity: json['rule_severity']?.toString() ?? 'MEDIUM',
      priority: prio,
      detectedValue: json['detected_value']?.toString() ?? 'Sin valor',
      expectedValue: json['expected_value']?.toString() ?? 'Sin parámetro',
      explanation: json['explanation']?.toString() ?? 'Sin explicación registrada.',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())?.toLocal() ?? DateTime.now()
          : DateTime.now(),
      auditorDecision: json['auditor_decision']?.toString() ?? 'PENDIENTE',
    );
  }

  AnalysisResultModel copyWith({
    String? auditorDecision,
  }) {
    return AnalysisResultModel(
      id: id,
      payrollEvidenceId: payrollEvidenceId,
      ruleId: ruleId,
      auditId: auditId,
      employeeDni: employeeDni,
      employeeFullname: employeeFullname,
      jobPosition: jobPosition,
      departmentArea: departmentArea,
      employmentRegime: employmentRegime,
      baseSalary: baseSalary,
      overtimeAmount: overtimeAmount,
      totalGrossIncome: totalGrossIncome,
      mlAnomalyScore: mlAnomalyScore,
      isAnomalousMl: isAnomalousMl,
      hasNormativeInfraction: hasNormativeInfraction,
      ruleCode: ruleCode,
      ruleTitle: ruleTitle,
      legalBasis: legalBasis,
      ruleSeverity: ruleSeverity,
      priority: priority,
      detectedValue: detectedValue,
      expectedValue: expectedValue,
      explanation: explanation,
      createdAt: createdAt,
      auditorDecision: auditorDecision ?? this.auditorDecision,
    );
  }
}
