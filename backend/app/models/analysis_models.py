import uuid
from datetime import datetime, date
from typing import Optional, List
from sqlalchemy import (
    Column, String, SmallInteger, Integer, Numeric, Boolean, Float,
    Text, DateTime, Date, ForeignKey, func
)
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship
from app.core.database import Base


class PayrollEvidence(Base):
    """
    Modelo ORM para la tabla 'payroll_evidences' en PostgreSQL.
    Almacena los registros analíticos detallados de planillas de haberes por empleado.
    """
    __tablename__ = "payroll_evidences"

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        comment="Identificador único del registro de planilla"
    )
    evidence_file_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("audit_evidence_files.id", ondelete="CASCADE"),
        nullable=False,
        comment="Referencia al archivo de evidencia origen"
    )
    audit_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("audits.id", ondelete="CASCADE"),
        nullable=False,
        comment="Referencia al expediente de auditoría"
    )
    period_year: Mapped[int] = mapped_column(SmallInteger, nullable=False, default=2026)
    period_month: Mapped[int] = mapped_column(SmallInteger, nullable=False, default=7)
    employee_dni: Mapped[str] = mapped_column(String(15), nullable=False, index=True)
    employee_fullname: Mapped[str] = mapped_column(String(255), nullable=False)
    employment_regime: Mapped[str] = mapped_column(String(100), nullable=False)
    job_position: Mapped[Optional[str]] = mapped_column(String(150), nullable=True)
    department_area: Mapped[Optional[str]] = mapped_column(String(150), nullable=True)

    base_salary: Mapped[float] = mapped_column(Numeric(10, 2), nullable=False, default=0.00)
    overtime_amount: Mapped[float] = mapped_column(Numeric(10, 2), nullable=False, default=0.00)
    bonuses_amount: Mapped[float] = mapped_column(Numeric(10, 2), nullable=False, default=0.00)
    total_gross_income: Mapped[float] = mapped_column(Numeric(10, 2), nullable=False, default=0.00)

    pension_system: Mapped[Optional[str]] = mapped_column(String(80), nullable=True)
    pension_retention: Mapped[float] = mapped_column(Numeric(10, 2), nullable=False, default=0.00)
    essalud_contribution: Mapped[float] = mapped_column(Numeric(10, 2), nullable=False, default=0.00)
    judicial_withholding: Mapped[float] = mapped_column(Numeric(10, 2), nullable=False, default=0.00)

    vacation_days: Mapped[Optional[int]] = mapped_column(SmallInteger, nullable=True, default=0)
    license_days: Mapped[Optional[int]] = mapped_column(SmallInteger, nullable=True, default=0)
    biometric_overtime_hours: Mapped[Optional[float]] = mapped_column(Numeric(10, 2), nullable=True, default=0.00)
    reference_rmv: Mapped[float] = mapped_column(Numeric(10, 2), nullable=False, default=1025.00)
    reference_uit: Mapped[float] = mapped_column(Numeric(10, 2), nullable=False, default=5150.00)

    is_anomalous_ml: Mapped[Optional[bool]] = mapped_column(Boolean, nullable=True, default=False)
    ml_anomaly_score: Mapped[Optional[float]] = mapped_column(Float, nullable=True, default=0.0)
    has_normative_infraction: Mapped[Optional[bool]] = mapped_column(Boolean, nullable=True, default=False)
    auditor_decision: Mapped[str] = mapped_column(
        String(30),
        nullable=False,
        default="PENDIENTE",
        server_default="PENDIENTE",
        comment="Decisión del auditor: PENDIENTE, CONFIRMADO, DESCARTADO"
    )
    created_at: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True),
        server_default=func.now(),
        nullable=True
    )

    # Relaciones ORM
    infractions: Mapped[list["AuditDetectedInfraction"]] = relationship(
        "AuditDetectedInfraction",
        back_populates="payroll_evidence",
        cascade="all, delete-orphan"
    )
    findings: Mapped[list["AuditFinding"]] = relationship(
        "AuditFinding",
        back_populates="payroll_evidence"
    )


class AuditRuleCatalog(Base):
    """
    Modelo ORM para la tabla 'audit_rules_catalog' en PostgreSQL.
    Catálogo normativo de reglas de auditoría y validación legal de haberes parametrizables (Low-Code).
    """
    __tablename__ = "audit_rules_catalog"

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        comment="Identificador único de la regla"
    )
    rule_code: Mapped[str] = mapped_column(String(30), unique=True, nullable=False, index=True)
    rule_title: Mapped[str] = mapped_column(String(200), nullable=False)
    legal_basis: Mapped[str] = mapped_column(String(255), nullable=False)
    rule_severity: Mapped[Optional[str]] = mapped_column(String(20), nullable=True, default="MEDIUM")
    is_active: Mapped[Optional[bool]] = mapped_column(Boolean, nullable=True, default=True)

    # Nuevos campos parametrizables (Low-Code)
    rule_type: Mapped[Optional[str]] = mapped_column(String(30), nullable=True, default="Automatizada")
    target_variable: Mapped[Optional[str]] = mapped_column(String(100), nullable=True)
    logical_operator: Mapped[Optional[str]] = mapped_column(String(10), nullable=True)
    limit_value: Mapped[Optional[str]] = mapped_column(String(50), nullable=True)
    rule_version: Mapped[Optional[str]] = mapped_column(String(10), nullable=True, default="v1.0")
    valid_from: Mapped[Optional[date]] = mapped_column(Date, nullable=True)
    valid_to: Mapped[Optional[date]] = mapped_column(Date, nullable=True)

    # Relaciones ORM
    infractions: Mapped[list["AuditDetectedInfraction"]] = relationship(
        "AuditDetectedInfraction",
        back_populates="rule"
    )


