import hashlib
import io
import os
import pandas as pd
from typing import List, Optional
from uuid import UUID
from fastapi import APIRouter, Depends, HTTPException, Query, UploadFile, File, Form, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.api.deps import get_current_user
from app.models.auth_models import SystemUser
from app.models.audit_models import Audit
from app.models.inventory_models import AuditedSystemInventory
from app.models.evidence_models import AuditEvidenceFile
from app.models.analysis_models import PayrollEvidence
from app.schemas.evidence import EvidenceFileResponse, EvidenceFileCreate, PayrollEvidenceResponse

router = APIRouter()


def _clean_str(val, default: str = "") -> str:
    if pd.isna(val) or val is None:
        return default
    s = str(val).strip()
    return s if s else default


def _clean_float(val, default: float = 0.0) -> float:
    if pd.isna(val) or val is None:
        return default
    try:
        return float(val)
    except (ValueError, TypeError):
        return default


def _clean_int(val, default: int = 0) -> int:
    if pd.isna(val) or val is None:
        return default
    try:
        return int(float(val))
    except (ValueError, TypeError):
        return default


def _process_dataframe_and_insert_evidences(
    df: pd.DataFrame,
    evidence_file_id: UUID,
    audit_id: UUID,
    db: Session
) -> int:
    """
    Lee las filas de un DataFrame de pandas, mapea sus columnas y realiza
    la inserción masiva en la tabla payroll_evidences vinculada a evidence_file_id.
    """
    df.columns = [str(c).strip().lower() for c in df.columns]

    payroll_records: List[PayrollEvidence] = []
    for _, row in df.iterrows():
        dni_val = _clean_str(row.get('dni') or row.get('employee_dni') or row.get('num_doc'), '00000000')
        fullname_val = _clean_str(row.get('colaborador') or row.get('employee_fullname') or row.get('nombres') or row.get('empleado'), 'SIN ESPECIFICAR')
        regime_val = _clean_str(row.get('regimen_laboral') or row.get('employment_regime') or row.get('regimen'), 'CAS')
        position_val = _clean_str(row.get('cargo') or row.get('job_position') or row.get('puesto'), 'PERSONAL')
        area_val = _clean_str(row.get('area') or row.get('department_area') or row.get('departamento'), 'RRHH')

        base_salary = _clean_float(row.get('haber_basico') if 'haber_basico' in row else row.get('base_salary'))
        overtime_amount = _clean_float(row.get('monto_horas_extras') if 'monto_horas_extras' in row else row.get('overtime_amount'))
        bonuses_amount = _clean_float(row.get('bonificaciones') if 'bonificaciones' in row else row.get('bonuses_amount'))
        total_gross = _clean_float(row.get('total_ingresos') if 'total_ingresos' in row else row.get('total_gross_income'))
        if total_gross == 0.0 and (base_salary + overtime_amount + bonuses_amount > 0.0):
            total_gross = base_salary + overtime_amount + bonuses_amount

        pension_sys = _clean_str(row.get('regimen_pension') or row.get('pension_system'), 'ONP')
        pension_ret = _clean_float(row.get('descuento_pension') if 'descuento_pension' in row else row.get('pension_retention'))
        essalud = _clean_float(row.get('aporte_essalud') if 'aporte_essalud' in row else row.get('essalud_contribution'))
        judicial = _clean_float(row.get('retencion_judicial') if 'retencion_judicial' in row else row.get('judicial_withholding'))

        vacations = _clean_int(row.get('dias_vacaciones') if 'dias_vacaciones' in row else row.get('vacation_days'))
        licenses = _clean_int(row.get('dias_licencias') if 'dias_licencias' in row else row.get('license_days'))
        biometric_ot = _clean_float(row.get('horas_extras_biometrico') if 'horas_extras_biometrico' in row else row.get('biometric_overtime_hours'))
        rmv = _clean_float(row.get('rmv_vigente') if 'rmv_vigente' in row else row.get('reference_rmv'), 1025.00)
        uit = _clean_float(row.get('uit_vigente') if 'uit_vigente' in row else row.get('reference_uit'), 5150.00)

        record = PayrollEvidence(
            evidence_file_id=evidence_file_id,
            audit_id=audit_id,
            period_year=_clean_int(row.get('anio') or row.get('period_year'), 2026),
            period_month=_clean_int(row.get('mes') or row.get('period_month'), 7),
            employee_dni=dni_val,
            employee_fullname=fullname_val,
            employment_regime=regime_val,
            job_position=position_val,
            department_area=area_val,
            base_salary=base_salary,
            overtime_amount=overtime_amount,
            bonuses_amount=bonuses_amount,
            total_gross_income=total_gross,
            pension_system=pension_sys,
            pension_retention=pension_ret,
            essalud_contribution=essalud,
            judicial_withholding=judicial,
            vacation_days=vacations,
            license_days=licenses,
            biometric_overtime_hours=biometric_ot,
            reference_rmv=rmv,
            reference_uit=uit,
            is_anomalous_ml=False,
            ml_anomaly_score=0.0,
            has_normative_infraction=False,
            auditor_decision='PENDIENTE'
        )
        payroll_records.append(record)

    if payroll_records:
        db.add_all(payroll_records)
    return len(payroll_records)


