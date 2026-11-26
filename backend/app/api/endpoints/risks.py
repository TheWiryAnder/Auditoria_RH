import uuid
from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select, func, desc
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.api.deps import get_current_user
from app.models.auth_models import SystemUser
from app.models.analysis_models import AuditFinding, PayrollEvidence
from app.models.audit_models import Audit
from app.schemas.risk import RiskResponse, RiskCreate

router = APIRouter()


def _compute_risk_level(prob: int, impact: int) -> str:
    """Calcula el nivel cualitativo de riesgo bajo norma ISO 31000 según matriz 5x5."""
    score = prob * impact
    if score >= 20:
        return "Crítico"
    elif score >= 12:
        return "Alto"
    elif score >= 6:
        return "Medio"
    return "Bajo"


@router.get(
    "",
    response_model=List[RiskResponse],
    summary="Listar hallazgos de auditoría y evaluación de riesgos ISO 31000",
    description=(
        "Retorna todos los hallazgos registrados en audit_findings con JOIN a la tabla "
        "payroll_evidences para incluir el nombre del empleado, DNI y régimen. Requiere JWT."
    )
)
@router.get("/", response_model=List[RiskResponse], include_in_schema=False)
def get_risks(
    audit_id: Optional[uuid.UUID] = Query(None, description="Filtrar por expediente de auditoría"),
    risk_level: Optional[str] = Query(None, description="Filtrar por nivel de riesgo: Crítico, Alto, Medio, Bajo"),
    strategy: Optional[str] = Query(None, description="Filtrar por estrategia: Mitigar, Evitar, Transferir, Aceptar, Investigar"),
    probability: Optional[int] = Query(None, ge=1, le=5, description="Filtrar por probabilidad exacta (1-5)"),
    impact: Optional[int] = Query(None, ge=1, le=5, description="Filtrar por impacto exacto (1-5)"),
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> List[RiskResponse]:
    """
    Retorna la lista de riesgos/hallazgos enriquecida con información del servidor público auditado.
    """
    stmt = (
        select(
            AuditFinding,
            PayrollEvidence.employee_fullname,
            PayrollEvidence.employee_dni,
            PayrollEvidence.job_position,
            PayrollEvidence.employment_regime
        )
        .outerjoin(PayrollEvidence, AuditFinding.payroll_evidence_id == PayrollEvidence.id)
        .order_by(
            desc(AuditFinding.risk_probability * AuditFinding.risk_impact),
            AuditFinding.created_at.desc()
        )
    )

    if audit_id:
        stmt = stmt.where(AuditFinding.audit_id == audit_id)

    if risk_level and risk_level.upper() not in ["TODOS", "ALL", ""]:
        stmt = stmt.where(AuditFinding.risk_level.ilike(f"%{risk_level.strip()}%"))

    if strategy and strategy.upper() not in ["TODOS", "ALL", ""]:
        stmt = stmt.where(AuditFinding.response_strategy.ilike(f"%{strategy.strip()}%"))

    if probability is not None:
        stmt = stmt.where(AuditFinding.risk_probability == probability)

    if impact is not None:
        stmt = stmt.where(AuditFinding.risk_impact == impact)

    rows = db.execute(stmt).all()

    result: List[RiskResponse] = []
    for finding, fullname, dni, position, regime in rows:
        prob = int(finding.risk_probability or 1)
        imp = int(finding.risk_impact or 1)
        score = prob * imp

        item = RiskResponse(
            id=finding.id,
            audit_id=finding.audit_id,
            payroll_evidence_id=finding.payroll_evidence_id,
            finding_code=finding.finding_code,
            finding_type=finding.finding_type or "Normativo",
            risk_probability=prob,
            risk_impact=imp,
            risk_score=score,
            risk_level=finding.risk_level or _compute_risk_level(prob, imp),
            condition_text=finding.condition_text,
            criteria_text=finding.criteria_text,
            cause_text=finding.cause_text,
            effect_text=finding.effect_text,
            recommendation_text=finding.recommendation_text,
            status=finding.status or "Evaluado",
            assigned_office=finding.assigned_office or "Subgerencia de RRHH",
            financial_exposure=float(finding.financial_exposure or 0.0),
            response_strategy=finding.response_strategy or "Mitigar",
            created_at=finding.created_at,
            employee_fullname=fullname or "Servidor Municipal General",
            employee_dni=dni,
            job_position=position,
            employment_regime=regime
        )
        result.append(item)

    return result


@router.post(
    "",
    response_model=RiskResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Registrar un nuevo riesgo desde la Calculadora Forense",
    description="Crea un hallazgo/riesgo en la tabla audit_findings calculando el score ISO 31000. Requiere JWT."
)
@router.post("/", response_model=RiskResponse, status_code=status.HTTP_201_CREATED, include_in_schema=False)
def create_risk(
    payload: RiskCreate,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> RiskResponse:
    """
    Inserta un nuevo riesgo y hallazgo en PostgreSQL.
    Si no se envía audit_id, se asocia automáticamente a la primera auditoría activa disponible.
    """
    audit_id = payload.audit_id
    if not audit_id:
        active_audit = db.execute(select(Audit.id).order_by(Audit.created_at.desc())).scalars().first()
        if not active_audit:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="No existe ningún expediente de auditoría activo para vincular el hallazgo."
            )
        audit_id = active_audit

    prob = int(payload.risk_probability)
    imp = int(payload.risk_impact)
    computed_level = _compute_risk_level(prob, imp)

    # Autogenerar código de hallazgo si viene genérico o vacío
    code = payload.finding_code.strip()
    if not code or code.upper() in ["AUTO", "NUEVO"]:
        count_existing = db.execute(select(func.count(AuditFinding.id))).scalar() or 0
        code = f"HALL-2026-{(count_existing + 1):03d}"

    new_finding = AuditFinding(
        id=uuid.uuid4(),
        audit_id=audit_id,
        payroll_evidence_id=payload.payroll_evidence_id,
        finding_code=code,
        finding_type=payload.finding_type or "Normativo",
        risk_probability=prob,
        risk_impact=imp,
        risk_level=payload.risk_level if payload.risk_level in ["Crítico", "Alto", "Medio", "Bajo"] else computed_level,
        condition_text=payload.condition_text,
        criteria_text=payload.criteria_text,
        cause_text=payload.cause_text,
        effect_text=payload.effect_text,
        recommendation_text=payload.recommendation_text,
        status=payload.status or "Evaluado",
        assigned_office=payload.assigned_office or "Subgerencia de RRHH",
        financial_exposure=payload.financial_exposure or 0.0,
        response_strategy=payload.response_strategy or "Mitigar"
    )

    db.add(new_finding)
    db.commit()
    db.refresh(new_finding)

    # Recuperar datos del empleado si fue vinculado
    fullname = None
    dni = None
    position = None
    regime = None
    if new_finding.payroll_evidence_id:
        emp = db.execute(
            select(PayrollEvidence).where(PayrollEvidence.id == new_finding.payroll_evidence_id)
        ).scalar_one_or_none()
        if emp:
            fullname = emp.employee_fullname
            dni = emp.employee_dni
            position = emp.job_position
            regime = emp.employment_regime

    return RiskResponse(
        id=new_finding.id,
        audit_id=new_finding.audit_id,
        payroll_evidence_id=new_finding.payroll_evidence_id,
        finding_code=new_finding.finding_code,
        finding_type=new_finding.finding_type,
        risk_probability=prob,
        risk_impact=imp,
        risk_score=prob * imp,
        risk_level=new_finding.risk_level,
        condition_text=new_finding.condition_text,
        criteria_text=new_finding.criteria_text,
        cause_text=new_finding.cause_text,
        effect_text=new_finding.effect_text,
        recommendation_text=new_finding.recommendation_text,
        status=new_finding.status,
        assigned_office=new_finding.assigned_office,
        financial_exposure=float(new_finding.financial_exposure or 0.0),
        response_strategy=new_finding.response_strategy,
        created_at=new_finding.created_at,
        employee_fullname=fullname or "Servidor Municipal General",
        employee_dni=dni,
        job_position=position,
        employment_regime=regime
    )