class AuditDetectedInfraction(Base):
    """
    Modelo ORM para la tabla 'audit_detected_infractions' en PostgreSQL.
    Contiene las infracciones y desvíos normativos/IA detectados con su debida justificación.
    """
    __tablename__ = "audit_detected_infractions"

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        comment="Identificador único de la infracción detectada"
    )
    audit_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("audits.id", ondelete="CASCADE"),
        nullable=False,
        comment="Expediente de auditoría rector"
    )
    payroll_evidence_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("payroll_evidences.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
        comment="Registro de planilla de la evidencia evaluada"
    )
    rule_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("audit_rules_catalog.id", ondelete="CASCADE"),
        nullable=False,
        comment="Regla legal o algorítmica transgredida"
    )
    detected_value: Mapped[str] = mapped_column(Text, nullable=False)
    expected_value: Mapped[str] = mapped_column(Text, nullable=False)
    explanation: Mapped[str] = mapped_column(Text, nullable=False)
    created_at: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True),
        server_default=func.now(),
        nullable=True
    )

    # Relaciones ORM
    payroll_evidence: Mapped["PayrollEvidence"] = relationship(
        "PayrollEvidence",
        back_populates="infractions"
    )
    rule: Mapped["AuditRuleCatalog"] = relationship(
        "AuditRuleCatalog",
        back_populates="infractions"
    )


class AuditFinding(Base):
    """
    Modelo ORM para la tabla 'audit_findings' en PostgreSQL.
    Evaluación cuantitativa y cualitativa de riesgos según ISO 31000.
    Incluye exposición financiera y estrategia de tratamiento del riesgo.
    """
    __tablename__ = "audit_findings"

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        comment="Identificador único del hallazgo / riesgo"
    )
    audit_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("audits.id", ondelete="CASCADE"),
        nullable=False,
        comment="Referencia al expediente de auditoría rector"
    )
    payroll_evidence_id: Mapped[Optional[uuid.UUID]] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("payroll_evidences.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
        comment="Referencia opcional al registro de planilla del empleado"
    )
    finding_code: Mapped[str] = mapped_column(String(50), nullable=False, index=True)
    finding_type: Mapped[str] = mapped_column(String(50), nullable=False, default="Normativo")
    risk_probability: Mapped[Optional[int]] = mapped_column(SmallInteger, nullable=True, default=1)
    risk_impact: Mapped[Optional[int]] = mapped_column(SmallInteger, nullable=True, default=1)
    risk_level: Mapped[str] = mapped_column(String(50), nullable=False, default="Medio")
    condition_text: Mapped[str] = mapped_column(Text, nullable=False)
    criteria_text: Mapped[str] = mapped_column(Text, nullable=False)
    cause_text: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    effect_text: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    recommendation_text: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    status: Mapped[Optional[str]] = mapped_column(String(50), nullable=True, default="Evaluado")
    assigned_office: Mapped[Optional[str]] = mapped_column(String(100), nullable=True, default="Subgerencia de RRHH")
    created_at: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True),
        server_default=func.now(),
        nullable=True
    )
    # Campos obligatorios para el Módulo 7 (Riesgos ISO 31000)
    financial_exposure: Mapped[Optional[float]] = mapped_column(Numeric(12, 2), nullable=True, default=0.0)
    response_strategy: Mapped[Optional[str]] = mapped_column(String(50), nullable=True, default="Mitigar")

    # Campos de control de plazos y evidencias digitales (Módulo 9)
    notification_date: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True),
        nullable=True,
        comment="Fecha oficial de notificación del hallazgo al área auditada"
    )
    deadline_date: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True),
        nullable=True,
        comment="Fecha límite improrrogable para subsanar o emitir descargos"
    )
    remediation_pdf_hash: Mapped[Optional[str]] = mapped_column(
        String(64),
        nullable=True,
        comment="Firma digital criptográfica SHA-256 del informe o resolución de subsanación"
    )

    # Relaciones ORM
    payroll_evidence: Mapped[Optional["PayrollEvidence"]] = relationship(
        "PayrollEvidence",
        back_populates="findings"
    )
    logs: Mapped[List["AuditFindingLog"]] = relationship(
        "AuditFindingLog",
        back_populates="finding",
        cascade="all, delete-orphan",
        order_by="AuditFindingLog.created_at.desc()"
    )


class AuditFindingLog(Base):
    """
    Modelo ORM para la tabla 'audit_finding_logs' en PostgreSQL.
    Registra el historial inmutable de acciones, comentarios y cambios de estado sobre los hallazgos.
    """
    __tablename__ = "audit_finding_logs"

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        comment="Identificador único del registro de auditoría/log"
    )
    finding_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("audit_findings.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
        comment="Referencia al hallazgo auditado"
    )
    author_name: Mapped[str] = mapped_column(String(100), nullable=False, default="Auditor Interno")
    action_type: Mapped[str] = mapped_column(String(50), nullable=False, default="Actualización")
    comment_text: Mapped[str] = mapped_column(Text, nullable=False)
    created_at: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True),
        server_default=func.now(),
        nullable=True
    )

    finding: Mapped["AuditFinding"] = relationship("AuditFinding", back_populates="logs")


