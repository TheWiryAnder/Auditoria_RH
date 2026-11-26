from datetime import datetime
from typing import Optional, List
from uuid import UUID
from pydantic import BaseModel, ConfigDict, Field


class FindingLogResponse(BaseModel):
    """Esquema de respuesta para los registros de auditoría y comentarios del hallazgo."""
    id: UUID
    finding_id: UUID
    author: str = Field(..., description="Nombre del auditor o usuario que ejecutó la acción")
    author_name: str = Field(..., description="Nombre oficial del autor")
    action: str = Field(..., description="Tipo o título de la acción ejecutada")
    action_type: str = Field(..., description="Identificador del tipo de acción")
    comment: str = Field(..., description="Detalle explicativo de la acción o comentario")
    comment_text: str = Field(..., description="Texto completo del comentario")
    created_at: Optional[datetime] = None

    model_config = ConfigDict(from_attributes=True)


class FindingPatchRequest(BaseModel):
    """
    Esquema de actualización parcial para el workflow del hallazgo.
    Permite modificar estado, adjuntar hash PDF de resolución y añadir logs de auditoría.
    """
    status: Optional[str] = Field(None, description="Nuevo estado del hallazgo: Abierto, En Proceso, Cerrado")
    remediation_pdf_hash: Optional[str] = Field(None, description="Firma criptográfica SHA-256 del PDF de resolución/sustento")
    action: Optional[str] = Field(None, description="Resumen breve de la acción para la bitácora")
    comment: Optional[str] = Field(None, description="Detalle u observación de auditoría ingresada por el usuario")
    author: Optional[str] = Field(None, description="Nombre del auditor responsable del cambio")
    assigned_office: Optional[str] = Field(None, description="Área asignada para responder")
    response_strategy: Optional[str] = Field(None, description="Estrategia de tratamiento del riesgo")
    deadline_date: Optional[datetime] = Field(None, description="Fecha límite de subsanación")
    notification_date: Optional[datetime] = Field(None, description="Fecha de notificación oficial")


class FindingResponse(BaseModel):
    """
    Esquema de respuesta completa del hallazgo para el Módulo 9.
    Incluye datos del servidor público evaluado, fechas de control de plazos y bitácora de logs.
    """
    id: UUID
    audit_id: UUID
    payroll_evidence_id: Optional[UUID] = None
    finding_code: str = Field(..., description="Código oficial del hallazgo, ej. HALL-2026-001")
    finding_type: str = Field("Normativo", description="Tipo de hallazgo")
    risk_probability: int = Field(1, description="Probabilidad (1 a 5)")
    risk_impact: int = Field(1, description="Impacto (1 a 5)")
    risk_level: str = Field("Medio", description="Nivel de riesgo consolidado")
    condition_text: str = Field(..., description="Condición observada")
    criteria_text: str = Field(..., description="Criterio normativo")
    cause_text: Optional[str] = None
    effect_text: Optional[str] = None
    recommendation_text: Optional[str] = None
    status: str = Field("Abierto", description="Estado del hallazgo: Abierto, En Proceso, Cerrado")
    assigned_office: Optional[str] = Field("Subgerencia de RRHH")
    created_at: Optional[datetime] = None
    financial_exposure: float = Field(0.0, description="Exposición económica estimada en soles")
    response_strategy: Optional[str] = Field("Mitigar")
    
    # Control de plazos y evidencias digitales
    notification_date: Optional[datetime] = None
    deadline_date: Optional[datetime] = None
    remediation_pdf_hash: Optional[str] = None

    # Datos enriquecidos del empleado
    employee_name: Optional[str] = Field("No asignado / General", description="Nombre completo del servidor público")
    employee_dni: Optional[str] = Field(None, description="DNI del empleado")
    department_area: Optional[str] = Field("Auditoría General", description="Área o gerencia")
    job_position: Optional[str] = None

    # Métricas calculadas de plazo
    days_remaining: Optional[int] = Field(None, description="Días restantes para vencer el plazo (negativo si vencido)")
    is_overdue: bool = Field(False, description="Indica si el hallazgo está 'En Proceso' y ya venció el plazo")

    # Bitácora inmutable de auditoría
    logs: List[FindingLogResponse] = Field(default_factory=list, description="Historial inmutable de logs y acciones")

    model_config = ConfigDict(from_attributes=True)
