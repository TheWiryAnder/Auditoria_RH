import uuid
from datetime import datetime, timezone
from typing import List, Optional
from sqlalchemy import String, Integer, SmallInteger, DateTime, ForeignKey, UniqueConstraint, CheckConstraint, func
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship, foreign
from app.core.database import Base

class SystemUser(Base):
    """
    Modelo ORM (SQLAlchemy 2.0+) para la tabla 'system_users'.
    Gestiona las credenciales y el estado de cuenta de los auditores y administradores.
    """
    __tablename__ = "system_users"

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        comment="Identificador único universal (UUID) del usuario"
    )
    username: Mapped[str] = mapped_column(
        String(50),
        unique=True,
        nullable=False,
        index=True,
        comment="Nombre de usuario o cuenta institucional"
    )
    password_hash: Mapped[str] = mapped_column(
        String(255),
        nullable=False,
        comment="Hash seguro de la contraseña (bcrypt)"
    )
    associated_employee_id: Mapped[Optional[int]] = mapped_column(
        Integer,
        nullable=True,
        comment="ID opcional del empleado asociado en RRHH"
    )
    account_status: Mapped[Optional[str]] = mapped_column(
        String(20),
        default="Activo",
        nullable=True,
        comment="Estado de la cuenta: Activo, Inactivo, Bloqueado"
    )
    expiration_date: Mapped[Optional[datetime]] = mapped_column(
        DateTime,
        nullable=True,
        comment="Fecha límite de vigencia de la cuenta"
    )
    failed_attempts: Mapped[Optional[int]] = mapped_column(
        SmallInteger,
        default=0,
        nullable=True,
        comment="Contador de intentos fallidos de autenticación"
    )
    created_at: Mapped[Optional[datetime]] = mapped_column(
        DateTime(timezone=True),
        server_default=func.now(),
        nullable=True,
        comment="Fecha y hora de creación del usuario"
    )

    __table_args__ = (
        CheckConstraint(
            "account_status IN ('Activo', 'Inactivo', 'Bloqueado')",
            name="system_users_account_status_check"
        ),
    )

    # Relación uno a muchos con el mapeo de roles
    roles: Mapped[List["UserRoleMapping"]] = relationship(
        "UserRoleMapping",
        back_populates="user",
        cascade="all, delete-orphan",
        lazy="selectin"
    )

    @property
    def role_names(self) -> List[str]:
        """Retorna la lista de nombres de roles asignados al usuario."""
        return [mapping.role_name for mapping in self.roles]


class RolePermission(Base):
    """
    Modelo ORM (SQLAlchemy 2.0+) para la tabla 'roles_permissions'.
    Define la matriz de control de acceso basada en roles (RBAC) para los 10 módulos del sistema.
    """
    __tablename__ = "roles_permissions"

    __table_args__ = (
        UniqueConstraint(
            "role_name",
            "system_module",
            "authorized_action",
            name="roles_permissions_role_name_system_module_authorized_action_key"
        ),
        CheckConstraint(
            "authorized_action IN ('CREATE', 'READ', 'UPDATE', 'DELETE')",
            name="roles_permissions_authorized_action_check"
        ),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        comment="Identificador único universal (UUID) de la regla de permiso"
    )
    role_name: Mapped[str] = mapped_column(
        String(50),
        nullable=False,
        index=True,
        comment="Nombre del rol (ej. Auditor_Lider, Especialista_RRHH, Administrador)"
    )
    system_module: Mapped[str] = mapped_column(
        String(100),
        nullable=False,
        comment="Módulo del sistema (ej. Recolección de evidencias, Motor de anomalías ML)"
    )
    authorized_action: Mapped[Optional[str]] = mapped_column(
        String(20),
        nullable=True,
        comment="Acción permitida: CREATE, READ, UPDATE, DELETE"
    )


class UserRoleMapping(Base):
    """
    Modelo ORM (SQLAlchemy 2.0+) para la tabla 'user_roles_mapping'.
    Tabla intermedia que asocia usuarios con uno o más roles del sistema.
    """
    __tablename__ = "user_roles_mapping"

    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("system_users.id", ondelete="CASCADE"),
        primary_key=True,
        comment="FK al identificador del usuario en system_users"
    )
    role_name: Mapped[str] = mapped_column(
        String(50),
        primary_key=True,
        comment="Nombre del rol asignado"
    )

    # Relación inversa hacia el usuario
    user: Mapped["SystemUser"] = relationship(
        "SystemUser",
        back_populates="roles"
    )

    # Relación virtual/declarativa hacia los permisos del rol mediante role_name
    permissions: Mapped[List["RolePermission"]] = relationship(
        "RolePermission",
        primaryjoin="UserRoleMapping.role_name == foreign(RolePermission.role_name)",
        viewonly=True,
        lazy="selectin"
    )
