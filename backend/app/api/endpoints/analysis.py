import uuid
from typing import List, Optional
from uuid import UUID
import numpy as np
from sklearn.ensemble import IsolationForest
from sklearn.preprocessing import StandardScaler
from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from sqlalchemy import select, func, or_
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.api.deps import get_current_user
from app.models.auth_models import SystemUser
from app.models.analysis_models import PayrollEvidence, AuditDetectedInfraction, AuditRuleCatalog, AuditFinding
from app.models.audit_models import Audit
from app.models.evidence_models import AuditEvidenceFile
from app.schemas.analysis import (
    AnalysisResultItemResponse,
    AnalysisSummaryResponse,
    AuditorDecisionRequest,
    DecisionUpdatePayload,
    ConfirmFindingRequest,
    PaginatedAnalysisResultResponse,
    ExecuteHybridRequest
)

router = APIRouter()

# Almacén en memoria para retrocompatibilidad
AUDITOR_DECISIONS: dict[UUID, str] = {}


def _normalize_priority(severity: Optional[str], score: float) -> str:
    """Normaliza la prioridad a categorías estándar: Crítico, Alto, Medio, Bajo."""
    sev = (severity or "").strip().upper()
    if score >= 85.0 or "CRITIC" in sev or sev == "CRITICAL" or sev == "CRÍTICO":
        return "Crítico"
    elif score >= 70.0 or "HIGH" in sev or sev == "ALTO":
        return "Alto"
    elif score >= 50.0 or "MED" in sev or sev == "MEDIO":
        return "Medio"
    return "Bajo"


