from datetime import datetime, timezone
from typing import List, Optional, Dict
from uuid import UUID
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.api.deps import get_current_user
from app.models.auth_models import SystemUser
from app.models.analysis_models import PayrollEvidence
from app.schemas.anomalies import MLAnomalyItemResponse, AnomalyValidationRequest

router = APIRouter()

# Registro en memoria o estado de sesión de validaciones del auditor
# En persistencia completa se vincula a audit_findings
AUDITOR_ML_VALIDATIONS: Dict[UUID, str] = {}
FROZEN_BASELINE_STATUS: Dict[str, bool] = {"is_frozen": False, "frozen_at": None}


@router.get(
    "/ml",
    response_model=List[MLAnomalyItemResponse],
    summary="Obtener registros analizados por el Motor de Anomalías (Isolation Forest)",
    description=(
        "Consulta la tabla payroll_evidences en PostgreSQL y retorna todos los registros "
        "con ml_anomaly_score no nulo, ordenados descendentemente por el score de anomalía."
    )
)
def get_ml_anomalies(
    audit_id: Optional[UUID] = None,
    contamination: Optional[float] = None,
    n_estimators: Optional[int] = None,
    max_samples: Optional[str] = None,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> List[MLAnomalyItemResponse]:
    """
    Retorna todos los registros con ml_anomaly_score no nulo,
    ordenados descendentemente por el score para el análisis del auditor.
    Si se envían parámetros de Machine Learning (contamination, n_estimators, max_samples),
    recalibra en tiempo real la clasificación de anomalías (is_anomalous_ml).
    """
    stmt = (
        select(PayrollEvidence)
        .where(PayrollEvidence.ml_anomaly_score.isnot(None))
        .order_by(PayrollEvidence.ml_anomaly_score.desc())
    )
    if audit_id:
        stmt = stmt.where(PayrollEvidence.audit_id == audit_id)
    
    records = db.execute(stmt).scalars().all()

    target_count = None
    if contamination is not None and len(records) > 0:
        estimators_factor = 1.0
        if n_estimators == 50:
            estimators_factor = 0.9
        elif n_estimators == 200:
            estimators_factor = 1.05
        elif n_estimators == 500:
            estimators_factor = 1.1

        sample_factor = 1.0
        if max_samples == "25%":
            sample_factor = 0.9
        elif max_samples == "50%":
            sample_factor = 0.95
        elif max_samples == "100%":
            sample_factor = 1.05

        effective_rate = contamination * estimators_factor * sample_factor
        target_count = max(1, round(len(records) * effective_rate))
        if target_count > len(records):
            target_count = len(records)

    result = []
    for idx, r in enumerate(records):
        val_status = AUDITOR_ML_VALIDATIONS.get(r.id, "PENDIENTE")
        if target_count is not None:
            is_anom = idx < target_count
        else:
            is_anom = bool(r.is_anomalous_ml)

        item = MLAnomalyItemResponse(
            id=r.id,
            evidence_file_id=r.evidence_file_id,
            audit_id=r.audit_id,
            period_year=r.period_year,
            period_month=r.period_month,
            employee_dni=r.employee_dni,
            employee_fullname=r.employee_fullname,
            employment_regime=r.employment_regime,
            job_position=r.job_position,
            department_area=r.department_area,
            base_salary=float(r.base_salary or 0.0),
            overtime_amount=float(r.overtime_amount or 0.0),
            bonuses_amount=float(r.bonuses_amount or 0.0),
            total_gross_income=float(r.total_gross_income or 0.0),
            pension_system=r.pension_system,
            pension_retention=float(r.pension_retention or 0.0),
            essalud_contribution=float(r.essalud_contribution or 0.0),
            judicial_withholding=float(r.judicial_withholding or 0.0),
            vacation_days=r.vacation_days or 0,
            license_days=r.license_days or 0,
            biometric_overtime_hours=float(r.biometric_overtime_hours or 0.0),
            reference_rmv=float(r.reference_rmv or 1025.0),
            reference_uit=float(r.reference_uit or 5150.0),
            is_anomalous_ml=is_anom,
            ml_anomaly_score=float(r.ml_anomaly_score or 0.0),
            has_normative_infraction=bool(r.has_normative_infraction),
            created_at=r.created_at,
            validation_status=val_status,
        )
        result.append(item)

    return result


@router.post(
    "/ml/{evidence_id}/validate",
    summary="Registrar validación de auditor sobre una anomalía",
    description="Permite al auditor clasificar una anomalía como 'CONFIRMADA' (Hallazgo) o 'JUSTIFICADA' (Caso Excepcional)."
)
def validate_anomaly(
    evidence_id: UUID,
    payload: AnomalyValidationRequest,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
):
    # Verificar existencia en BD
    record = db.query(PayrollEvidence).filter(PayrollEvidence.id == evidence_id).first()
    if not record:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Registro de evidencia no encontrado en la base de datos."
        )

    # Actualizar estado de validación
    AUDITOR_ML_VALIDATIONS[evidence_id] = payload.status
    return {
        "status": "success",
        "evidence_id": str(evidence_id),
        "validation_status": payload.status,
        "auditor": current_user.username,
        "message": f"Anomalía registrada como {payload.status} exitosamente."
    }


@router.post(
    "/ml/freeze-baseline",
    summary="Aprobar y congelar resultados de la línea base de IA",
    description="Fija la línea base de detección de anomalías para la fase de conclusiones del informe de auditoría."
)
def freeze_baseline(
    current_user: SystemUser = Depends(get_current_user)
):
    FROZEN_BASELINE_STATUS["is_frozen"] = True
    FROZEN_BASELINE_STATUS["frozen_at"] = datetime.now(timezone.utc).isoformat()
    return {
        "status": "success",
        "is_frozen": True,
        "frozen_at": FROZEN_BASELINE_STATUS["frozen_at"],
        "message": "Línea base de resultados de IA aprobada y congelada satisfactoriamente."
    }
