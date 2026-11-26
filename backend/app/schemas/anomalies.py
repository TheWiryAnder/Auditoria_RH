from datetime import datetime
from typing import Optional
from uuid import UUID
from pydantic import BaseModel, ConfigDict


class MLAnomalyItemResponse(BaseModel):
    """
    Esquema de respuesta para los registros analizados por el algoritmo
    Isolation Forest en la tabla payroll_evidences.
    """
    id: UUID
    evidence_file_id: UUID
    audit_id: UUID

    period_year: int
    period_month: int
    employee_dni: str
    employee_fullname: str
    employment_regime: str
    job_position: Optional[str] = None
    department_area: Optional[str] = None

    base_salary: float = 0.0
    overtime_amount: float = 0.0
    bonuses_amount: float = 0.0
    total_gross_income: float = 0.0

    pension_system: Optional[str] = None
    pension_retention: float = 0.0
    essalud_contribution: float = 0.0
    judicial_withholding: float = 0.0

    vacation_days: Optional[int] = 0
    license_days: Optional[int] = 0
    biometric_overtime_hours: Optional[float] = 0.0
    reference_rmv: float = 1025.00
    reference_uit: float = 5150.00

    is_anomalous_ml: Optional[bool] = False
    ml_anomaly_score: Optional[float] = 0.0
    has_normative_infraction: Optional[bool] = False
    created_at: Optional[datetime] = None

    # Estado de validación por parte del auditor forense
    validation_status: Optional[str] = "PENDIENTE"

    model_config = ConfigDict(from_attributes=True)


class AnomalyValidationRequest(BaseModel):
    """Esquema para registrar la validación del auditor (hallazgo vs caso excepcional)."""
    status: str  # "CONFIRMADA" (Hallazgo) o "JUSTIFICADA" (Caso Excepcional)
    notes: Optional[str] = None
