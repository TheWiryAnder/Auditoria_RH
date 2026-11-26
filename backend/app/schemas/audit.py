from datetime import datetime
from typing import Optional
from uuid import UUID
from pydantic import BaseModel, ConfigDict, Field

class AuditBase(BaseModel):
    """
    Campos base compartidos para la gestión de expedientes de auditoría.
    """
    audit_code: str = Field(..., max_length=50, description="Código único de expediente de auditoría (ej. AUD-2026-001)")
    title: str = Field(..., max_length=255, description="Título o materia de examen de la auditoría")
    entity_name: Optional[str] = Field("Municipalidad Distrital de Nueva Cajamarca", max_length=150, description="Entidad pública")
    target_area: Optional[str] = Field(None, max_length=100, description="Dependencia o subgerencia auditada")
    fiscal_year: int = Field(..., ge=2000, le=2100, description="Año fiscal de la auditoría")
    audit_status: Optional[str] = Field("BORRADOR", max_length=30, description="Estado del expediente (BORRADOR, EN_PROCESO, EXECUTION, FINALIZADO)")

class AuditCreate(AuditBase):
    """
    Esquema para la creación de un nuevo expediente de auditoría.
    """
    pass

class AuditUpdate(BaseModel):
    """
    Esquema para la actualización parcial de un expediente de auditoría.
    """
    title: Optional[str] = Field(None, max_length=255)
    entity_name: Optional[str] = Field(None, max_length=150)
    target_area: Optional[str] = Field(None, max_length=100)
    fiscal_year: Optional[int] = Field(None, ge=2000, le=2100)
    audit_status: Optional[str] = Field(None, max_length=30)

class AuditResponse(AuditBase):
    """
    Esquema Pydantic que serializa la entidad de auditoría devuelta por PostgreSQL.
    Configurado con Pydantic V2 para leer directamente desde el modelo ORM de SQLAlchemy.
    """
    id: UUID = Field(..., description="Identificador único universal (UUID)")
    created_at: Optional[datetime] = Field(None, description="Fecha de creación")
    updated_at: Optional[datetime] = Field(None, description="Fecha de última actualización")

    model_config = ConfigDict(from_attributes=True)
