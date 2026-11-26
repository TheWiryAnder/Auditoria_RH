import uuid
from datetime import datetime, timezone, date, timedelta
from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select, desc
from sqlalchemy.orm import Session
from pydantic import BaseModel

from app.core.database import get_db
from app.api.deps import get_current_user
from app.models.auth_models import SystemUser
from app.models.analysis_models import AuditFinding, AuditFindingLog, PayrollEvidence
from app.schemas.finding import FindingResponse, FindingPatchRequest, FindingLogResponse

router = APIRouter()


def _format_finding_response(finding: AuditFinding, evidence: Optional[PayrollEvidence] = None) -> FindingResponse:
    """Convierte una entidad AuditFinding a su esquema de respuesta con plazos y logs."""
    prob = int(finding.risk_probability or 1)
    imp = int(finding.risk_impact or 1)
    
    # Calcular días restantes y estado de vencimiento
    days_remaining: Optional[int] = None
    is_overdue = False
    
    if finding.deadline_date:
        today = datetime.now(timezone.utc).date()
        # Normalizar fecha límite a date
        deadline = finding.deadline_date.date() if isinstance(finding.deadline_date, datetime) else finding.deadline_date
        days_remaining = (deadline - today).days
        if finding.status in ["En Proceso", "Abierto", "Evaluado"] and days_remaining < 0:
            is_overdue = True

    # Formatear lista de logs asociados
    log_responses: List[FindingLogResponse] = []
    if finding.logs:
        for log in finding.logs:
            log_responses.append(
                FindingLogResponse(
                    id=log.id,
                    finding_id=log.finding_id,
                    author=log.author_name,
                    author_name=log.author_name,
                    action=log.action_type,
                    action_type=log.action_type,
                    comment=log.comment_text,
                    comment_text=log.comment_text,
                    created_at=log.created_at,
                )
            )

    emp_name = evidence.employee_fullname if evidence else "Servidor Municipal General"
    emp_dni = evidence.employee_dni if evidence else None
    dept = evidence.department_area if evidence else (finding.assigned_office or "Auditoría General")
    pos = evidence.job_position if evidence else None

    return FindingResponse(
        id=finding.id,
        audit_id=finding.audit_id,
        payroll_evidence_id=finding.payroll_evidence_id,
        finding_code=finding.finding_code,
        finding_type=finding.finding_type or "Normativo",
        risk_probability=prob,
        risk_impact=imp,
        risk_level=finding.risk_level or "Medio",
        condition_text=finding.condition_text,
        criteria_text=finding.criteria_text,
        cause_text=finding.cause_text,
        effect_text=finding.effect_text,
        recommendation_text=finding.recommendation_text,
        status=finding.status or "Abierto",
        assigned_office=finding.assigned_office or "Subgerencia de RRHH",
        created_at=finding.created_at,
        financial_exposure=float(finding.financial_exposure or 0.0),
        response_strategy=finding.response_strategy or "Mitigar",
        notification_date=finding.notification_date,
        deadline_date=finding.deadline_date,
        remediation_pdf_hash=finding.remediation_pdf_hash,
        employee_name=emp_name,
        employee_dni=emp_dni,
        department_area=dept,
        job_position=pos,
        days_remaining=days_remaining,
        is_overdue=is_overdue,
        logs=log_responses,
    )