@router.get(
    "/results",
    response_model=PaginatedAnalysisResultResponse,
    summary="Obtener resultados del análisis automático mediante IA",
    description=(
        "Consulta la tabla payroll_evidences y realiza un JOIN estricto con "
        "audit_detected_infractions y audit_rules_catalog en PostgreSQL. "
        "Retorna un objeto paginado con total_records y data filtrando por archivo y decisión del auditor."
    )
)
def get_analysis_results(
    response: Response,
    evidence_id: Optional[UUID] = Query(None, description="Filtrar por archivo de evidencia específico. Por defecto el último archivo de evidencia."),
    decision: Optional[str] = Query(None, description="Filtrar por estado de decisión: PENDIENTE, CONFIRMADO, DESCARTADO"),
    page: int = Query(1, ge=1, description="Número de página (1-indexado)"),
    limit: int = Query(10, ge=1, le=100, description="Registros por página"),
    risk_score: Optional[str] = Query(None, description="Filtrar por nivel de riesgo: Todos, Crítico, Alto, Medio"),
    audit_id: Optional[UUID] = Query(None, description="Filtrar por expediente de auditoría"),
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> PaginatedAnalysisResultResponse:
    """
    Retorna la lista de anomalías detectadas en planillas por el motor normativo y ML Isolation Forest.
    Soporta paginación server-side y filtros por decisión del auditor ('PENDIENTE', 'CONFIRMADO', 'DESCARTADO').
    """
    # Consulta principal con JOIN estricto entre las 3 tablas solicitadas
    query = (
        select(
            AuditDetectedInfraction,
            PayrollEvidence,
            AuditRuleCatalog
        )
        .join(PayrollEvidence, AuditDetectedInfraction.payroll_evidence_id == PayrollEvidence.id)
        .join(AuditRuleCatalog, AuditDetectedInfraction.rule_id == AuditRuleCatalog.id)
    )

    target_evidence_id = evidence_id
    if not target_evidence_id:
        # Por defecto, seleccionar el último archivo de evidencia que tenga registros en payroll_evidences
        latest_file = db.scalar(
            select(AuditEvidenceFile)
            .join(PayrollEvidence, PayrollEvidence.evidence_file_id == AuditEvidenceFile.id)
            .order_by(AuditEvidenceFile.created_at.desc())
            .limit(1)
        )
        if latest_file:
            target_evidence_id = latest_file.id

    if target_evidence_id:
        query = query.where(PayrollEvidence.evidence_file_id == target_evidence_id)

    if audit_id:
        query = query.where(AuditDetectedInfraction.audit_id == audit_id)

    # Filtrar por decisión del auditor en PostgreSQL
    if decision and decision.strip().upper() not in ["TODOS", "ALL", ""]:
        d = decision.strip().upper()
        if d in ["PENDIENTE", "PENDIENTES"]:
            query = query.where(PayrollEvidence.auditor_decision == "PENDIENTE")
        elif d in ["CONFIRMADO", "CONFIRMADOS", "CONFIRMAR_HALLAZGO"]:
            query = query.where(PayrollEvidence.auditor_decision == "CONFIRMADO")
        elif d in ["DESCARTADO", "DESCARTADOS", "DESCARTAR_FALSO_POSITIVO", "FALSOS_POSITIVOS", "FALSO_POSITIVO"]:
            query = query.where(PayrollEvidence.auditor_decision == "DESCARTADO")
        else:
            query = query.where(PayrollEvidence.auditor_decision == d)

    rows = db.execute(query).all()

    items: List[AnalysisResultItemResponse] = []
    critical_count = 0
    false_positives_count = 0

    for infraction, payroll, rule in rows:
        raw_score = float(payroll.ml_anomaly_score or 0.0)
        # Normalizar score a porcentaje 0.0 - 100.0%
        normalized_score = raw_score * 100.0 if raw_score <= 1.0 else raw_score
        normalized_score = round(normalized_score, 1)

        priority = _normalize_priority(rule.rule_severity, normalized_score)

        if normalized_score >= 85.0 or priority == "Crítico":
            critical_count += 1

        decision_val = payroll.auditor_decision or "PENDIENTE"
        if decision_val == "DESCARTADO":
            false_positives_count += 1

        item = AnalysisResultItemResponse(
            id=infraction.id,
            payroll_evidence_id=payroll.id,
            rule_id=rule.id,
            audit_id=infraction.audit_id,
            employee_dni=payroll.employee_dni,
            employee_fullname=payroll.employee_fullname,
            job_position=payroll.job_position,
            department_area=payroll.department_area,
            employment_regime=payroll.employment_regime,
            base_salary=float(payroll.base_salary or 0.0),
            overtime_amount=float(payroll.overtime_amount or 0.0),
            total_gross_income=float(payroll.total_gross_income or 0.0),
            ml_anomaly_score=normalized_score,
            is_anomalous_ml=bool(payroll.is_anomalous_ml),
            has_normative_infraction=bool(payroll.has_normative_infraction),
            rule_code=rule.rule_code,
            rule_title=rule.rule_title,
            legal_basis=rule.legal_basis,
            rule_severity=rule.rule_severity or "MEDIUM",
            priority=priority,
            detected_value=infraction.detected_value,
            expected_value=infraction.expected_value,
            explanation=infraction.explanation,
            created_at=infraction.created_at,
            auditor_decision=decision_val
        )
        items.append(item)

    # Ordenar por Score ML descendente (los más críticos primero)
    items.sort(key=lambda x: x.ml_anomaly_score, reverse=True)

    # Filtrar en memoria por Score de Riesgo si se especifica
    if risk_score and risk_score.strip().upper() not in ["TODOS", "ALL", ""]:
        filter_val = risk_score.strip().capitalize()
        items = [i for i in items if i.priority.capitalize() == filter_val]

    total_records = len(items)

    # Aplicar paginación server-side
    start_idx = (page - 1) * limit
    end_idx = start_idx + limit
    paginated_data = items[start_idx:end_idx]

    # --- FIX: Inyectar KPIs GLOBALES reales leyendo la BD completa ---
    kpi_query = select(
        AuditDetectedInfraction.id, 
        AuditRuleCatalog.rule_severity, 
        PayrollEvidence.ml_anomaly_score, 
        PayrollEvidence.auditor_decision
    ).join(PayrollEvidence, AuditDetectedInfraction.payroll_evidence_id == PayrollEvidence.id)\
     .join(AuditRuleCatalog, AuditDetectedInfraction.rule_id == AuditRuleCatalog.id)

    if target_evidence_id:
        kpi_query = kpi_query.where(PayrollEvidence.evidence_file_id == target_evidence_id)
    if audit_id:
        kpi_query = kpi_query.where(AuditDetectedInfraction.audit_id == audit_id)

    kpi_rows = db.execute(kpi_query).all()
    
    global_total = len(kpi_rows)
    global_critical = sum(1 for row in kpi_rows if (row.rule_severity and 'CRÍTICO' in row.rule_severity.upper()) or float(row.ml_anomaly_score or 0) >= 0.85)
    global_fp = sum(1 for row in kpi_rows if row.auditor_decision == 'DESCARTADO')

    response.headers["X-Total-Analyzed"] = str(global_total)
    response.headers["X-Critical-Alerts"] = str(global_critical)
    response.headers["X-False-Positives"] = str(global_fp)
    response.headers["X-Total-Records"] = str(total_records) # Mantiene la paginación de la tabla
    # ------------------------------------------------------------------

    return PaginatedAnalysisResultResponse(
        total_records=total_records,
        data=paginated_data
    )


def _process_confirm_or_discard_finding(
    db: Session,
    payroll: PayrollEvidence,
    final_decision: str,
    risk_probability: Optional[int] = None,
    risk_impact: Optional[int] = None,
    risk_level: Optional[str] = None,
    status_val: Optional[str] = "Activo",
    financial_exposure: Optional[float] = None
) -> dict:
    """
    Aplica la decisión del auditor ('CONFIRMADO' o 'DESCARTADO') a nivel de base de datos.
    Si es 'CONFIRMADO':
    - Asigna valores por defecto para la matriz ISO 31000:
      risk_probability = 3, risk_impact = 3, risk_level = 'Medio', status = 'Activo' (cuadrante de 9, 3x3).
    - Arrastra y calcula la exposición financiera real basada en horas extras, bonificaciones o total bruto.
    - Inserta o actualiza el registro en la tabla audit_findings para su impacto inmediato en los Módulos 7 y 8.
    Si es 'DESCARTADO':
    - Marca el hallazgo como 'Descartado' para excluirlo de riesgos activos y exposición económica.
    """
    payroll.auditor_decision = final_decision
    finding = None

    if final_decision == "CONFIRMADO":
        # 1. Calcular primero la exposición financiera real
        if financial_exposure is not None and float(financial_exposure) > 0:
            exp = float(financial_exposure)
        elif payroll.overtime_amount and float(payroll.overtime_amount) > 0:
            exp = float(payroll.overtime_amount)
        elif payroll.bonuses_amount and float(payroll.bonuses_amount) > 0:
            exp = float(payroll.bonuses_amount)
        elif payroll.total_gross_income and float(payroll.total_gross_income) > 0:
            exp = float(payroll.total_gross_income)
        elif payroll.base_salary and float(payroll.base_salary) > 0:
            exp = float(payroll.base_salary)
        else:
            exp = 1500.00

        # 2. Calcular Impacto (1 a 5) dinámicamente según el monto expuesto (S/)
        if risk_impact is not None and risk_impact >= 1:
            imp = int(risk_impact)
        elif exp >= 20000:
            imp = 5
        elif exp >= 10000:
            imp = 4
        elif exp >= 3000:
            imp = 3
        elif exp >= 1000:
            imp = 2
        else:
            imp = 1

        # 3. Calcular Probabilidad (1 a 5) dinámicamente según el Score ML
        raw_ml = float(payroll.ml_anomaly_score or 0.0)
        score_pct = raw_ml * 100.0 if raw_ml <= 1.0 else raw_ml

        if risk_probability is not None and risk_probability >= 1:
            prob = int(risk_probability)
        elif score_pct >= 85.0:
            prob = 5
        elif score_pct >= 70.0:
            prob = 4
        elif score_pct >= 45.0:
            prob = 3
        elif score_pct >= 25.0:
            prob = 2
        else:
            prob = 1

        # Si coincide anomalía ML + infracción normativa, elevar probabilidad mínima a 4
        if payroll.is_anomalous_ml and payroll.has_normative_infraction and prob < 4:
            prob = 4

        # 4. Calcular Nivel de Riesgo ISO 31000 (Matriz 5x5)
        iso_score = prob * imp
        if risk_level and risk_level.strip() in ["Crítico", "Alto", "Medio", "Bajo"]:
            level = risk_level.strip()
        elif iso_score >= 20:
            level = "Crítico"
        elif iso_score >= 12:
            level = "Alto"
        elif iso_score >= 6:
            level = "Medio"
        else:
            level = "Bajo"

        status_name = (status_val or "Activo").strip()

        # Buscar si ya existe un hallazgo vinculado a este registro de planilla
        finding = db.scalar(select(AuditFinding).where(AuditFinding.payroll_evidence_id == payroll.id))

        # Extraer información de la infracción / regla para fundamentar el hallazgo
        infraction = db.scalar(
            select(AuditDetectedInfraction)
            .where(AuditDetectedInfraction.payroll_evidence_id == payroll.id)
            .order_by(AuditDetectedInfraction.created_at.desc())
        )
        rule_title = infraction.rule.rule_title if (infraction and infraction.rule) else "Desviación Normativa en Planillas"
        rule_basis = infraction.rule.legal_basis if (infraction and infraction.rule) else "Marco Legal del Empleo Público y Directivas Internas"
        detected_val = infraction.detected_value if infraction else "Inconsistencia remunerativa"
        expected_val = infraction.expected_value if infraction else "Acorde a escala salarial y registro biométrico"
        explanation = infraction.explanation if infraction else "Desviación detectada por el motor analítico de IA."

        if finding:
            finding.risk_probability = prob
            finding.risk_impact = imp
            finding.risk_level = level
            finding.status = status_name
            finding.financial_exposure = exp
            if not finding.condition_text:
                finding.condition_text = f"Desviación confirmada por auditoría en la remuneración de {payroll.employee_fullname} (DNI: {payroll.employee_dni}): {explanation}"
            if not finding.criteria_text:
                finding.criteria_text = f"{rule_title} | Base Legal: {rule_basis}"
        else:
            # Obtener audit_id válido
            audit_id = payroll.audit_id
            if not audit_id:
                audit_id = db.scalar(select(Audit.id).order_by(Audit.created_at.desc()))
            if not audit_id:
                audit_id = uuid.uuid4()

            # Generar código único de hallazgo
            count_findings = db.scalar(select(func.count(AuditFinding.id))) or 0
            finding_code = f"HALL-2026-{count_findings + 1:03d}"
            while db.scalar(select(AuditFinding.id).where(AuditFinding.finding_code == finding_code)):
                finding_code = f"HALL-2026-{uuid.uuid4().hex[:6].upper()}"

            finding = AuditFinding(
                id=uuid.uuid4(),
                audit_id=audit_id,
                payroll_evidence_id=payroll.id,
                finding_code=finding_code,
                finding_type="Normativo",
                risk_probability=prob,
                risk_impact=imp,
                risk_level=level,
                condition_text=f"Desviación confirmada por auditoría en la remuneración de {payroll.employee_fullname} (DNI: {payroll.employee_dni}): {explanation}",
                criteria_text=f"{rule_title} | Base Legal: {rule_basis}",
                cause_text=f"Valor detectado '{detected_val}' difiere del valor esperado '{expected_val}'.",
                effect_text=f"Riesgo de contingencia financiera y desvío de fondos públicos estimado en S/ {exp:,.2f}.",
                recommendation_text="Iniciar procedimiento de deslinde de responsabilidades y regularización económica de haberes con la Subgerencia de RRHH.",
                status=status_name,
                assigned_office=payroll.department_area or "Subgerencia de Recursos Humanos",
                financial_exposure=exp,
                response_strategy="Mitigar"
            )
            db.add(finding)

    elif final_decision == "DESCARTADO":
        finding = db.scalar(select(AuditFinding).where(AuditFinding.payroll_evidence_id == payroll.id))
        if finding:
            finding.status = "Descartado"

    db.commit()
    db.refresh(payroll)
    if finding:
        db.refresh(finding)

    # Mantener sincronizado el dict en memoria para retrocompatibilidad
    AUDITOR_DECISIONS[payroll.id] = final_decision

    return {
        "status": "success",
        "evidence_id": str(payroll.id),
        "decision": payroll.auditor_decision,
        "finding_id": str(finding.id) if finding else None,
        "finding_code": finding.finding_code if finding else None,
        "financial_exposure": float(finding.financial_exposure) if (finding and finding.financial_exposure) else 0.0,
        "risk_level": finding.risk_level if finding else None,
        "risk_probability": finding.risk_probability if finding else None,
        "risk_impact": finding.risk_impact if finding else None,
        "finding_status": finding.status if finding else None,
        "message": f"Decisión '{payroll.auditor_decision}' guardada en la base de datos y reflejada en la matriz de riesgos ISO 31000."
    }


@router.put(
    "/results/{evidence_id}/decision",
    summary="Actualizar la decisión del auditor sobre una evidencia",
    description="Actualiza la columna auditor_decision en payroll_evidences e inserta/actualiza en audit_findings con valores ISO 31000."
)
def update_auditor_decision(
    evidence_id: UUID,
    payload: DecisionUpdatePayload,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
):
    """
    Recibe la decisión del auditor ('CONFIRMADO' o 'DESCARTADO') y actualiza
    de forma persistente la columna auditor_decision en PostgreSQL, reflejando el hallazgo
    en la tabla audit_findings para su impacto en Módulo 7 (Riesgos) y Módulo 8 (Dashboard).
    """
    dec = payload.decision.strip().upper()
    if dec not in ["CONFIRMADO", "DESCARTADO", "PENDIENTE", "CONFIRMAR_HALLAZGO", "DESCARTAR_FALSO_POSITIVO"]:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Decisión no válida. Debe ser 'CONFIRMADO' o 'DESCARTADO'."
        )

    # Normalizar al estándar
    if dec in ["CONFIRMAR_HALLAZGO", "CONFIRMADO"]:
        final_decision = "CONFIRMADO"
    elif dec in ["DESCARTAR_FALSO_POSITIVO", "DESCARTADO"]:
        final_decision = "DESCARTADO"
    else:
        final_decision = "PENDIENTE"

    # 1. Buscar directamente por ID de PayrollEvidence
    payroll = db.scalar(select(PayrollEvidence).where(PayrollEvidence.id == evidence_id))
    # 2. Si no se encuentra, verificar si se envió el ID de la infracción
    if not payroll:
        infraction = db.scalar(select(AuditDetectedInfraction).where(AuditDetectedInfraction.id == evidence_id))
        if infraction:
            payroll = db.scalar(select(PayrollEvidence).where(PayrollEvidence.id == infraction.payroll_evidence_id))

    if not payroll:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Evidencia de planilla con ID {evidence_id} no encontrada en PostgreSQL."
        )

    return _process_confirm_or_discard_finding(
        db=db,
        payroll=payroll,
        final_decision=final_decision,
        risk_probability=payload.risk_probability,
        risk_impact=payload.risk_impact,
        risk_level=payload.risk_level,
        status_val=payload.status,
        financial_exposure=payload.financial_exposure
    )


