import uuid
from datetime import datetime
from typing import Optional, List
from sqlalchemy import String, Text, DateTime, ForeignKey, Boolean, func
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship
from app.core.database import Base

class AuditGeneratedReport(Base):
    """
    Modelo ORM para la tabla 'audit_generated_reports' en PostgreSQL.
    Gestiona los informes ejecutivos y dictámenes finales generados con IA,
    su versionamiento continuo, estatus de revisión humana y firma digital (ISO 27001).
    """
    __tablename__ = "audit_generated_reports"

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        comment="Identificador único universal (UUID) del informe"
    )
    audit_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("audits.id"),
        nullable=False,
        index=True,
        comment="Llave foránea al expediente de auditoría"
    )
    report_title: Mapped[str] = mapped_column(
        String(255),
        nullable=False,
        comment="Título oficial del dictamen o informe"
    )
    executive_summary: Mapped[str] = mapped_column(
        Text,
        nullable=False,
        comment="Resumen ejecutivo del informe de auditoría"
    )
    full_report_content: Mapped[str] = mapped_column(
        Text,
        nullable=False,
        comment="Cuerpo completo del dictamen en Markdown"
    )
    model_used: Mapped[Optional[str]] = mapped_column(
        String(50),
        nullable=True,
        default="GPT-4o (Audit-Tuned)",
        comment="Modelo fundacional de IA utilizado para la generación inicial"
    )
    generated_at: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True),
        server_default=func.now(),
        nullable=True,
        comment="Marca temporal de generación inicial"
    )
    report_version: Mapped[Optional[str]] = mapped_column(
        String(10),
        nullable=True,
        default="v1.0",
        comment="Versión del documento (ej. v1.0, v1.1, v1.2)"
    )
    report_status: Mapped[Optional[str]] = mapped_column(
        String(30),
        nullable=True,
        default="Borrador IA",
        comment="Estado del informe: 'Borrador IA', 'En Revisión Humana', 'Firmado/Emitido'"
    )
    is_frozen: Mapped[Optional[bool]] = mapped_column(
        Boolean,
        default=False,
        nullable=True,
        comment="Estado de congelamiento según ISO 27001 tras firma digital"
    )
    final_pdf_hash: Mapped[Optional[str]] = mapped_column(
        String(64),
        nullable=True,
        comment="Huella criptográfica SHA-256 del documento definitivo"
    )
    signed_at: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True),
        nullable=True,
        comment="Fecha y hora de estampación de la firma digital"
    )

    # Relaciones
    changelogs: Mapped[List["ReportChangeLog"]] = relationship(
        "ReportChangeLog",
        back_populates="report",
        cascade="all, delete-orphan",
        order_by="desc(ReportChangeLog.changed_at)"
    )


class ReportChangeLog(Base):
    """
    Modelo ORM para la tabla 'report_changelogs' en PostgreSQL.
    Registra de forma inmutable cada edición humana, cambio de versión y firma electrónica
    conforme a controles de auditoría de ciberseguridad (ISO 27001).
    """
    __tablename__ = "report_changelogs"

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        comment="Identificador único universal (UUID) del log de cambio"
    )
    report_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("audit_generated_reports.id"),
        nullable=False,
        index=True,
        comment="Llave foránea al informe modificado"
    )
    auditor_name: Mapped[str] = mapped_column(
        String(100),
        nullable=False,
        comment="Nombre o identificación del auditor que realizó el cambio"
    )
    change_description: Mapped[str] = mapped_column(
        Text,
        nullable=False,
        comment="Descripción del cambio realizado o evento de auditoría"
    )
    changed_at: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True),
        server_default=func.now(),
        nullable=True,
        comment="Marca temporal inmutable de la modificación"
    )

    # Relación inversa
    report: Mapped["AuditGeneratedReport"] = relationship(
        "AuditGeneratedReport",
        back_populates="changelogs"
    )
