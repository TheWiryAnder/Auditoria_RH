from typing import List, Optional
from uuid import UUID
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select, or_
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.api.deps import get_current_user
from app.models.auth_models import SystemUser
from app.models.audit_models import Audit
from app.models.inventory_models import AuditedSystemInventory
from app.schemas.inventory import InventoryResponse, InventoryCreate, InventoryUpdate

router = APIRouter()

@router.get(
    "",
    response_model=List[InventoryResponse],
    summary="Listar inventario de sistemas auditados",
    description="Consulta la tabla audited_systems_inventory en PostgreSQL y retorna la lista completa bajo ISO 27001. Requiere autenticación JWT."
)
@router.get("/", response_model=List[InventoryResponse], include_in_schema=False)
def get_inventory(
    criticality: Optional[str] = Query(None, description="Filtrar por nivel de criticidad (Crítico, Alto, Medio, Bajo)"),
    system_type: Optional[str] = Query(None, description="Filtrar por tipo de sistema (ERP, Planillas, Biométrico, Gestor Documental)"),
    search: Optional[str] = Query(None, description="Búsqueda por nombre de sistema, motor BD o custodio"),
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> List[AuditedSystemInventory]:
    """
    Retorna la lista de sistemas y bases de datos auditadas desde PostgreSQL.
    Aplica filtros opcionales de búsqueda y criticidad.
    """
    query = select(AuditedSystemInventory).order_by(AuditedSystemInventory.created_at.desc())

    if criticality and criticality.upper() != "TODOS":
        query = query.where(AuditedSystemInventory.criticality_level.ilike(f"%{criticality.strip()}%"))

    if system_type and system_type.upper() != "TODOS":
        query = query.where(AuditedSystemInventory.system_type.ilike(f"%{system_type.strip()}%"))

    if search:
        term = f"%{search.strip()}%"
        query = query.where(
            or_(
                AuditedSystemInventory.system_name.ilike(term),
                AuditedSystemInventory.database_engine.ilike(term),
                AuditedSystemInventory.system_type.ilike(term),
                AuditedSystemInventory.data_owner.ilike(term)
            )
        )

    inventory_items = db.scalars(query).all()
    return inventory_items

@router.get(
    "/{item_id}",
    response_model=InventoryResponse,
    summary="Obtener sistema por ID",
    description="Retorna el detalle técnico y de seguridad de un activo TI específico."
)
def get_inventory_item(
    item_id: UUID,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> AuditedSystemInventory:
    item = db.scalar(select(AuditedSystemInventory).where(AuditedSystemInventory.id == item_id))
    if not item:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Activo TI con ID '{item_id}' no encontrado en el inventario."
        )
    return item

@router.post(
    "",
    response_model=InventoryResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Registrar nuevo activo TI en inventario",
    description="Crea un nuevo activo en la tabla audited_systems_inventory de PostgreSQL. Requiere JWT válido."
)
@router.post("/", response_model=InventoryResponse, status_code=status.HTTP_201_CREATED, include_in_schema=False)
def create_inventory_item(
    item_in: InventoryCreate,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> AuditedSystemInventory:
    # Resolver audit_id si no fue enviado: asociar a la primera auditoría registrada
    target_audit_id = item_in.audit_id
    if not target_audit_id:
        first_audit = db.scalar(select(Audit.id).order_by(Audit.created_at.desc()).limit(1))
        if not first_audit:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="No existe ningún expediente de auditoría registrado para vincular este activo TI."
            )
        target_audit_id = first_audit

    new_item = AuditedSystemInventory(
        audit_id=target_audit_id,
        system_name=item_in.system_name,
        system_type=item_in.system_type,
        database_engine=item_in.database_engine,
        data_owner=item_in.data_owner or "Subgerencia de Recursos Humanos",
        connection_status=item_in.connection_status or "Conectado",
        criticality_level=item_in.criticality_level or "Medio",
        contains_pii=item_in.contains_pii if item_in.contains_pii is not None else False,
        hosting_location=item_in.hosting_location or "On-Premise",
        sync_frequency=item_in.sync_frequency or "Diario"
    )

    db.add(new_item)
    db.commit()
    db.refresh(new_item)
    return new_item
