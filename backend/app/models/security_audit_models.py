import uuid
from datetime import datetime
from decimal import Decimal
from typing import Optional

from sqlalchemy import (
    BigInteger,
    CHAR,
    CheckConstraint,
    DateTime,
    ForeignKey,
    Numeric,
    String,
    Text,
    func,
    text,
)
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base


class AccessSession(Base):
    __tablename__ = "access_sessions"
    __table_args__ = (
        CheckConstraint(
            "access_result IN ('Exitoso', 'Fallido_Contrasena', 'Fallido_Bloqueado')",
            name="access_sessions_access_result_check",
        ),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        server_default=text("gen_random_uuid()"),
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("system_users.id", ondelete="CASCADE"),
        nullable=False,
    )
    start_time: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), nullable=True
    )
    end_time: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)
    ip_address: Mapped[Optional[str]] = mapped_column(String(45), nullable=True)
    device_identifier: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    access_result: Mapped[Optional[str]] = mapped_column(String(30), nullable=True)


class DataTransactionLog(Base):
    __tablename__ = "data_transaction_logs"
    __table_args__ = (
        CheckConstraint(
            "operation_type IN ('INSERT', 'UPDATE', 'DELETE')",
            name="data_transaction_logs_operation_type_check",
        ),
    )

    id: Mapped[int] = mapped_column(BigInteger, primary_key=True, autoincrement=True)
    user_id: Mapped[Optional[uuid.UUID]] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("system_users.id", ondelete="SET NULL"),
        nullable=True,
    )
    session_id: Mapped[Optional[uuid.UUID]] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("access_sessions.id", ondelete="SET NULL"),
        nullable=True,
    )
    affected_table: Mapped[str] = mapped_column(String(100), nullable=False)
    modified_record_id: Mapped[str] = mapped_column(String(100), nullable=False)
    operation_type: Mapped[Optional[str]] = mapped_column(String(10), nullable=True)
    old_value: Mapped[Optional[dict]] = mapped_column(JSONB, nullable=True)
    new_value: Mapped[Optional[dict]] = mapped_column(JSONB, nullable=True)
    timestamp: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), nullable=True
    )


class DigitalSignatureEvidence(Base):
    __tablename__ = "digital_signature_evidences"

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        server_default=text("gen_random_uuid()"),
    )
    audit_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("audits.id", ondelete="CASCADE"),
        nullable=False,
    )
    employee_dni: Mapped[str] = mapped_column(String(15), nullable=False)
    document_type: Mapped[str] = mapped_column(String(100), nullable=False)
    document_hash: Mapped[str] = mapped_column(CHAR(64), nullable=False)
    signature_ip: Mapped[Optional[str]] = mapped_column(String(45), nullable=True)
    signature_timestamp: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True), nullable=True
    )


class PayrollAuditCycle(Base):
    __tablename__ = "payroll_audit_cycles"

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        server_default=text("gen_random_uuid()"),
    )
    audit_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("audits.id", ondelete="CASCADE"),
        nullable=False,
    )
    payment_period: Mapped[str] = mapped_column(String(50), nullable=False)
    total_dispersed_amount: Mapped[Decimal] = mapped_column(Numeric(15, 2), nullable=False)
    calculation_user_id: Mapped[Optional[uuid.UUID]] = mapped_column(
        UUID(as_uuid=True), ForeignKey("system_users.id"), nullable=True
    )
    authorization_user_id: Mapped[Optional[uuid.UUID]] = mapped_column(
        UUID(as_uuid=True), ForeignKey("system_users.id"), nullable=True
    )
    bank_file_hash: Mapped[Optional[str]] = mapped_column(CHAR(64), nullable=True)
    freeze_timestamp: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), nullable=True
    )


class SensitiveQueryLog(Base):
    __tablename__ = "sensitive_query_logs"

    id: Mapped[int] = mapped_column(BigInteger, primary_key=True, autoincrement=True)
    user_id: Mapped[Optional[uuid.UUID]] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("system_users.id", ondelete="SET NULL"),
        nullable=True,
    )
    screen_or_report: Mapped[str] = mapped_column(String(150), nullable=False)
    applied_filter: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    timestamp: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), nullable=True
    )


class SystemAccessLog(Base):
    __tablename__ = "system_access_logs"

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        server_default=text("gen_random_uuid()"),
    )
    system_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("audited_systems_inventory.id", ondelete="CASCADE"),
        nullable=False,
    )
    user_name: Mapped[str] = mapped_column(String(100), nullable=False)
    event_type: Mapped[str] = mapped_column(String(150), nullable=False)
    event_result: Mapped[str] = mapped_column(String(100), nullable=False)
    created_at: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True), server_default=func.current_timestamp(), nullable=True
    )


__all__ = [
    "AccessSession",
    "DataTransactionLog",
    "DigitalSignatureEvidence",
    "PayrollAuditCycle",
    "SensitiveQueryLog",
    "SystemAccessLog",
]