@router.post(
    "/confirm",
    summary="Confirmar hallazgo desde la IA e insertarlo en audit_findings",
    description=(
        "Registra un hallazgo confirmado en la tabla audit_findings asignando valores por defecto "
        "para la matriz ISO 31000 (risk_probability=3, risk_impact=3, risk_level='Medio', status='Activo') "
        "y arrastra la exposición financiera."
    )
)
def confirm_finding(
    payload: ConfirmFindingRequest,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
):
    target_id = payload.evidence_id or payload.payroll_evidence_id or payload.infraction_id
    if not target_id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Debe proporcionar evidence_id, payroll_evidence_id o infraction_id para confirmar el hallazgo."
        )

    payroll = db.scalar(select(PayrollEvidence).where(PayrollEvidence.id == target_id))
    if not payroll:
        infraction = db.scalar(select(AuditDetectedInfraction).where(AuditDetectedInfraction.id == target_id))
        if infraction:
            payroll = db.scalar(select(PayrollEvidence).where(PayrollEvidence.id == infraction.payroll_evidence_id))

    if not payroll:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Evidencia de planilla con ID {target_id} no encontrada en PostgreSQL."
        )

    dec = (payload.decision or "CONFIRMADO").strip().upper()
    final_decision = "CONFIRMADO" if dec in ["CONFIRMADO", "CONFIRMAR_HALLAZGO"] else dec

    return _process_confirm_or_discard_finding(
        db=db,
        payroll=payroll,
        final_decision=final_decision,
        risk_probability=payload.risk_probability,
        risk_impact=payload.risk_impact,
        risk_level=payload.risk_level,
        status_val=payload.status,
        financial_exposure=payload.financial_exposure
    )



