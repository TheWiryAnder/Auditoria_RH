import uuid
from datetime import datetime
from typing import Optional
from sqlalchemy import String, Boolean, DateTime, ForeignKey, func
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship
from app.core.database import Base

class AuditedSystemInventory(Base):
    """
    Modelo ORM (SQLAlchemy 2.0+) para la tabla 'audited_systems_inventory' en PostgreSQL.
    Gestiona el censo y monitorización de bases de datos, aplicaciones y sistemas TI auditados
    de la Municipalidad Distrital de Nueva Cajamarca (MDNC) bajo directrices ISO/IEC 27001 (A.8).
    """
    __tablename__ = "audited_systems_inventory"

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        comment="Identificador único universal (UUID) del activo TI en inventario"
    )
    audit_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("audits.id", ondelete="CASCADE"),
        nullable=False,
        comment="Referencia al expediente de auditoría rector (audits.id)"
    )
    system_name: Mapped[str] = mapped_column(
        String(150),
        nullable=False,
        comment="Nombre del sistema o aplicación auditada (ej. SIAF - Módulo de Planillas)"
    )
    system_type: Mapped[str] = mapped_column(
        String(50),
        nullable=False,
        comment="Clasificación del sistema (ERP, Planillas, Biométrico, Gestor Documental)"
    )
    database_engine: Mapped[Optional[str]] = mapped_column(
        String(50),
        nullable=True,
        comment="Motor de base de datos gestor (PostgreSQL, SQL Server, Oracle, CSV)"
    )
    data_owner: Mapped[Optional[str]] = mapped_column(
        String(120),
        nullable=True,
        comment="Responsable o custodio funcional de los datos (ej. Subgerencia de RRHH)"
    )
    connection_status: Mapped[Optional[str]] = mapped_column(
        String(30),
        nullable=True,
        default="Desconectado",
        comment="Estado operativo de conexión: Conectado, Desconectado"
    )
    created_at: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True),
        server_default=func.now(),
        nullable=True,
        comment="Fecha y hora de registro del activo en inventario"
    )
    criticality_level: Mapped[Optional[str]] = mapped_column(
        String(20),
        nullable=True,
        default="Medio",
        comment="Nivel de criticidad para la auditoría: Crítico, Alto, Medio, Bajo"
    )
    contains_pii: Mapped[Optional[bool]] = mapped_column(
        Boolean,
        nullable=True,
        default=False,
        comment="Indica si almacena o procesa Datos Personales / Sensibles (Ley N° 29733)"
    )
    hosting_location: Mapped[Optional[str]] = mapped_column(
        String(50),
        nullable=True,
        default="On-Premise",
        comment="Ubicación de la infraestructura: On-Premise, Nube Pública, SaaS"
    )
    sync_frequency: Mapped[Optional[str]] = mapped_column(
        String(30),
        nullable=True,
        default="Diario",
        comment="Frecuencia de extracción o sincronización: Tiempo Real, Diario, Semanal, Mensual"
    )
    last_extraction_date: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True),
        nullable=True,
        comment="Fecha y hora de la última ingesta o validación de hash de datos"
    )
