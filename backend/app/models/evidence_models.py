import uuid
from datetime import datetime
from typing import Optional
from sqlalchemy import Column, String, Integer, DateTime, ForeignKey, func, Numeric, Boolean, Float
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column
from app.core.database import Base

class AuditEvidenceFile(Base):
    """
    Modelo ORM (SQLAlchemy 2.0+) para la tabla 'audit_evidence_files' en PostgreSQL.
    Gestiona los archivos digitales de evidencias (planillas, contratos, marcaciones biométricas)
    bajo estrictos estándares de Cadena de Custodia Forense y verificación de integridad criptográfica (SHA-256).
    """
    __tablename__ = "audit_evidence_files"

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        comment="Identificador único universal (UUID) del archivo de evidencia"
    )
    audit_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("audits.id", ondelete="CASCADE"),
        nullable=False,
        comment="Referencia al expediente de auditoría rector (audits.id)"
    )
    inventory_system_id: Mapped[Optional[uuid.UUID]] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("audited_systems_inventory.id", ondelete="SET NULL"),
        nullable=True,
        comment="Referencia al sistema o base de datos de origen en el inventario TI"
    )
    file_name: Mapped[str] = mapped_column(
        String(255),
        nullable=False,
        comment="Nombre original del archivo cargado (ej. planilla_cas_2026_01.csv)"
    )
    file_hash_sha256: Mapped[str] = mapped_column(
        String(64),
        nullable=False,
        comment="Firma criptográfica de integridad SHA-256 (64 caracteres hexadecimales)"
    )
    total_records: Mapped[int] = mapped_column(
        Integer,
        nullable=False,
        default=0,
        comment="Total de filas o registros procesados y validados del archivo"
    )
    created_at: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True),
        server_default=func.now(),
        nullable=True,
        comment="Fecha y hora de ingesta y firmado de la evidencia en el sistema"
    )

    # -------------------------------------------------------------------------------------------------
    # NOTA DE CADENA DE CUSTODIA FORENSE (Próxima iteración / Migración DDL):
    # En la siguiente iteración de despliegue se agregarán las siguientes columnas a PostgreSQL:
    # - uploaded_by: UUID / String (Auditor responsable de la custodia que subió el archivo)
    # - extraction_date: DateTime (Fecha y hora real de extracción desde el servidor de origen)
    # - provider_official: String(150) (Funcionario público municipal que entregó formalmente la data)
    # -------------------------------------------------------------------------------------------------


# Re-exportar PayrollEvidence desde app.models.evidence para compatibilidad sin duplicar definición
from app.models.evidence import PayrollEvidence
