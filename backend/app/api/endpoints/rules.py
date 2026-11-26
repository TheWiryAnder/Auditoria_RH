import uuid
from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException, Query, status, Response
from sqlalchemy import select, or_
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.api.deps import get_current_user
from app.models.auth_models import SystemUser
from app.models.analysis_models import AuditRuleCatalog
from app.schemas.rules import RuleResponse, RuleCreate, RuleUpdate

router = APIRouter()


def _build_formula(target: Optional[str], operator: Optional[str], limit: Optional[str]) -> str:
    """Construye la fórmula ejecutable concatenada: IF [variable] operador limite -> ALERT"""
    if not target and not operator and not limit:
        return "IF [eval_expression] == TRUE -> ALERT"
    var_str = f"[{target}]" if target else "[variable]"
    op_str = operator or ">"
    lim_str = limit or "0"
    return f"IF {var_str} {op_str} {lim_str} -> ALERT"


@router.get(
    "/kpis",
    summary="Obtener KPIs consolidados del catálogo de reglas",
    description="Retorna indicadores del motor de reglas: total, activas y críticas activas (rule_severity == 'Crítico' y is_active == True)."
)
def get_rules_kpis(
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
):
    """
    Calcula los KPIs del motor de reglas garantizando que las reglas críticas
    solo se contabilicen si están activas (rule_severity == 'Crítico' e is_active == True).
    """
    all_rules = db.scalars(select(AuditRuleCatalog)).all()
    total_rules = len(all_rules)
    total_active = sum(1 for r in all_rules if r.is_active)
    total_critical = sum(
        1 for r in all_rules
        if (r.rule_severity == "Crítico" or (r.rule_severity and "CRIT" in r.rule_severity.upper())) and r.is_active
    )
    return {
        "total_rules": total_rules,
        "total_active": total_active,
        "total_critical": total_critical
    }


