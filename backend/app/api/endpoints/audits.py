from typing import List, Optional
from uuid import UUID
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select, or_, func
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.api.deps import get_current_user
from app.models.auth_models import SystemUser
from app.models.audit_models import Audit
from app.models.analysis_models import AuditFinding, AuditFindingLog, PayrollEvidence
from app.models.report_models import AuditGeneratedReport
from app.schemas.audit import AuditResponse, AuditCreate, AuditUpdate

router = APIRouter()


def _sync_audit_progress(db: Session, audit: Audit) -> None:
    """
    Calcula y sincroniza automáticamente el avance (%) y estado del expediente
    según los hitos completados en PostgreSQL:
      - 20%: Expediente creado (Módulo 1)
      - 40%: Evidencias cargadas (Módulo 3)
      - 60%: Hallazgos detectados/confirmados (Módulos 4-6)
      - 80%: Riesgos evaluados o seguimiento iniciado (Módulos 7-9)
      - 90%: Borrador de dictamen generado (Módulo 10)
      - 100%: Dictamen firmado y sellado con SHA-256 (Finalizado)
    """
    if audit.is_frozen or (audit.audit_status or "").upper() == "FINALIZADO":
        calculated_progress = 100
        calculated_status = "FINALIZADO"
    else:
        calculated_progress = 20
        calculated_status = "BORRADOR"

        # Hito 2: Evidencias cargadas SOLO para este expediente
        if hasattr(PayrollEvidence, "audit_id"):
            has_evidences = db.scalar(
                select(func.count(PayrollEvidence.id)).where(PayrollEvidence.audit_id == audit.id)
            ) or 0
        else:
            has_evidences = 0

        if has_evidences > 0:
            calculated_progress = 40
            calculated_status = "EN_PROCESO"

        # Hito 3: Hallazgos generados para este expediente
        findings_count = db.scalar(
            select(func.count(AuditFinding.id)).where(AuditFinding.audit_id == audit.id)
        ) or 0
        if findings_count > 0:
            calculated_progress = 60
            calculated_status = "EN_PROCESO"

            # Hito 4: Al menos un hallazgo con bitácora de evaluación/seguimiento
            logs_count = db.scalar(
                select(func.count(AuditFindingLog.id))
                .join(AuditFinding, AuditFindingLog.finding_id == AuditFinding.id)
                .where(AuditFinding.audit_id == audit.id)
            ) or 0
            if logs_count > 0:
                calculated_progress = 80

        # Hito 5: Borrador de dictamen generado en Módulo 10
        report = db.scalar(
            select(AuditGeneratedReport).where(AuditGeneratedReport.audit_id == audit.id)
        )
        if report:
            if report.is_frozen or report.report_status == "Firmado/Emitido":
                calculated_progress = 100
                calculated_status = "FINALIZADO"
            else:
                calculated_progress = 90
                calculated_status = "EN_PROCESO"

    changed = False
    if audit.audit_status != calculated_status:
        audit.audit_status = calculated_status
        changed = True
    if hasattr(audit, "progress") and getattr(audit, "progress") != calculated_progress:
        setattr(audit, "progress", calculated_progress)
        changed = True

    if changed:
        db.add(audit)
        db.commit()
        db.refresh(audit)


@router.get(
    "",
    response_model=List[AuditResponse],
    summary="Listar expedientes de auditoría",
    description="Consulta la tabla audits en PostgreSQL y retorna la lista completa de expedientes registrados. Requiere autenticación JWT."
)
@router.get("/", response_model=List[AuditResponse], include_in_schema=False)
def get_audits(
    status_filter: Optional[str] = Query(None, alias="status", description="Filtrar por estado (ej. EN_PROCESO, BORRADOR, FINALIZADO)"),
    fiscal_year: Optional[int] = Query(None, description="Filtrar por año fiscal (ej. 2026)"),
    search: Optional[str] = Query(None, description="Búsqueda por código, título o área orgánica"),
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> List[Audit]:
    query = select(Audit).order_by(Audit.created_at.desc())

    if status_filter and status_filter.upper() != "TODOS":
        query = query.where(Audit.audit_status.ilike(f"%{status_filter}%"))

    if fiscal_year:
        query = query.where(Audit.fiscal_year == fiscal_year)

    if search:
        term = f"%{search.strip()}%"
        query = query.where(
            or_(
                Audit.audit_code.ilike(term),
                Audit.title.ilike(term),
                Audit.target_area.ilike(term)
            )
        )

    audits = db.scalars(query).all()
    for a in audits:
        _sync_audit_progress(db, a)
    return audits


@router.get(
    "/{audit_id}",
    response_model=AuditResponse,
    summary="Obtener expediente de auditoría por ID",
    description="Retorna el detalle de un expediente específico por su UUID."
)
def get_audit_by_id(
    audit_id: UUID,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> Audit:
    audit = db.scalar(select(Audit).where(Audit.id == audit_id))
    if not audit:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Expediente de auditoría con ID '{audit_id}' no encontrado."
        )
    _sync_audit_progress(db, audit)
    return audit


@router.post(
    "",
    response_model=AuditResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Crear nuevo expediente de auditoría",
    description="Registra un nuevo expediente en la tabla audits de PostgreSQL. Requiere JWT válido."
)
@router.post("/", response_model=AuditResponse, status_code=status.HTTP_201_CREATED, include_in_schema=False)
def create_audit(
    audit_in: AuditCreate,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> Audit:
    existing = db.scalar(select(Audit).where(Audit.audit_code == audit_in.audit_code))
    if existing:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Ya existe un expediente registrado con el código '{audit_in.audit_code}'."
        )

    new_audit = Audit(
        audit_code=audit_in.audit_code,
        title=audit_in.title,
        entity_name=audit_in.entity_name or "Municipalidad Distrital de Nueva Cajamarca",
        target_area=audit_in.target_area,
        fiscal_year=audit_in.fiscal_year,
        audit_status=audit_in.audit_status or "BORRADOR"
    )

    db.add(new_audit)
    db.commit()
    db.refresh(new_audit)
    return new_audit