@router.get(
    "",
    response_model=List[EvidenceFileResponse],
    summary="Listar archivos de evidencias de auditoría",
    description="Consulta la tabla audit_evidence_files en PostgreSQL y retorna la lista completa de evidencias depositadas bajo cadena de custodia. Requiere autenticación JWT."
)
@router.get("/", response_model=List[EvidenceFileResponse], include_in_schema=False)
def get_evidences(
    audit_id: Optional[UUID] = Query(None, description="Filtrar por expediente de auditoría (audit_id)"),
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> List[EvidenceFileResponse]:
    """
    Retorna la lista de archivos de evidencias forenses depositados en PostgreSQL.
    Incluye la firma criptográfica SHA-256 inmutable, conteo de registros y relaciones con expedientes.
    """
    query = (
        select(
            AuditEvidenceFile,
            Audit.audit_code,
            AuditedSystemInventory.system_name,
            Audit.audit_status,
        )
        .outerjoin(Audit, AuditEvidenceFile.audit_id == Audit.id)
        .outerjoin(AuditedSystemInventory, AuditEvidenceFile.inventory_system_id == AuditedSystemInventory.id)
        .order_by(AuditEvidenceFile.created_at.desc())
    )

    if audit_id:
        query = query.where(AuditEvidenceFile.audit_id == audit_id)

    results: List[EvidenceFileResponse] = []
    for ev, audit_code, system_name, audit_status in db.execute(query).all():
        results.append(
            EvidenceFileResponse(
                id=ev.id,
                audit_id=ev.audit_id,
                inventory_system_id=ev.inventory_system_id,
                file_name=ev.file_name,
                file_hash_sha256=ev.file_hash_sha256.strip() if ev.file_hash_sha256 else "",
                total_records=ev.total_records,
                created_at=ev.created_at,
                audit_code=audit_code,
                system_name=system_name,
                audit_status=audit_status,
            )
        )
    return results


@router.post(
    "/upload",
    response_model=EvidenceFileResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Subir e ingestar archivo de evidencias forenses (Excel/CSV)",
    description="Calcula SHA-256, crea el registro maestro en audit_evidence_files con len(df) real e inserta las filas en payroll_evidences."
)
@router.post("/upload/", response_model=EvidenceFileResponse, status_code=status.HTTP_201_CREATED, include_in_schema=False)
async def upload_evidence_file(
    file: UploadFile = File(...),
    audit_id: UUID = Form(...),
    inventory_system_id: Optional[UUID] = Form(None),
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> EvidenceFileResponse:
    contents = await file.read()
    sha256_hash = hashlib.sha256(contents).hexdigest()

    # Validar que no se haya subido exactamente el mismo archivo en este expediente
    existing_ev = db.scalar(
        select(AuditEvidenceFile).where(
            AuditEvidenceFile.audit_id == audit_id,
            AuditEvidenceFile.file_hash_sha256 == sha256_hash
        )
    )
    if existing_ev:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Archivo duplicado: '{existing_ev.file_name}' ya fue cargado y firmado en este expediente (SHA-256 idéntico)."
        )

    filename = (file.filename or "evidencia.xlsx").strip()
    try:
        if filename.lower().endswith(('.xlsx', '.xls')):
            df = pd.read_excel(io.BytesIO(contents))
        else:
            try:
                df = pd.read_csv(io.BytesIO(contents))
            except UnicodeDecodeError:
                df = pd.read_csv(io.BytesIO(contents), encoding="latin-1")
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Error al procesar el archivo Excel/CSV con pandas: {str(e)}"
        )

    real_records_count = len(df)

    # Crear registro maestro
    evidence_file = AuditEvidenceFile(
        audit_id=audit_id,
        inventory_system_id=inventory_system_id,
        file_name=filename,
        file_hash_sha256=sha256_hash,
        total_records=real_records_count,
    )
    db.add(evidence_file)
    db.flush()

    # Ingestar filas masivamente en payroll_evidences
    _process_dataframe_and_insert_evidences(df, evidence_file.id, audit_id, db)
    db.commit()
    db.refresh(evidence_file)

    audit = db.scalar(select(Audit).where(Audit.id == evidence_file.audit_id))
    system = None
    if evidence_file.inventory_system_id:
        system = db.scalar(select(AuditedSystemInventory).where(AuditedSystemInventory.id == evidence_file.inventory_system_id))

    return EvidenceFileResponse(
        id=evidence_file.id,
        audit_id=evidence_file.audit_id,
        inventory_system_id=evidence_file.inventory_system_id,
        file_name=evidence_file.file_name,
        file_hash_sha256=evidence_file.file_hash_sha256,
        total_records=evidence_file.total_records,
        created_at=evidence_file.created_at,
        audit_code=audit.audit_code if audit else None,
        audit_status=audit.audit_status if audit else None,
        system_name=system.system_name if system else None,
    )