@router.get(
    "/summary",
    response_model=AnalysisSummaryResponse,
    summary="Resumen ejecutivo de KPIs y anomalías",
    description="Retorna los KPIs agregados (Registros Analizados, Alertas Críticas >85%, Falsos Positivos) y la lista de resultados."
)
def get_analysis_summary(
    evidence_id: Optional[UUID] = Query(None, description="Filtrar por archivo de evidencia específico. Por defecto el último archivo analizado."),
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> AnalysisSummaryResponse:
    """
    Retorna el resumen ejecutivo consolidado con conteos reales de PostgreSQL.
    """
    target_evidence_id = evidence_id
    if not target_evidence_id:
        latest_file = db.scalar(
            select(AuditEvidenceFile)
            .join(PayrollEvidence, PayrollEvidence.evidence_file_id == AuditEvidenceFile.id)
            .order_by(AuditEvidenceFile.created_at.desc())
            .limit(1)
        )
        if latest_file:
            target_evidence_id = latest_file.id

    query = (
        select(
            AuditDetectedInfraction,
            PayrollEvidence,
            AuditRuleCatalog
        )
        .join(PayrollEvidence, AuditDetectedInfraction.payroll_evidence_id == PayrollEvidence.id)
        .join(AuditRuleCatalog, AuditDetectedInfraction.rule_id == AuditRuleCatalog.id)
    )

    if target_evidence_id:
        query = query.where(PayrollEvidence.evidence_file_id == target_evidence_id)
        # Cambio: Contar AuditDetectedInfraction.id en lugar de PayrollEvidence.id
        total_analyzed = db.scalar(
            select(func.count(AuditDetectedInfraction.id))
            .join(PayrollEvidence, AuditDetectedInfraction.payroll_evidence_id == PayrollEvidence.id)
            .where(PayrollEvidence.evidence_file_id == target_evidence_id)
        ) or 0
    else:
        total_analyzed = db.scalar(select(func.count(AuditDetectedInfraction.id))) or 0

    rows = db.execute(query).all()

    items: List[AnalysisResultItemResponse] = []
    critical_count = 0
    false_positives_count = 0

    for infraction, payroll, rule in rows:
        raw_score = float(payroll.ml_anomaly_score or 0.0)
        normalized_score = raw_score * 100.0 if raw_score <= 1.0 else raw_score
        normalized_score = round(normalized_score, 1)

        priority = _normalize_priority(rule.rule_severity, normalized_score)
        decision = AUDITOR_DECISIONS.get(infraction.id, payroll.auditor_decision or "PENDIENTE")
        
        if decision == "DESCARTAR_FALSO_POSITIVO" or decision == "DESCARTADO":
            false_positives_count += 1
        else:
            # Si NO está descartado, entonces sí evaluamos si es una alerta crítica activa
            if normalized_score >= 85.0 or priority == "Crítico":
                critical_count += 1

        item = AnalysisResultItemResponse(
            id=infraction.id,
            payroll_evidence_id=payroll.id,
            rule_id=rule.id,
            audit_id=infraction.audit_id,
            employee_dni=payroll.employee_dni,
            employee_fullname=payroll.employee_fullname,
            job_position=payroll.job_position,
            department_area=payroll.department_area,
            employment_regime=payroll.employment_regime,
            base_salary=float(payroll.base_salary or 0.0),
            overtime_amount=float(payroll.overtime_amount or 0.0),
            total_gross_income=float(payroll.total_gross_income or 0.0),
            ml_anomaly_score=normalized_score,
            is_anomalous_ml=bool(payroll.is_anomalous_ml),
            has_normative_infraction=bool(payroll.has_normative_infraction),
            rule_code=rule.rule_code,
            rule_title=rule.rule_title,
            legal_basis=rule.legal_basis,
            rule_severity=rule.rule_severity or "MEDIUM",
            priority=priority,
            detected_value=infraction.detected_value,
            expected_value=infraction.expected_value,
            explanation=infraction.explanation,
            created_at=infraction.created_at,
            auditor_decision=decision
        )
        items.append(item)

    items.sort(key=lambda x: x.ml_anomaly_score, reverse=True)

    return AnalysisSummaryResponse(
        total_records_analyzed=total_analyzed,
        critical_alerts_count=critical_count,
        false_positives_count=false_positives_count,
        results=items
    )

@router.get(
    "/{audit_id}/kpis",
    summary="Obtener KPIs globales del expediente",
    description="Retorna el conteo real y no paginado de anomalías, alertas críticas y falsos positivos para el Módulo 4."
)
def get_global_kpis(
    audit_id: str,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
):
    try:
        # Convertir a UUID si es necesario
        audit_uuid = UUID(str(audit_id).strip())
    except Exception:
        raise HTTPException(status_code=400, detail="UUID de auditoría inválido.")

    # 1. Total de Anomalías asociadas a esta auditoría
    total = db.query(func.count(AuditDetectedInfraction.id))\
        .filter(AuditDetectedInfraction.audit_id == audit_uuid)\
        .scalar() or 0

    # 2. Alertas Críticas (asumiendo JOIN con AuditRuleCatalog para la severidad)
    # Como la severidad está en AuditRuleCatalog y el score en PayrollEvidence, hacemos el join
    critical_alerts = db.query(func.count(AuditDetectedInfraction.id))\
        .join(PayrollEvidence, AuditDetectedInfraction.payroll_evidence_id == PayrollEvidence.id)\
        .join(AuditRuleCatalog, AuditDetectedInfraction.rule_id == AuditRuleCatalog.id)\
        .filter(
            AuditDetectedInfraction.audit_id == audit_uuid,
            or_(
                AuditRuleCatalog.rule_severity == "Crítico",
                AuditRuleCatalog.rule_severity == "CRITICAL",
                PayrollEvidence.ml_anomaly_score >= 0.85
            )
        ).scalar() or 0

    # 3. Falsos Positivos
    false_positives = db.query(func.count(AuditDetectedInfraction.id))\
        .join(PayrollEvidence, AuditDetectedInfraction.payroll_evidence_id == PayrollEvidence.id)\
        .filter(
            AuditDetectedInfraction.audit_id == audit_uuid,
            PayrollEvidence.auditor_decision == "DESCARTADO"
        ).scalar() or 0

    return {
        "total_anomalies": total,
        "critical_alerts": critical_alerts,
        "false_positives": false_positives
    }

@router.post(
    "/decision",
    summary="Registrar decisión del auditor sobre una anomalía",
    description="Permite al auditor marcar una anomalía como 'CONFIRMAR_HALLAZGO' o 'DESCARTAR_FALSO_POSITIVO'."
)
def register_auditor_decision(
    payload: AuditorDecisionRequest,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
):
    """
    Registra la decisión humana del auditor en la cadena de custodia del hallazgo y en PostgreSQL.
    """
    valid_decisions = ["CONFIRMAR_HALLAZGO", "DESCARTAR_FALSO_POSITIVO", "PENDIENTE", "CONFIRMADO", "DESCARTADO"]
    if payload.decision not in valid_decisions:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Decisión inválida. Valores permitidos: {valid_decisions}"
        )

    final_decision = "CONFIRMADO" if payload.decision in ["CONFIRMAR_HALLAZGO", "CONFIRMADO"] else (
        "DESCARTADO" if payload.decision in ["DESCARTAR_FALSO_POSITIVO", "DESCARTADO"] else "PENDIENTE"
    )

    payroll = db.scalar(select(PayrollEvidence).where(PayrollEvidence.id == payload.infraction_id))
    if not payroll:
        infraction = db.scalar(select(AuditDetectedInfraction).where(AuditDetectedInfraction.id == payload.infraction_id))
        if infraction:
            payroll = db.scalar(select(PayrollEvidence).where(PayrollEvidence.id == infraction.payroll_evidence_id))

    if payroll:
        return _process_confirm_or_discard_finding(
            db=db,
            payroll=payroll,
            final_decision=final_decision
        )

    AUDITOR_DECISIONS[payload.infraction_id] = payload.decision
    return {
        "status": "success",
        "infraction_id": str(payload.infraction_id),
        "decision": payload.decision,
        "message": "Decisión del auditor registrada correctamente."
    }