@router.get(
    "",
    response_model=List[FindingResponse],
    summary="Listar todos los hallazgos y su respectiva lista de comentarios (logs)",
    description="Retorna el catálogo completo de hallazgos con plazos de vencimiento y bitácora de logs inmutables."
)
@router.get("/", response_model=List[FindingResponse], include_in_schema=False)
def get_findings(
    status_filter: Optional[str] = Query(None, description="Filtrar por estado: Abierto, En Proceso, Cerrado"),
    audit_id: Optional[uuid.UUID] = Query(None, description="Filtrar hallazgos por expediente de auditoría"),
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user),
):
    stmt = (
        select(AuditFinding, PayrollEvidence)
        .outerjoin(PayrollEvidence, AuditFinding.payroll_evidence_id == PayrollEvidence.id)
        .order_by(AuditFinding.created_at.desc())
    )
    if audit_id:
        stmt = stmt.where(AuditFinding.audit_id == audit_id)

    if status_filter and status_filter.upper() not in ["TODOS", "ALL", ""]:
        stmt = stmt.where(AuditFinding.status.ilike(f"%{status_filter.strip()}%"))

    rows = db.execute(stmt).all()

    result: List[FindingResponse] = []
    for finding, evidence in rows:
        result.append(_format_finding_response(finding, evidence))

    return result


@router.get(
    "/{finding_id}",
    response_model=FindingResponse,
    summary="Obtener un hallazgo específico con su historial",
)
def get_finding_by_id(
    finding_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user),
):
    stmt = (
        select(AuditFinding, PayrollEvidence)
        .outerjoin(PayrollEvidence, AuditFinding.payroll_evidence_id == PayrollEvidence.id)
        .where(AuditFinding.id == finding_id)
    )
    row = db.execute(stmt).first()
    if not row:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Hallazgo con ID '{finding_id}' no encontrado."
        )

    finding, evidence = row
    return _format_finding_response(finding, evidence)


@router.patch(
    "/{finding_id}",
    response_model=FindingResponse,
    summary="Actualizar estado del hallazgo con control estricto de evidencia digital y auditoría",
    description=(
        "Actualiza el estado del hallazgo. Validación obligatoria: Si el request intenta poner status "
        "'Cerrado', el backend debe rechazarlo con 400 Bad Request si el campo remediation_pdf_hash no se envía "
        "adjunto en el JSON. Además, inserta un nuevo registro en audit_finding_logs con la acción realizada."
    )
)
def patch_finding(
    finding_id: uuid.UUID,
    payload: FindingPatchRequest,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user),
):
    # 1. Buscar hallazgo existente
    stmt = select(AuditFinding).where(AuditFinding.id == finding_id)
    finding = db.execute(stmt).scalar_one_or_none()
    if not finding:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Hallazgo con ID '{finding_id}' no encontrado."
        )

    # 2. VALIDACIÓN OBLIGATORIA DE CIERRE CON SUSTENTO PDF
    new_status = payload.status.strip() if payload.status else None
    if new_status and new_status.lower() in ["cerrado", "solucionado", "subsanado"]:
        # Debe enviar remediation_pdf_hash válido
        if not payload.remediation_pdf_hash or not payload.remediation_pdf_hash.strip():
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=(
                    "Validación obligatoria rechazada: Para cambiar el estado a 'Cerrado' es obligatorio "
                    "adjuntar el hash criptográfico SHA-256 de la resolución o sustento en PDF (remediation_pdf_hash)."
                )
            )

    # 3. Determinar autor de la acción
    author_name = (
        payload.author
        or getattr(current_user, "full_name", None)
        or getattr(current_user, "username", None)
        or "Auditor Líder"
    )

    # 4. Determinar acción y comentario para el log inmutable
    if new_status and new_status.lower() in ["cerrado", "solucionado", "subsanado"]:
        action_type = payload.action or "Cierre de Hallazgo"
        pdf_hash = payload.remediation_pdf_hash.strip() if payload.remediation_pdf_hash else ""
        short_hash = f"{pdf_hash[:16]}..." if len(pdf_hash) > 16 else pdf_hash
        comment_text = (
            payload.comment
            or f"Cierre formal del hallazgo por auditoría. Se anexó sustento/resolución digital (SHA-256: {short_hash})."
        )
    elif new_status:
        action_type = payload.action or f"Cambio de Estado a '{new_status}'"
        comment_text = payload.comment or f"Estado del hallazgo actualizado de '{finding.status}' a '{new_status}'."
    else:
        action_type = payload.action or "Actualización de Expediente"
        comment_text = payload.comment or "Parámetros de seguimiento modificados en el hallazgo."

    # 5. Insertar nuevo registro en audit_finding_logs
    log_entry = AuditFindingLog(
        finding_id=finding.id,
        author_name=author_name,
        action_type=action_type,
        comment_text=comment_text,
    )
    db.add(log_entry)

    # 6. Actualizar campos del hallazgo
    if new_status:
        finding.status = new_status
    if payload.remediation_pdf_hash:
        finding.remediation_pdf_hash = payload.remediation_pdf_hash.strip()
    if payload.assigned_office:
        finding.assigned_office = payload.assigned_office
    if payload.response_strategy:
        finding.response_strategy = payload.response_strategy
    if payload.deadline_date:
        finding.deadline_date = payload.deadline_date
    if payload.notification_date:
        finding.notification_date = payload.notification_date

    # Control de plazos legales (reloj de cuenta regresiva para el Módulo 9):
    # Si el Nuevo Estado es "En Proceso" (o "Abierto") y la fecha de notificación está vacía/nula:
    if new_status and new_status.strip().lower() in ["en proceso", "en_proceso", "abierto"]:
        if not finding.notification_date:
            now_dt = datetime.now(timezone.utc)
            finding.notification_date = now_dt
            # Suma plazo legal de 15 días improrrogable
            if not finding.deadline_date:
                finding.deadline_date = now_dt + timedelta(days=15)
        elif not finding.deadline_date:
            finding.deadline_date = finding.notification_date + timedelta(days=15)

    db.commit()
    db.refresh(finding)

    # 7. Obtener evidencia para respuesta enriquecida
    evidence = None
    if finding.payroll_evidence_id:
        evidence = db.execute(
            select(PayrollEvidence).where(PayrollEvidence.id == finding.payroll_evidence_id)
        ).scalar_one_or_none()

    return _format_finding_response(finding, evidence)

    # 1. Creamos el esquema específico para la calculadora ISO 31000