@router.post(
    "",
    response_model=EvidenceFileResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Registrar y firmar nueva evidencia digital",
    description="Deposita formalmente un archivo de evidencia en audit_evidence_files. Si el archivo existe localmente, extrae len(df) e inserta sus filas."
)
@router.post("/", response_model=EvidenceFileResponse, status_code=status.HTTP_201_CREATED, include_in_schema=False)
def create_evidence(
    payload: EvidenceFileCreate,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> EvidenceFileResponse:
    # Buscar si el archivo existe en el sistema de archivos local para procesar filas reales
    candidate_paths = [
        payload.file_name,
        os.path.join(os.getcwd(), payload.file_name),
        os.path.join(os.path.dirname(os.getcwd()), payload.file_name),
        f"/home/stefand/Documentos/UCSS 2026-II/IMPLEMENTACION Y DESPLIEGUE/{payload.file_name}",
        f"/home/stefand/Documentos/UCSS 2026-II/IMPLEMENTACION Y DESPLIEGUE/Auditoria_RH/backend/{payload.file_name}",
    ]

    found_path = None
    for p in candidate_paths:
        if os.path.isfile(p):
            found_path = p
            break

    df = None
    real_records_count = payload.total_records
    real_hash = payload.file_hash_sha256

    if found_path:
        try:
            with open(found_path, "rb") as f:
                raw_bytes = f.read()
            real_hash = hashlib.sha256(raw_bytes).hexdigest()
            if found_path.lower().endswith(('.xlsx', '.xls')):
                df = pd.read_excel(found_path)
            else:
                try:
                    df = pd.read_csv(found_path)
                except UnicodeDecodeError:
                    df = pd.read_csv(found_path, encoding="latin-1")
            real_records_count = len(df)
        except Exception:
            df = None

    evidence_file = AuditEvidenceFile(
        audit_id=payload.audit_id,
        inventory_system_id=payload.inventory_system_id,
        file_name=payload.file_name,
        file_hash_sha256=real_hash,
        total_records=real_records_count,
    )
    db.add(evidence_file)
    db.flush()

    if df is not None and len(df) > 0:
        _process_dataframe_and_insert_evidences(df, evidence_file.id, payload.audit_id, db)

    db.commit()
    db.refresh(evidence_file)

    audit = db.scalar(select(Audit).where(Audit.id == evidence_file.audit_id))
    system = None
    if evidence_file.inventory_system_id:
        system = db.scalar(select(AuditedSystemInventory).where(AuditedSystemInventory.id == evidence_file.inventory_system_id))

    return EvidenceFileResponse(
        id=evidence_file.id,
        audit_id=evidence_file.audit_id,
        inventory_system_id=evidence_file.inventory_system_id,
        file_name=evidence_file.file_name,
        file_hash_sha256=evidence_file.file_hash_sha256,
        total_records=evidence_file.total_records,
        created_at=evidence_file.created_at,
        audit_code=audit.audit_code if audit else None,
        audit_status=audit.audit_status if audit else None,
        system_name=system.system_name if system else None,
    )

@router.delete(
    "/{evidence_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Eliminar archivo de evidencia"
)
def delete_evidence(
    evidence_id: UUID,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
):
    ev = db.scalar(select(AuditEvidenceFile).where(AuditEvidenceFile.id == evidence_id))
    if not ev:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Archivo de evidencia no encontrado.")

    parent_audit = db.scalar(select(Audit).where(Audit.id == ev.audit_id))
    if not parent_audit or (parent_audit.audit_status or "").strip().lower() != "borrador":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Violación de Cadena de Custodia: No se pueden eliminar evidencias de un expediente activo o finalizado."
        )

    if parent_audit.is_frozen:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Operación rechazada (ISO 27001): No se puede eliminar una evidencia perteneciente a un expediente cerrado o congelado."
        )

    db.delete(ev)
    db.commit()
    return None

@router.get(
    "/anomalies",
    response_model=List[PayrollEvidenceResponse],
    summary="Obtener evidencias con anomalías normativas o de IA"
)
@router.get(
    "/anomalies",
    response_model=List[PayrollEvidenceResponse],
    summary="Obtener evidencias con anomalías normativas o de IA"
)
def get_anomalous_evidences(
    audit_id: Optional[UUID] = Query(None, description="Filtrar por expediente de auditoría"),
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user)
) -> List[PayrollEvidence]:
    query = db.query(PayrollEvidence).filter(
        (PayrollEvidence.is_anomalous_ml == True) |
        (PayrollEvidence.has_normative_infraction == True)
    )
    if audit_id:
        query = query.filter(PayrollEvidence.audit_id == audit_id)
    return query.all()