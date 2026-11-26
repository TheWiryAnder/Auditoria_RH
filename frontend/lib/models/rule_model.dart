/// Modelo de datos para las Reglas de Auditoría Parametrizables (Low-Code)
/// Módulo 5: Motor de Reglas de Auditoría
/// Municipalidad Distrital de Nueva Cajamarca (MDNC)
class RuleModel {
  final String id;
  final String ruleCode;
  final String ruleTitle;
  final String legalBasis;
  final String ruleSeverity; // 'Crítico', 'Alto', 'Medio', 'Bajo'
  final bool isActive;
  final String ruleType; // 'Automatizada', 'Manual'
  final String? targetVariable;
  final String? logicalOperator;
  final String? limitValue;
  final String ruleVersion; // ej. 'v1.0', 'v2.1'
  final DateTime? validFrom;
  final DateTime? validTo;
  final String? executableFormula;

  const RuleModel({
    required this.id,
    required this.ruleCode,
    required this.ruleTitle,
    required this.legalBasis,
    this.ruleSeverity = 'Medio',
    this.isActive = true,
    this.ruleType = 'Automatizada',
    this.targetVariable,
    this.logicalOperator,
    this.limitValue,
    this.ruleVersion = 'v1.0',
    this.validFrom,
    this.validTo,
    this.executableFormula,
  });

  /// Construye o retorna la fórmula ejecutable concatenada:
  /// Ej: IF [overtime_amount] > 0 -> ALERT
  String get formula {
    if (executableFormula != null && executableFormula!.isNotEmpty) {
      return executableFormula!;
    }
    final variable = targetVariable != null && targetVariable!.isNotEmpty
        ? '[$targetVariable]'
        : '[variable]';
    final op = logicalOperator != null && logicalOperator!.isNotEmpty
        ? logicalOperator!
        : '>';
    final limit = limitValue != null && limitValue!.isNotEmpty
        ? limitValue!
        : '0';
    return 'IF $variable $op $limit -> ALERT';
  }

  /// Alias en español para la fórmula ejecutable
  String get formulaEjecutable => formula;

  /// Indica si la regla tiene severidad crítica
  bool get isCritical {
    final sev = ruleSeverity.toLowerCase();
    return sev.contains('crít') || sev.contains('crit');
  }

  /// Indica si la regla tiene severidad crítica Y está activa
  bool get isCriticalActive => isCritical && isActive;

  factory RuleModel.fromJson(Map<String, dynamic> json) {
    DateTime? vFrom;
    if (json['valid_from'] != null) {
      vFrom = DateTime.tryParse(json['valid_from'].toString());
    }

    DateTime? vTo;
    if (json['valid_to'] != null) {
      vTo = DateTime.tryParse(json['valid_to'].toString());
    }

    // Normalizar severidad
    String sev = json['rule_severity']?.toString() ?? 'Medio';
    final sevUpper = sev.toUpperCase();
    if (sevUpper.contains('CRIT')) {
      sev = 'Crítico';
    } else if (sevUpper.contains('HIGH') || sevUpper == 'ALTO') {
      sev = 'Alto';
    } else if (sevUpper.contains('MED') || sevUpper == 'MEDIO') {
      sev = 'Medio';
    }

    return RuleModel(
      id: json['id']?.toString() ?? '',
      ruleCode: json['rule_code']?.toString() ?? 'R-HR-000',
      ruleTitle: json['rule_title']?.toString() ?? 'Sin título',
      legalBasis: json['legal_basis']?.toString() ?? 'Normativa no especificada',
      ruleSeverity: sev,
      isActive: json['is_active'] == true || json['is_active'] == null,
      ruleType: json['rule_type']?.toString() ?? 'Automatizada',
      targetVariable: json['target_variable']?.toString(),
      logicalOperator: json['logical_operator']?.toString(),
      limitValue: json['limit_value']?.toString(),
      ruleVersion: json['rule_version']?.toString() ?? 'v1.0',
      validFrom: vFrom,
      validTo: vTo,
      executableFormula: json['executable_formula']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'rule_code': ruleCode,
      'rule_title': ruleTitle,
      'legal_basis': legalBasis,
      'rule_severity': ruleSeverity,
      'is_active': isActive,
      'rule_type': ruleType,
      'target_variable': targetVariable,
      'logical_operator': logicalOperator,
      'limit_value': limitValue,
      'rule_version': ruleVersion,
      'valid_from': validFrom?.toIso8601String().substring(0, 10),
      'valid_to': validTo?.toIso8601String().substring(0, 10),
      'executable_formula': formula,
    };
  }

  RuleModel copyWith({
    String? ruleCode,
    String? ruleTitle,
    String? legalBasis,
    String? ruleSeverity,
    bool? isActive,
    String? ruleType,
    String? targetVariable,
    String? logicalOperator,
    String? limitValue,
    String? ruleVersion,
    DateTime? validFrom,
    DateTime? validTo,
    String? executableFormula,
  }) {
    return RuleModel(
      id: id,
      ruleCode: ruleCode ?? this.ruleCode,
      ruleTitle: ruleTitle ?? this.ruleTitle,
      legalBasis: legalBasis ?? this.legalBasis,
      ruleSeverity: ruleSeverity ?? this.ruleSeverity,
      isActive: isActive ?? this.isActive,
      ruleType: ruleType ?? this.ruleType,
      targetVariable: targetVariable ?? this.targetVariable,
      logicalOperator: logicalOperator ?? this.logicalOperator,
      limitValue: limitValue ?? this.limitValue,
      ruleVersion: ruleVersion ?? this.ruleVersion,
      validFrom: validFrom ?? this.validFrom,
      validTo: validTo ?? this.validTo,
      executableFormula: executableFormula ?? this.executableFormula,
    );
  }
}