@router.get(
    "",
    response_model=List[RuleResponse],
    summary="Listar catálogo completo de reglas de auditoría",
    description="Consulta la tabla audit_rules_catalog en PostgreSQL y retorna la lista completa ordenada por rule_code. Requiere token JWT."
)
@router.get("/", response_model=List[RuleResponse], include_in_schema=False)
def get_rules(
    response: Response,
    rule_type: Optional[str] = Query(None, description="Filtrar por tipo: Automatizada, Manual"),
    severity: Optional[str] = Query(None, description="Filtrar por severidad: Crítico, Alto, Medio, Bajo"),
    search: Optional[str] = Query(None, description="Búsqueda por código o título"),
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> List[RuleResponse]:
    """
    Retorna el catálogo normativo de reglas parametrizables ordenadas ascendentemente por rule_code.
    """
    query = select(AuditRuleCatalog).order_by(AuditRuleCatalog.rule_code.asc())

    if rule_type and rule_type.upper() not in ["TODOS", "ALL", ""]:
        query = query.where(AuditRuleCatalog.rule_type.ilike(f"%{rule_type.strip()}%"))

    if severity and severity.upper() not in ["TODOS", "ALL", ""]:
        query = query.where(AuditRuleCatalog.rule_severity.ilike(f"%{severity.strip()}%"))

    if search and search.strip():
        term = f"%{search.strip()}%"
        query = query.where(
            or_(
                AuditRuleCatalog.rule_code.ilike(term),
                AuditRuleCatalog.rule_title.ilike(term),
                AuditRuleCatalog.legal_basis.ilike(term)
            )
        )

    rules = db.scalars(query).all()

    result: List[RuleResponse] = []
    for r in rules:
        formula = _build_formula(r.target_variable, r.logical_operator, r.limit_value)
        result.append(
            RuleResponse(
                id=r.id,
                rule_code=r.rule_code,
                rule_title=r.rule_title,
                legal_basis=r.legal_basis,
                rule_severity=r.rule_severity or "Medio",
                is_active=bool(r.is_active),
                rule_type=r.rule_type or "Automatizada",
                target_variable=r.target_variable,
                logical_operator=r.logical_operator,
                limit_value=r.limit_value,
                rule_version=r.rule_version or "v1.0",
                valid_from=r.valid_from,
                valid_to=r.valid_to,
                executable_formula=formula
            )
        )
    # Inyectar cabeceras HTTP de telemetría de KPIs (solo críticas activas)
    critical_active = sum(
        1 for r in rules
        if (r.rule_severity == "Crítico" or (r.rule_severity and "CRIT" in r.rule_severity.upper())) and r.is_active
    )
    response.headers["X-Total-Rules"] = str(len(rules))
    response.headers["X-Active-Rules"] = str(sum(1 for r in rules if r.is_active))
    response.headers["X-Critical-Rules"] = str(critical_active)

    return result


@router.post(
    "",
    response_model=RuleResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Crear nueva regla parametrizada (Low-Code)",
    description="Registra una nueva regla en audit_rules_catalog en PostgreSQL desde el formulario visual."
)
@router.post("/", response_model=RuleResponse, status_code=status.HTTP_201_CREATED, include_in_schema=False)
def create_rule(
    payload: RuleCreate,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> RuleResponse:
    """
    Inserta una nueva regla parametrizable en PostgreSQL.
    """
    # Validar código único
    existing = db.scalar(
        select(AuditRuleCatalog).where(AuditRuleCatalog.rule_code == payload.rule_code.strip())
    )
    if existing:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Ya existe una regla registrada con el código '{payload.rule_code}'."
        )

    new_rule = AuditRuleCatalog(
        id=uuid.uuid4(),
        rule_code=payload.rule_code.strip().upper(),
        rule_title=payload.rule_title.strip(),
        legal_basis=payload.legal_basis.strip(),
        rule_severity=payload.rule_severity or "Medio",
        is_active=payload.is_active if payload.is_active is not None else True,
        rule_type=payload.rule_type or "Automatizada",
        target_variable=payload.target_variable,
        logical_operator=payload.logical_operator,
        limit_value=payload.limit_value,
        rule_version=payload.rule_version or "v1.0",
        valid_from=payload.valid_from,
        valid_to=payload.valid_to
    )

    db.add(new_rule)
    db.commit()
    db.refresh(new_rule)

    formula = _build_formula(new_rule.target_variable, new_rule.logical_operator, new_rule.limit_value)

    return RuleResponse(
        id=new_rule.id,
        rule_code=new_rule.rule_code,
        rule_title=new_rule.rule_title,
        legal_basis=new_rule.legal_basis,
        rule_severity=new_rule.rule_severity or "Medio",
        is_active=bool(new_rule.is_active),
        rule_type=new_rule.rule_type or "Automatizada",
        target_variable=new_rule.target_variable,
        logical_operator=new_rule.logical_operator,
        limit_value=new_rule.limit_value,
        rule_version=new_rule.rule_version or "v1.0",
        valid_from=new_rule.valid_from,
        valid_to=new_rule.valid_to,
        executable_formula=formula
    )


@router.patch(
    "/{rule_id}/toggle-status",
    response_model=RuleResponse,
    summary="Alternar estado activo/inactivo de una regla"
)
def toggle_rule_status(
    rule_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> RuleResponse:
    """
    Alterna el estado is_active de la regla especificada.
    """
    rule = db.scalar(select(AuditRuleCatalog).where(AuditRuleCatalog.id == rule_id))
    if not rule:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Regla con id '{rule_id}' no encontrada."
        )

    rule.is_active = not bool(rule.is_active)
    db.commit()
    db.refresh(rule)

    formula = _build_formula(rule.target_variable, rule.logical_operator, rule.limit_value)

    return RuleResponse(
        id=rule.id,
        rule_code=rule.rule_code,
        rule_title=rule.rule_title,
        legal_basis=rule.legal_basis,
        rule_severity=rule.rule_severity or "Medio",
        is_active=bool(rule.is_active),
        rule_type=rule.rule_type or "Automatizada",
        target_variable=rule.target_variable,
        logical_operator=rule.logical_operator,
        limit_value=rule.limit_value,
        rule_version=rule.rule_version or "v1.0",
        valid_from=rule.valid_from,
        valid_to=rule.valid_to,
        executable_formula=formula
    )
