from datetime import datetime
from pydantic import BaseModel, ConfigDict
from typing import Optional
from uuid import UUID

# -----------------------------------------------------------------------------
# Esquemas para la tabla 'audit_evidence_files' (Módulo 3: Recolección de Evidencias)
# -----------------------------------------------------------------------------

class EvidenceFileBase(BaseModel):
    audit_id: UUID
    inventory_system_id: Optional[UUID] = None
    file_name: str
    file_hash_sha256: str
    total_records: int

class EvidenceFileCreate(EvidenceFileBase):
    pass

class EvidenceFileResponse(BaseModel):
    id: UUID
    audit_id: UUID
    inventory_system_id: Optional[UUID] = None
    file_name: str
    file_hash_sha256: str
    total_records: int
    created_at: Optional[datetime] = None

    # Metadatos relacionales opcionales para visualización
    audit_code: Optional[str] = None
    audit_status: Optional[str] = None
    system_name: Optional[str] = None

    # Configuración Pydantic V2 para serializar modelos ORM
    model_config = ConfigDict(from_attributes=True)

# Alias para compatibilidad
AuditEvidenceFileResponse = EvidenceFileResponse


# -----------------------------------------------------------------------------
# Esquemas preexistentes para 'payroll_evidences' (Registros de detalle de planilla)
# -----------------------------------------------------------------------------

class PayrollEvidenceBase(BaseModel):
    employee_dni: str
    employee_fullname: str
    employment_regime: str
    department_area: Optional[str] = None
    
    base_salary: float
    overtime_amount: float
    total_gross_income: float
    
    is_anomalous_ml: bool
    ml_anomaly_score: float
    has_normative_infraction: bool

class PayrollEvidenceResponse(PayrollEvidenceBase):
    id: UUID

    model_config = ConfigDict(from_attributes=True)
