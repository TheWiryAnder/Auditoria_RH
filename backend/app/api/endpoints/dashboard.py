from typing import List, Optional
from fastapi import APIRouter, Depends, Query, status
from sqlalchemy import select, or_, desc
from sqlalchemy.orm import Session

from uuid import UUID
from app.core.database import get_db
from app.api.deps import get_current_user
from app.models.auth_models import SystemUser
from app.models.analysis_models import AuditFinding, PayrollEvidence
from app.schemas.dashboard import (
    ExecutiveDashboardResponse,
    DashboardKpis,
    TrendPeriodData,
    RiskDistributionItem,
    FindingTypeItem,
    TopRiskItem
)

router = APIRouter()


@router.get(
    "/executive",
    response_model=ExecutiveDashboardResponse,
    summary="Dashboard Ejecutivo de Riesgos y Control Interno (BI)",
    description=(
        "Endpoint consolidado para el Panel de Mando Gerencial (Módulo 8). "
        "Realiza un JOIN entre audit_findings y payroll_evidences para filtrar por área departamental "
        "y año fiscal, calculando KPIs ejecutivos, tendencias temporales, distribución de riesgos y top 5."
    )
)
def get_executive_dashboard(
    audit_id: Optional[UUID] = Query(None, description="Filtrar por expediente de auditoría"),
    area: Optional[str] = Query("Todas", description="Filtro de área: Todas, Recursos Humanos, Gerencia de Obras, Seguridad Ciudadana"),
    year: Optional[int] = Query(2026, description="Año fiscal: 2025, 2026"),
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> ExecutiveDashboardResponse:
    """
    Calcula y genera la analítica ejecutiva gerencial en tiempo real desde PostgreSQL.
    """
    # Construcción de la consulta con LEFT OUTER JOIN para no omitir hallazgos sin evidencia individual
    stmt = (
        select(AuditFinding, PayrollEvidence)
        .outerjoin(PayrollEvidence, AuditFinding.payroll_evidence_id == PayrollEvidence.id)
    )

    if audit_id:
        stmt = stmt.where(AuditFinding.audit_id == audit_id)

    # Filtro por Año Fiscal
    if year is not None:
        stmt = stmt.where(
            or_(
                PayrollEvidence.period_year == year,
                PayrollEvidence.period_year.is_(None)
            )
        )

    # Filtro por Área Departamental
    if area and area.strip().lower() not in ["todas", "all", ""]:
        area_clean = area.strip().lower()
        if "recursos humanos" in area_clean or "rrhh" in area_clean:
            stmt = stmt.where(
                or_(
                    PayrollEvidence.department_area.ilike("%recursos humanos%"),
                    PayrollEvidence.department_area.ilike("%rrhh%"),
                    PayrollEvidence.department_area.ilike("%oficina de gestion de recursos humanos%"),
                    AuditFinding.assigned_office.ilike("%recursos humanos%"),
                    AuditFinding.assigned_office.ilike("%rrhh%")
                )
            )
        elif "obras" in area_clean:
            stmt = stmt.where(
                or_(
                    PayrollEvidence.department_area.ilike("%obras%"),
                    PayrollEvidence.department_area.ilike("%desarrollo territorial e infraestructura%"),
                    AuditFinding.assigned_office.ilike("%obras%")
                )
            )
        elif "seguridad" in area_clean:
            stmt = stmt.where(
                or_(
                    PayrollEvidence.department_area.ilike("%seguridad ciudadana%"),
                    PayrollEvidence.department_area.ilike("%fiscalizacion%"),
                    AuditFinding.assigned_office.ilike("%seguridad ciudadana%")
                )
            )
        else:
            stmt = stmt.where(
                or_(
                    PayrollEvidence.department_area.ilike(f"%{area.strip()}%"),
                    AuditFinding.assigned_office.ilike(f"%{area.strip()}%")
                )
            )

    # Ejecución de la consulta
    rows = db.execute(stmt).all()

    total_findings_count = len(rows)

    # 1. Cálculo de KPIs
    # total_exposure: Suma de financial_exposure donde status != 'Solucionado'
    # active_findings: Conteo de hallazgos activos (status != 'Solucionado')
    # mitigation_rate: % de hallazgos con status 'Solucionado' o 'En Proceso' vs total
    total_active_exposure = 0.0
    active_findings_count = 0
    mitigated_count = 0

    # Agrupadores para gráficos
    quarters = {
        "Q1": {"exposure": 0.0, "solved": 0},
        "Q2": {"exposure": 0.0, "solved": 0},
        "Q3": {"exposure": 0.0, "solved": 0},
        "Q4": {"exposure": 0.0, "solved": 0},
    }

    severity_counts = {
        "Crítico": 0,
        "Alto": 0,
        "Medio": 0,
        "Bajo": 0
    }

    ia_count = 0
    leyes_count = 0

    active_items: List[tuple[AuditFinding, PayrollEvidence]] = []

    for finding, evidence in rows:
        exp = float(finding.financial_exposure or 0.0)
        status_val = (finding.status or "Evaluado").strip()
        is_solved = status_val.lower() in ["solucionado", "subsanado", "descartado", "cerrado"]
        is_mitigated = is_solved or status_val.lower() in ["en proceso", "en tratamiento", "mitigado"]

        if not is_solved:
            total_active_exposure += exp
            active_findings_count += 1
            active_items.append((finding, evidence))

        if is_mitigated:
            mitigated_count += 1

        # Cuarto del año (Trimestre)
        month = evidence.period_month if evidence else None
        if not month or month < 1 or month > 12:
            if finding.created_at:
                month = finding.created_at.month
            else:
                month = 1

        if month <= 3:
            q_key = "Q1"
        elif month <= 6:
            q_key = "Q2"
        elif month <= 9:
            q_key = "Q3"
        else:
            q_key = "Q4"

        quarters[q_key]["exposure"] += exp
        if is_solved:
            quarters[q_key]["solved"] += 1

        # Severidad / Nivel de Riesgo
        risk_lvl = (finding.risk_level or "Medio").strip().capitalize()
        if "crítico" in risk_lvl.lower() or "critico" in risk_lvl.lower():
            severity_counts["Crítico"] += 1
        elif "alto" in risk_lvl.lower():
            severity_counts["Alto"] += 1
        elif "medio" in risk_lvl.lower():
            severity_counts["Medio"] += 1
        else:
            severity_counts["Bajo"] += 1

        # Origen: IA vs Leyes
        ftype = (finding.finding_type or "").lower()
        if any(term in ftype for term in ["ml", "ia", "estadístico", "estadistico", "anomalía", "anomalia"]):
            ia_count += 1
        else:
            leyes_count += 1

    # Tasa de mitigación / subsanación
    mitigation_rate = 0.0
    if total_findings_count > 0:
        mitigation_rate = round((mitigated_count / total_findings_count) * 100.0, 1)

    kpis = DashboardKpis(
        total_exposure=round(total_active_exposure, 2),
        active_findings=active_findings_count,
        mitigation_rate=mitigation_rate
    )

    # 2. Datos de Tendencia Temporal (Q1 a Q4)
    trend_data = [
        TrendPeriodData(
            period=q,
            financial_exposure=round(data["exposure"], 2),
            solved_count=data["solved"]
        )
        for q, data in quarters.items()
    ]

    # 3. Distribución de Riesgos (Gráfico de Dona)
    risk_distribution = []
    for lvl in ["Crítico", "Alto", "Medio", "Bajo"]:
        cnt = severity_counts[lvl]
        pct = round((cnt / total_findings_count * 100.0), 1) if total_findings_count > 0 else 0.0
        risk_distribution.append(
            RiskDistributionItem(
                level=lvl,
                count=cnt,
                percentage=pct
            )
        )

    # 4. Origen de Hallazgos (Gráfico de Barras)
    finding_types = [
        FindingTypeItem(type="IA", count=ia_count),
        FindingTypeItem(type="Leyes", count=leyes_count)
    ]

    # 5. Top 5 Riesgos Activos con mayor exposición financiera
    # Ordenar active_items de mayor a menor financial_exposure
    active_items.sort(key=lambda item: float(item[0].financial_exposure or 0.0), reverse=True)
    top_5_tuples = active_items[:5]

    top_5_risks = [
        TopRiskItem(
            id=f.id,
            finding_code=f.finding_code,
            finding_type=f.finding_type or "Normativo",
            employee_name=(e.employee_fullname if e else (f.assigned_office or "Servidor Municipal General")),
            department_area=(e.department_area if e else (f.assigned_office or "Subgerencia de RRHH")),
            detail=f.condition_text or "Desviación financiera en cálculo de haberes",
            financial_exposure=round(float(f.financial_exposure or 0.0), 2),
            risk_level=f.risk_level or "Alto",
            status=f.status or "Evaluado"
        )
        for f, e in top_5_tuples
    ]

    return ExecutiveDashboardResponse(
        kpis=kpis,
        trend_data=trend_data,
        risk_distribution=risk_distribution,
        finding_types=finding_types,
        top_5_risks=top_5_risks
    )