@router.post(
    "/execute-hybrid",
    summary="Ejecutar análisis híbrido (Motor Normativo + Isolation Forest)",
    description="Dispara la re-evaluación del motor de reglas e inferencia de Machine Learning exigiendo evidence_id obligatorio en el cuerpo de la petición."
)
def execute_hybrid_analysis(
    payload: Optional[ExecuteHybridRequest] = None,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
):
    """
    Ejecuta el análisis híbrido normativo y de Machine Learning sobre el archivo de evidencia especificado
    en el cuerpo de la petición. Exige evidence_id obligatorio; si falta o llega vacío, retorna HTTP 400 Bad Request.
    """
    if not payload or not payload.evidence_id or str(payload.evidence_id).strip() == "":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Error: Debe proporcionar un 'evidence_id' obligatorio en el cuerpo de la petición."
        )

    try:
        target_evidence_id = UUID(str(payload.evidence_id).strip())
    except (ValueError, TypeError, AttributeError):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Error: El parámetro 'evidence_id' debe ser un UUID válido."
        )

    last_file = db.scalar(select(AuditEvidenceFile).where(AuditEvidenceFile.id == target_evidence_id))
    if not last_file:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Archivo de evidencia con ID {target_evidence_id} no encontrado en la base de datos."
        )

    # Filtrar consulta SQL por el ID del archivo de evidencia obligatorio
    stmt = (
        select(PayrollEvidence)
        .where(PayrollEvidence.evidence_file_id == target_evidence_id)
        .order_by(PayrollEvidence.created_at.asc())
    )
    payroll_records = db.scalars(stmt).all()

    if not payroll_records:
        return {
            "status": "success",
            "message": f"Análisis Híbrido completado: No se encontraron registros en el archivo '{last_file.file_name if last_file else 'N/A'}'.",
            "records_processed": 0,
            "evidence_file_id": str(target_evidence_id) if target_evidence_id else None,
            "file_name": last_file.file_name if last_file else None,
            "engine_version": "v2026.3",
            "model_version": "IsolationForest_v2.1"
        }

    # 1. Scikit-Learn: Isolation Forest
    data_matrix = []
    for r in payroll_records:
        data_matrix.append([
            float(r.base_salary or 0.0),
            float(r.overtime_amount or 0.0),
            float(r.bonuses_amount or 0.0),
            float(r.total_gross_income or 0.0)
        ])

    X = np.array(data_matrix, dtype=float)
    n_samples = len(X)
    if n_samples >= 2:
        scaler = StandardScaler()
        X_scaled = scaler.fit_transform(X)
        contamination = min(0.35, max(1.0 / n_samples, 0.05))
        model = IsolationForest(n_estimators=100, contamination=contamination, random_state=42)
        model.fit(X_scaled)
        preds = model.predict(X_scaled)
        raw_scores = -model.score_samples(X_scaled)

        min_s, max_s = raw_scores.min(), raw_scores.max()
        if max_s > min_s:
            norm_scores = (raw_scores - min_s) / (max_s - min_s)
        else:
            norm_scores = np.full_like(raw_scores, 0.5)

        for i, r in enumerate(payroll_records):
            r.is_anomalous_ml = bool(preds[i] == -1)
            r.ml_anomaly_score = float(np.round(norm_scores[i], 4))
    else:
        for r in payroll_records:
            r.is_anomalous_ml = False
            r.ml_anomaly_score = 0.0

    # 2. Motor de Reglas Normativas
    active_rules = db.scalars(select(AuditRuleCatalog).where(AuditRuleCatalog.is_active == True)).all()
    rules_by_code = {r.rule_code: r for r in active_rules}

    # Eliminar infracciones previas para estos registros específicos (idempotencia)
    rec_ids = [r.id for r in payroll_records]
    if rec_ids:
        db.query(AuditDetectedInfraction).filter(AuditDetectedInfraction.payroll_evidence_id.in_(rec_ids)).delete(synchronize_session=False)

    for r in payroll_records:
        r.has_normative_infraction = False

        # Regla EsSalud (R-HR-002): Aporte inferior al 9% sobre base asegurable (mínimo RMV)
        base_asegurable = max(float(r.total_gross_income or 0.0), float(r.base_salary or 0.0), float(r.reference_rmv or 1025.00))
        aporte_min = round(base_asegurable * 0.09, 2)
        aporte_actual = float(r.essalud_contribution or 0.0)
        if aporte_actual < (aporte_min - 0.50):
            r.has_normative_infraction = True
            rule = rules_by_code.get("R-HR-002") or (active_rules[0] if active_rules else None)
            if rule:
                db.add(AuditDetectedInfraction(
                    audit_id=r.audit_id,
                    payroll_evidence_id=r.id,
                    rule_id=rule.id,
                    detected_value=f"S/ {aporte_actual:,.2f}",
                    expected_value=f"S/ {aporte_min:,.2f}",
                    explanation=f"Aporte declarado a EsSalud (S/ {aporte_actual:,.2f}) inferior al 9% legal obligatorio sobre base asegurable (S/ {base_asegurable:,.2f})"
                ))

        # Regla Horas Extras / Biométrico (R-HR-001 / R-HR-004 / R-HR-005)
        ot_amt = float(r.overtime_amount or 0.0)
        bio_ot = float(r.biometric_overtime_hours or 0.0) if r.biometric_overtime_hours is not None else 0.0
        if ot_amt > 0.0 and bio_ot == 0.0:
            r.has_normative_infraction = True
            rule = rules_by_code.get("R-HR-001") or rules_by_code.get("R-HR-005") or (active_rules[0] if active_rules else None)
            if rule:
                db.add(AuditDetectedInfraction(
                    audit_id=r.audit_id,
                    payroll_evidence_id=r.id,
                    rule_id=rule.id,
                    detected_value=f"S/ {ot_amt:,.2f}",
                    expected_value="S/ 0.00",
                    explanation="Liquidación de sobretiempo sin sustento de marcaciones en el reloj biométrico"
                ))

        # Regla Retención Judicial (R-HR-003): Máximo 60% del total ingresos
        tot_inc = float(r.total_gross_income or 0.0)
        jud_with = float(r.judicial_withholding or 0.0)
        if tot_inc > 0.0 and jud_with > (tot_inc * 0.60):
            r.has_normative_infraction = True
            rule = rules_by_code.get("R-HR-003") or (active_rules[0] if active_rules else None)
            if rule:
                db.add(AuditDetectedInfraction(
                    audit_id=r.audit_id,
                    payroll_evidence_id=r.id,
                    rule_id=rule.id,
                    detected_value=f"S/ {jud_with:,.2f} ({round((jud_with/tot_inc)*100, 1)}%)",
                    expected_value=f"Máximo S/ {round(tot_inc * 0.60, 2):,.2f} (60%)",
                    explanation="Retención judicial excede el tope legal del 60% de los ingresos brutos del trabajador"
                ))

        # Anomalía Crítica Isolation Forest (Score >= 0.70)
        if r.is_anomalous_ml and float(r.ml_anomaly_score or 0.0) >= 0.70:
            rule = rules_by_code.get("R-HR-001") or (active_rules[0] if active_rules else None)
            if rule:
                db.add(AuditDetectedInfraction(
                    audit_id=r.audit_id,
                    payroll_evidence_id=r.id,
                    rule_id=rule.id,
                    detected_value=f"S/ {float(r.total_gross_income or 0.0):,.2f}",
                    expected_value=f"S/ {float(r.base_salary or 0.0):,.2f}",
                    explanation=f"Anomalía crítica extrema detectada por el modelo Isolation Forest (Score: {round(r.ml_anomaly_score*100, 1)}%) en remuneración de {r.employee_fullname}"
                ))

    db.commit()

    file_name = last_file.file_name if last_file else "Evidencia"
    return {
        "status": "success",
        "message": f"Análisis Híbrido ejecutado con éxito: Motor Normativo v2026.3 y Isolation Forest v2.1 procesaron {len(payroll_records)} registros del archivo '{file_name}'.",
        "records_processed": len(payroll_records),
        "evidence_file_id": str(target_evidence_id) if target_evidence_id else None,
        "file_name": file_name,
        "engine_version": "v2026.3",
        "model_version": "IsolationForest_v2.1"
    }
