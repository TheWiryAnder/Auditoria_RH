/// Modelos de datos para el Dashboard Ejecutivo de BI (Módulo 8)
/// Plataforma de Inteligencia Artificial para Auditoría de Sistemas
/// Municipalidad Distrital de Nueva Cajamarca (MDNC)
library;

class DashboardKpisModel {
  final double totalExposure;
  final int activeFindings;
  final double mitigationRate;

  const DashboardKpisModel({
    required this.totalExposure,
    required this.activeFindings,
    required this.mitigationRate,
  });

  factory DashboardKpisModel.fromJson(Map<String, dynamic> json) {
    return DashboardKpisModel(
      totalExposure: (json['total_exposure'] as num?)?.toDouble() ?? 0.0,
      activeFindings: (json['active_findings'] as num?)?.toInt() ?? 0,
      mitigationRate: (json['mitigation_rate'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'total_exposure': totalExposure,
      'active_findings': activeFindings,
      'mitigation_rate': mitigationRate,
    };
  }
}

class TrendPeriodModel {
  final String period;
  final double financialExposure;
  final int solvedCount;

  const TrendPeriodModel({
    required this.period,
    required this.financialExposure,
    required this.solvedCount,
  });

  factory TrendPeriodModel.fromJson(Map<String, dynamic> json) {
    return TrendPeriodModel(
      period: json['period']?.toString() ?? '',
      financialExposure: (json['financial_exposure'] as num?)?.toDouble() ?? 0.0,
      solvedCount: (json['solved_count'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'period': period,
      'financial_exposure': financialExposure,
      'solved_count': solvedCount,
    };
  }
}

class RiskDistributionModel {
  final String level;
  final int count;
  final double percentage;

  const RiskDistributionModel({
    required this.level,
    required this.count,
    required this.percentage,
  });

  factory RiskDistributionModel.fromJson(Map<String, dynamic> json) {
    return RiskDistributionModel(
      level: json['level']?.toString() ?? 'Medio',
      count: (json['count'] as num?)?.toInt() ?? 0,
      percentage: (json['percentage'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'level': level,
      'count': count,
      'percentage': percentage,
    };
  }
}

class FindingTypeModel {
  final String type;
  final int count;

  const FindingTypeModel({
    required this.type,
    required this.count,
  });

  factory FindingTypeModel.fromJson(Map<String, dynamic> json) {
    return FindingTypeModel(
      type: json['type']?.toString() ?? 'Normativo',
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'type': type,
      'count': count,
    };
  }
}

class TopRiskModel {
  final String id;
  final String findingCode;
  final String findingType;
  final String employeeName;
  final String departmentArea;
  final String detail;
  final double financialExposure;
  final String riskLevel;
  final String status;

  const TopRiskModel({
    required this.id,
    required this.findingCode,
    required this.findingType,
    required this.employeeName,
    required this.departmentArea,
    required this.detail,
    required this.financialExposure,
    required this.riskLevel,
    required this.status,
  });

  factory TopRiskModel.fromJson(Map<String, dynamic> json) {
    return TopRiskModel(
      id: json['id']?.toString() ?? '',
      findingCode: json['finding_code']?.toString() ?? '',
      findingType: json['finding_type']?.toString() ?? 'Normativo',
      employeeName: json['employee_name']?.toString() ?? 'Servidor Municipal',
      departmentArea: json['department_area']?.toString() ?? 'Subgerencia de RRHH',
      detail: json['detail']?.toString() ?? '',
      financialExposure: (json['financial_exposure'] as num?)?.toDouble() ?? 0.0,
      riskLevel: json['risk_level']?.toString() ?? 'Alto',
      status: json['status']?.toString() ?? 'Evaluado',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'finding_code': findingCode,
      'finding_type': findingType,
      'employee_name': employeeName,
      'department_area': departmentArea,
      'detail': detail,
      'financial_exposure': financialExposure,
      'risk_level': riskLevel,
      'status': status,
    };
  }
}

class ExecutiveDashboardModel {
  final DashboardKpisModel kpis;
  final List<TrendPeriodModel> trendData;
  final List<RiskDistributionModel> riskDistribution;
  final List<FindingTypeModel> findingTypes;
  final List<TopRiskModel> top5Risks;

  const ExecutiveDashboardModel({
    required this.kpis,
    required this.trendData,
    required this.riskDistribution,
    required this.findingTypes,
    required this.top5Risks,
  });

  factory ExecutiveDashboardModel.fromJson(Map<String, dynamic> json) {
    final kpisJson = json['kpis'] as Map<String, dynamic>? ?? {};
    final trendList = json['trend_data'] as List<dynamic>? ?? [];
    final riskList = json['risk_distribution'] as List<dynamic>? ?? [];
    final typeList = json['finding_types'] as List<dynamic>? ?? [];
    final topList = json['top_5_risks'] as List<dynamic>? ?? [];

    return ExecutiveDashboardModel(
      kpis: DashboardKpisModel.fromJson(kpisJson),
      trendData: trendList.map((e) => TrendPeriodModel.fromJson(e as Map<String, dynamic>)).toList(),
      riskDistribution: riskList.map((e) => RiskDistributionModel.fromJson(e as Map<String, dynamic>)).toList(),
      findingTypes: typeList.map((e) => FindingTypeModel.fromJson(e as Map<String, dynamic>)).toList(),
      top5Risks: topList.map((e) => TopRiskModel.fromJson(e as Map<String, dynamic>)).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'kpis': kpis.toJson(),
      'trend_data': trendData.map((e) => e.toJson()).toList(),
      'risk_distribution': riskDistribution.map((e) => e.toJson()).toList(),
      'finding_types': findingTypes.map((e) => e.toJson()).toList(),
      'top_5_risks': top5Risks.map((e) => e.toJson()).toList(),
    };
  }
}