class RiskEvaluationUpdate(BaseModel):
    risk_probability: int
    risk_impact: int
    risk_level: str

# 2. Creamos el nuevo endpoint para procesar el Heatmap
@router.patch("/{finding_id}/risk", summary="Actualizar Evaluación Cuantitativa de Riesgo ISO 31000")
def update_risk_evaluation(
    finding_id: uuid.UUID,
    payload: RiskEvaluationUpdate,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user),
):
    # Buscar el hallazgo en la base de datos
    stmt = select(AuditFinding).where(AuditFinding.id == finding_id)
    finding = db.execute(stmt).scalar_one_or_none()
    
    if not finding:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Hallazgo con ID {finding_id} no encontrado."
        )

    # Actualizar los valores matemáticos de ISO 31000
    finding.risk_probability = payload.risk_probability
    finding.risk_impact = payload.risk_impact
    finding.risk_level = payload.risk_level

    # Determinar autor
    author_name = getattr(current_user, "full_name", None) or getattr(current_user, "username", None) or "Auditor Líder"

    # Registrar en la bitácora (Log Inmutable)
    log_entry = AuditFindingLog(
        finding_id=finding.id,
        author_name=author_name,
        action_type="Evaluación Cuantitativa ISO 31000",
        comment_text=f"Score actualizado a: Probabilidad({payload.risk_probability}) x Impacto({payload.risk_impact}) = Nivel {payload.risk_level}.",
    )
    db.add(log_entry)

    db.commit()
    db.refresh(finding)

    # Devolvemos el formato esperado por el frontend
    evidence = None
    if finding.payroll_evidence_id:
        evidence = db.execute(
            select(PayrollEvidence).where(PayrollEvidence.id == finding.payroll_evidence_id)
        ).scalar_one_or_none()

    return _format_finding_response(finding, evidence)
