from datetime import datetime
from typing import Optional
from uuid import UUID
from pydantic import BaseModel, ConfigDict, Field


class RiskBase(BaseModel):
    """Esquema base para la evaluación de riesgos y hallazgos según ISO 31000."""
    finding_code: str = Field(..., description="Código de identificación del hallazgo, ej. HALL-2026-001")
    finding_type: Optional[str] = Field("Normativo", description="Tipo de hallazgo: Normativo, Estadístico (ML), Operacional")
    risk_probability: int = Field(1, ge=1, le=5, description="Nivel de probabilidad según ISO 31000 (1 a 5)")
    risk_impact: int = Field(1, ge=1, le=5, description="Nivel de impacto según ISO 31000 (1 a 5)")
    risk_level: Optional[str] = Field("Medio", description="Nivel de riesgo consolidado: Crítico, Alto, Medio, Bajo")
    condition_text: str = Field(..., description="Condición: Lo que es (hecho u observación detectada)")
    criteria_text: str = Field(..., description="Criterio: Lo que debe ser (norma, directiva o baseline)")
    cause_text: Optional[str] = Field(None, description="Causa: Motivo o raíz de la desviación detectada")
    effect_text: Optional[str] = Field(None, description="Efecto: Consecuencia o impacto en la gestión de la entidad")
    recommendation_text: Optional[str] = Field(None, description="Recomendación: Medida correctiva sugerida")
    status: Optional[str] = Field("Evaluado", description="Estado del hallazgo: Evaluado, En Tratamiento, Subsanado")
    assigned_office: Optional[str] = Field("Subgerencia de RRHH", description="Área responsable del tratamiento del riesgo")
    financial_exposure: Optional[float] = Field(0.0, description="Exposición económica total estimada en soles (S/)")
    response_strategy: Optional[str] = Field("Mitigar", description="Estrategia de tratamiento: Mitigar, Evitar, Transferir, Aceptar")


class RiskCreate(RiskBase):
    """Esquema para crear un nuevo riesgo desde la Calculadora Forense."""
    audit_id: Optional[UUID] = Field(None, description="ID del expediente de auditoría (se autoasigna si no se envía)")
    payroll_evidence_id: Optional[UUID] = Field(None, description="ID del registro de planilla vinculado opcional")


class RiskResponse(RiskBase):
    """
    Esquema de respuesta detallada de evaluación de riesgos.
    Incluye los datos enriquecidos mediante JOIN con la tabla de evidencias (empleado).
    """
    id: UUID
    audit_id: UUID
    payroll_evidence_id: Optional[UUID] = None
    created_at: Optional[datetime] = None
    risk_score: int = Field(1, description="Score cuantitativo de riesgo (Probabilidad x Impacto, rango 1 a 25)")
    
    # Campos enriquecidos del empleado (JOIN con payroll_evidences)
    employee_fullname: Optional[str] = Field("Sin empleado específico", description="Nombre completo del servidor público evaluado")
    employee_dni: Optional[str] = Field(None, description="DNI del servidor público")
    job_position: Optional[str] = Field(None, description="Cargo o puesto de trabajo")
    employment_regime: Optional[str] = Field(None, description="Régimen laboral (CAS, 276, 728, etc.)")

    model_config = ConfigDict(from_attributes=True)
