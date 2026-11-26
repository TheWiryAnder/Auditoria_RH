from datetime import datetime
from typing import Optional, List, Union
from uuid import UUID
from pydantic import BaseModel, ConfigDict


from datetime import datetime, date


class AuditRuleCatalogResponse(BaseModel):
    """Esquema de respuesta para una regla del catálogo normativo parametrizable."""
    id: UUID
    rule_code: str
    rule_title: str
    legal_basis: str
    rule_severity: Optional[str] = "MEDIUM"
    is_active: Optional[bool] = True
    rule_type: Optional[str] = "Automatizada"
    target_variable: Optional[str] = None
    logical_operator: Optional[str] = None
    limit_value: Optional[str] = None
    rule_version: Optional[str] = "v1.0"
    valid_from: Optional[date] = None
    valid_to: Optional[date] = None

    model_config = ConfigDict(from_attributes=True)


class AuditDetectedInfractionResponse(BaseModel):
    """Esquema para una infracción o desvío detectado."""
    id: UUID
    audit_id: UUID
    payroll_evidence_id: UUID
    rule_id: UUID
    detected_value: str
    expected_value: str
    explanation: str
    created_at: Optional[datetime] = None

    model_config = ConfigDict(from_attributes=True)


class AnalysisResultItemResponse(BaseModel):
    """
    Esquema integral que consolida el resultado del JOIN entre:
    - payroll_evidences
    - audit_detected_infractions
    - audit_rules_catalog
    Proporciona al auditor los datos completos del empleado, la anomalía y su justificación XAI.
    """
    id: UUID
    payroll_evidence_id: UUID
    rule_id: UUID
    audit_id: UUID

    # Datos del Empleado y Puesto
    employee_dni: str
    employee_fullname: str
    job_position: Optional[str] = None
    department_area: Optional[str] = None
    employment_regime: Optional[str] = None

    # Datos Financieros Clave
    base_salary: float = 0.0
    overtime_amount: float = 0.0
    total_gross_income: float = 0.0

    # Puntuación y Detección de Machine Learning
    ml_anomaly_score: float = 0.0
    is_anomalous_ml: bool = False
    has_normative_infraction: bool = False

    # Regla Transgredida
    rule_code: str
    rule_title: str
    legal_basis: str
    rule_severity: str = "MEDIUM"
    priority: str = "Medio"

    # Valores Forenses y Explicabilidad (XAI)
    detected_value: str
    expected_value: str
    explanation: str

    created_at: Optional[datetime] = None
    auditor_decision: Optional[str] = "PENDIENTE"

    model_config = ConfigDict(from_attributes=True)


class AnalysisSummaryResponse(BaseModel):
    """Esquema resumen con los KPIs y la lista completa de resultados."""
    total_records_analyzed: int
    critical_alerts_count: int
    false_positives_count: int
    results: List[AnalysisResultItemResponse]

    model_config = ConfigDict(from_attributes=True)


class AuditorDecisionRequest(BaseModel):
    """Payload para registrar la decisión del auditor (Confirmar Hallazgo o Descartar Falso Positivo)."""
    infraction_id: UUID
    decision: str  # 'CONFIRMAR_HALLAZGO' o 'DESCARTAR_FALSO_POSITIVO'
    comments: Optional[str] = None


class DecisionUpdatePayload(BaseModel):
    """Payload para PUT /api/v1/analysis/results/{evidence_id}/decision"""
    decision: str  # 'CONFIRMADO', 'DESCARTADO', 'PENDIENTE'
    risk_probability: Optional[int] = 3
    risk_impact: Optional[int] = 3
    risk_level: Optional[str] = "Medio"
    status: Optional[str] = "Activo"
    financial_exposure: Optional[float] = None


class ConfirmFindingRequest(BaseModel):
    """Payload para POST /api/v1/analysis/confirm"""
    evidence_id: Optional[UUID] = None
    payroll_evidence_id: Optional[UUID] = None
    infraction_id: Optional[UUID] = None
    decision: Optional[str] = "CONFIRMADO"
    risk_probability: Optional[int] = 3
    risk_impact: Optional[int] = 3
    risk_level: Optional[str] = "Medio"
    status: Optional[str] = "Activo"
    financial_exposure: Optional[float] = None


class PaginatedAnalysisResultResponse(BaseModel):
    """Respuesta paginada para GET /api/v1/analysis/results"""
    total_records: int
    data: List[AnalysisResultItemResponse]

    model_config = ConfigDict(from_attributes=True)


class ExecuteHybridRequest(BaseModel):
    """Payload para POST /api/v1/analysis/execute-hybrid exigiendo evidence_id."""
    evidence_id: Optional[Union[UUID, str]] = None

