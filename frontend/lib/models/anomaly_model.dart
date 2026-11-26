class MLAnomalyModel {
  final String id;
  final String employeeDni;
  final String employeeFullname;
  final String employmentRegime;
  final String? jobPosition;
  final String? departmentArea;
  final double baseSalary;
  final double overtimeAmount;
  final double bonusesAmount;
  final double totalGrossIncome;
  final String? pensionSystem;
  final double pensionRetention;
  final double essaludContribution;
  final double judicialWithholding;
  final bool isAnomalousMl;
  final double mlAnomalyScore;
  final bool hasNormativeInfraction;
  String validationStatus; // "PENDIENTE", "CONFIRMADA", "JUSTIFICADA"

  MLAnomalyModel({
    required this.id,
    required this.employeeDni,
    required this.employeeFullname,
    required this.employmentRegime,
    this.jobPosition,
    this.departmentArea,
    required this.baseSalary,
    required this.overtimeAmount,
    required this.bonusesAmount,
    required this.totalGrossIncome,
    this.pensionSystem,
    required this.pensionRetention,
    required this.essaludContribution,
    required this.judicialWithholding,
    required this.isAnomalousMl,
    required this.mlAnomalyScore,
    required this.hasNormativeInfraction,
    this.validationStatus = 'PENDIENTE',
  });

  factory MLAnomalyModel.fromJson(Map<String, dynamic> json) {
    return MLAnomalyModel(
      id: json['id']?.toString() ?? '',
      employeeDni: json['employee_dni']?.toString() ?? '',
      employeeFullname: json['employee_fullname']?.toString() ?? '',
      employmentRegime: json['employment_regime']?.toString() ?? 'CAS',
      jobPosition: json['job_position']?.toString(),
      departmentArea: json['department_area']?.toString(),
      baseSalary: (json['base_salary'] is num)
          ? (json['base_salary'] as num).toDouble()
          : double.tryParse(json['base_salary']?.toString() ?? '0') ?? 0.0,
      overtimeAmount: (json['overtime_amount'] is num)
          ? (json['overtime_amount'] as num).toDouble()
          : double.tryParse(json['overtime_amount']?.toString() ?? '0') ?? 0.0,
      bonusesAmount: (json['bonuses_amount'] is num)
          ? (json['bonuses_amount'] as num).toDouble()
          : double.tryParse(json['bonuses_amount']?.toString() ?? '0') ?? 0.0,
      totalGrossIncome: (json['total_gross_income'] is num)
          ? (json['total_gross_income'] as num).toDouble()
          : double.tryParse(json['total_gross_income']?.toString() ?? '0') ?? 0.0,
      pensionSystem: json['pension_system']?.toString(),
      pensionRetention: (json['pension_retention'] is num)
          ? (json['pension_retention'] as num).toDouble()
          : double.tryParse(json['pension_retention']?.toString() ?? '0') ?? 0.0,
      essaludContribution: (json['essalud_contribution'] is num)
          ? (json['essalud_contribution'] as num).toDouble()
          : double.tryParse(json['essalud_contribution']?.toString() ?? '0') ?? 0.0,
      judicialWithholding: (json['judicial_withholding'] is num)
          ? (json['judicial_withholding'] as num).toDouble()
          : double.tryParse(json['judicial_withholding']?.toString() ?? '0') ?? 0.0,
      isAnomalousMl: json['is_anomalous_ml'] == true,
      mlAnomalyScore: (json['ml_anomaly_score'] is num)
          ? (json['ml_anomaly_score'] as num).toDouble()
          : double.tryParse(json['ml_anomaly_score']?.toString() ?? '0') ?? 0.0,
      hasNormativeInfraction: json['has_normative_infraction'] == true,
      validationStatus: json['validation_status']?.toString() ?? 'PENDIENTE',
    );
  }
}
