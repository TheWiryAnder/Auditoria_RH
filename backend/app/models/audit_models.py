import uuid
from datetime import datetime
from typing import Optional
from sqlalchemy import String, SmallInteger, DateTime, Boolean, func
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column
from app.core.database import Base

class Audit(Base):
    """
    Modelo ORM (SQLAlchemy 2.0+) para la tabla 'audits' en PostgreSQL.
    Gestiona los expedientes de auditoría del Sistema de Control Interno de RRHH
    de la Municipalidad Distrital de Nueva Cajamarca (MDNC).
    """
    __tablename__ = "audits"

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        comment="Identificador único universal (UUID) del expediente de auditoría"
    )
    audit_code: Mapped[str] = mapped_column(
        String(50),
        unique=True,
        nullable=False,
        index=True,
        comment="Código oficial del expediente (ej. AUD-2026-001)"
    )
    title: Mapped[str] = mapped_column(
        String(255),
        nullable=False,
        comment="Título u objetivo sintético de la auditoría"
    )
    entity_name: Mapped[Optional[str]] = mapped_column(
        String(150),
        nullable=True,
        default="Municipalidad Distrital de Nueva Cajamarca",
        comment="Nombre de la entidad pública auditada"
    )
    target_area: Mapped[Optional[str]] = mapped_column(
        String(100),
        nullable=True,
        comment="Área orgánica o dependencia bajo examen (ej. Recursos Humanos)"
    )
    fiscal_year: Mapped[int] = mapped_column(
        SmallInteger,
        nullable=False,
        comment="Año fiscal del ejercicio de control"
    )
    audit_status: Mapped[Optional[str]] = mapped_column(
        String(30),
        nullable=True,
        default="BORRADOR",
        comment="Estado del expediente: BORRADOR, EN_PROCESO, EXECUTION, FINALIZADO"
    )
    created_at: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True),
        server_default=func.now(),
        nullable=True,
        comment="Fecha y hora de creación y registro del expediente"
    )
    updated_at: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True),
        server_default=func.now(),
        onupdate=func.now(),
        nullable=True,
        comment="Fecha y hora de última modificación del expediente"
    )
    is_frozen: Mapped[Optional[bool]] = mapped_column(
        Boolean,
        default=False,
        nullable=True,
        comment="Estado de congelamiento según ISO 27001 tras firma digital"
    )
