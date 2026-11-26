from datetime import datetime
from typing import Optional
from uuid import UUID
from pydantic import BaseModel, ConfigDict, Field

class InventoryBase(BaseModel):
    """
    Campos base compartidos para el inventario de sistemas auditados (ISO/IEC 27001 A.8).
    """
    system_name: str = Field(..., max_length=150, description="Nombre del sistema o aplicación (ej. SIAF - Módulo de Planillas)")
    system_type: str = Field(..., max_length=50, description="Tipo de sistema (ERP, Planillas, Biométrico, Gestor Documental)")
    database_engine: Optional[str] = Field("PostgreSQL", max_length=50, description="Motor de BD (PostgreSQL, SQL Server, Oracle, CSV)")
    data_owner: Optional[str] = Field(None, max_length=120, description="Responsable funcional o custodio de los datos")
    connection_status: Optional[str] = Field("Conectado", max_length=30, description="Estado de enlace (Conectado, Desconectado)")
    criticality_level: Optional[str] = Field("Medio", max_length=20, description="Nivel de criticidad (Crítico, Alto, Medio, Bajo)")
    contains_pii: Optional[bool] = Field(False, description="Flag de protección de datos personales según Ley N° 29733")
    hosting_location: Optional[str] = Field("On-Premise", max_length=50, description="Ubicación de hosting (On-Premise, Nube Pública, SaaS)")
    sync_frequency: Optional[str] = Field("Diario", max_length=30, description="Frecuencia de extracción (Tiempo Real, Diario, Semanal, Mensual)")

class InventoryCreate(InventoryBase):
    """
    Esquema para registrar un nuevo activo TI en el inventario.
    Si audit_id no es suministrado, se asocia automáticamente a la primera auditoría activa.
    """
    audit_id: Optional[UUID] = Field(None, description="UUID del expediente de auditoría rector")

class InventoryUpdate(BaseModel):
    """
    Esquema para la actualización parcial de un activo TI.
    """
    system_name: Optional[str] = Field(None, max_length=150)
    system_type: Optional[str] = Field(None, max_length=50)
    database_engine: Optional[str] = Field(None, max_length=50)
    data_owner: Optional[str] = Field(None, max_length=120)
    connection_status: Optional[str] = Field(None, max_length=30)
    criticality_level: Optional[str] = Field(None, max_length=20)
    contains_pii: Optional[bool] = None
    hosting_location: Optional[str] = Field(None, max_length=50)
    sync_frequency: Optional[str] = Field(None, max_length=30)

class InventoryResponse(InventoryBase):
    """
    Esquema Pydantic para serializar activos de información devueltos por PostgreSQL.
    """
    id: UUID = Field(..., description="Identificador único universal (UUID) del activo")
    audit_id: UUID = Field(..., description="UUID del expediente de auditoría vinculado")
    created_at: Optional[datetime] = Field(None, description="Fecha de registro en inventario")
    last_extraction_date: Optional[datetime] = Field(None, description="Fecha de última extracción/sincronización")

    model_config = ConfigDict(from_attributes=True)
