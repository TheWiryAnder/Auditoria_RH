import os
import json
import uuid
import hashlib
import re
import urllib.request
import urllib.error
from datetime import datetime, timezone
from typing import Optional, List, Dict, Any
from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from fastapi.security import HTTPAuthorizationCredentials
from sqlalchemy import select, desc
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.security import decode_access_token
from app.api.deps import get_current_user, security_bearer
from app.models.auth_models import SystemUser
from app.models.audit_models import Audit
from app.models.report_models import AuditGeneratedReport, ReportChangeLog
from app.models.analysis_models import AuditFinding
from app.schemas.report import (
    ReportResponse,
    ReportPatchRequest,
    ReportGenerateRequest,
    ReportChangeLogResponse
)
from app.services.pdf_report_service import generate_audit_report_pdf

router = APIRouter()


def _call_gemini_json(prompt: str, model_hint: Optional[str] = None) -> Optional[Dict[str, Any]]:
    """
    Llama a la API REST de Gemini solicitando respuesta estructurada en JSON.
    Usa GEMINI_API_KEY (o GOOGLE_API_KEY) del entorno. Si falla o no existe clave, retorna None
    para activar el respaldo institucional sin interrumpir el sistema.
    """
    api_key = os.getenv("GEMINI_API_KEY") or os.getenv("GOOGLE_API_KEY")
    if not api_key or not api_key.strip():
        return None

    # Mapear el selector del frontend a modelos reales de Gemini
    hint = (model_hint or "").lower()
    gemini_model = "gemini-2.5-flash"

    url = f"https://generativelanguage.googleapis.com/v1beta/models/{gemini_model}:generateContent?key={api_key.strip()}"
    payload = {
        "contents": [{"parts": [{"text": prompt}]}],
        "generationConfig": {
            "temperature": 0.3,
            "responseMimeType": "application/json",
        },
    }

    req = urllib.request.Request(
        url,
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )

    try:
        with urllib.request.urlopen(req, timeout=45) as resp:
            raw = json.loads(resp.read().decode("utf-8"))
            text = raw["candidates"][0]["content"]["parts"][0]["text"]
            return json.loads(text)
    except (urllib.error.URLError, KeyError, IndexError, json.JSONDecodeError, Exception) as e:
        print(f"[Gemini API Warning] No se pudo obtener respuesta de {gemini_model}: {e}")
        return None


def _clean_institutional_text(text: str) -> str:
    """Limpia menciones residuales a IA y errores tipográficos básicos."""
    cleaned = re.sub(r"Informe de Inteligencia Generativa\s*\([^)]*\)\s*:\s*", "", text, flags=re.IGNORECASE)
    cleaned = re.sub(r"ASISTIDO POR IA", "DE CUMPLIMIENTO Y CONTROL INTERNO", cleaned, flags=re.IGNORECASE)
    cleaned = re.sub(r"\*\*Modelo IA:\*\*.*\n?", "", cleaned, flags=re.IGNORECASE)
    cleaned = re.sub(r"\.{2,}", ".", cleaned)
    cleaned = re.sub(r"[ \t]{2,}", " ", cleaned)
    cleaned = re.sub(r" +([,.;:])", r"\1", cleaned)
    cleaned = re.sub(r"\n{3,}", "\n\n", cleaned)
    return cleaned.strip()


def _bump_version(current_ver: Optional[str]) -> str:
    """Incrementa la versión menor del informe (ej. v1.1 -> v1.2)."""
    if not current_ver:
        return "v1.1"
    clean = current_ver.strip().lower()
    prefix = "v" if clean.startswith("v") else ""
    num_part = clean[1:] if clean.startswith("v") else clean
    try:
        parts = num_part.split(".")
        major = int(parts[0])
        minor = int(parts[1]) if len(parts) > 1 else 0
        return f"{prefix}{major}.{minor + 1}"
    except Exception:
        return f"{current_ver}.1"


def _format_report_response(report: AuditGeneratedReport, audit: Optional[Audit] = None) -> ReportResponse:
    """Construye el schema de respuesta integrando el estado de congelamiento de la auditoría y changelogs."""
    is_frozen_audit = bool(audit.is_frozen) if audit is not None else False
    effective_frozen = is_frozen_audit or bool(report.is_frozen) or (report.report_status == "Firmado/Emitido")

    logs_resp: List[ReportChangeLogResponse] = []
    if report.changelogs:
        for log in sorted(report.changelogs, key=lambda x: x.changed_at or datetime.min, reverse=True):
            logs_resp.append(
                ReportChangeLogResponse(
                    id=log.id,
                    report_id=log.report_id,
                    auditor_name=log.auditor_name,
                    change_description=log.change_description,
                    changed_at=log.changed_at,
                )
            )

    return ReportResponse(
        id=report.id,
        audit_id=report.audit_id,
        report_title=report.report_title,
        executive_summary=report.executive_summary,
        full_report_content=report.full_report_content,
        model_used=report.model_used,
        generated_at=report.generated_at,
        report_version=report.report_version or "v1.0",
        report_status=report.report_status or "Borrador",
        is_frozen=effective_frozen,
        final_pdf_hash=report.final_pdf_hash,
        signed_at=report.signed_at,
        changelogs=logs_resp,
    )


@router.get(
    "/{audit_id}",
    response_model=ReportResponse,
    summary="Obtener informe ejecutivo de auditoría y changelogs",
)
def get_report_by_audit(
    audit_id: str,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user),
) -> ReportResponse:
    audit: Optional[Audit] = None
    try:
        audit_uuid = uuid.UUID(audit_id)
        audit = db.query(Audit).filter(Audit.id == audit_uuid).first()
    except ValueError:
        audit = db.query(Audit).filter(Audit.audit_code == audit_id).first()

    if not audit:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"No se encontró el expediente de auditoría con ID '{audit_id}'."
        )

    report = db.query(AuditGeneratedReport).filter(AuditGeneratedReport.audit_id == audit.id).first()
    if not report:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Aún no existe ningún informe de auditoría generado para el expediente '{audit.audit_code}'."
        )

    return _format_report_response(report, audit)


@router.patch(
    "/{id}",
    response_model=ReportResponse,
    summary="Actualizar contenido del informe (Edición Humana)",
)
def update_report_content(
    id: uuid.UUID,
    payload: ReportPatchRequest,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user),
) -> ReportResponse:
    report = db.query(AuditGeneratedReport).filter(AuditGeneratedReport.id == id).first()
    if not report:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Informe con ID '{id}' no encontrado."
        )

    audit = db.query(Audit).filter(Audit.id == report.audit_id).first()

    if (audit and audit.is_frozen) or report.is_frozen or report.report_status == "Firmado/Emitido":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Operación rechazada: El informe se encuentra cerrado y congelado en modo Solo Lectura bajo ISO 27001."
        )

    if payload.executive_summary is not None:
        report.executive_summary = payload.executive_summary
    if payload.full_report_content is not None:
        report.full_report_content = payload.full_report_content
    if payload.model_used is not None:
        report.model_used = payload.model_used

    old_version = report.report_version or "v1.0"
    new_version = _bump_version(old_version)
    report.report_version = new_version
    report.report_status = "En Revisión Humana"

    author = payload.auditor_name or current_user.username or "Auditor Asignado"
    desc_text = (
        payload.change_comment
        if payload.change_comment and payload.change_comment.strip()
        else f"Edición manual por el auditor: Versión actualizada de {old_version} a {new_version} en estado 'En Revisión Humana'."
    )

    db.add(ReportChangeLog(
        id=uuid.uuid4(),
        report_id=report.id,
        auditor_name=author,
        change_description=desc_text,
        changed_at=datetime.now(timezone.utc),
    ))

    db.commit()
    db.refresh(report)
    if audit:
        db.refresh(audit)

    return _format_report_response(report, audit)


@router.post(
    "/{id}/sign_and_freeze",
    response_model=ReportResponse,
    summary="Firmar digitalmente y congelar expediente de auditoría",
)
def sign_and_freeze_report(
    id: uuid.UUID,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user),
) -> ReportResponse:
    report = db.query(AuditGeneratedReport).filter(AuditGeneratedReport.id == id).first()
    if not report:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Informe con ID '{id}' no encontrado."
        )

    audit = db.query(Audit).filter(Audit.id == report.audit_id).first()

    report.report_status = "Firmado/Emitido"
    now = datetime.now(timezone.utc)
    raw_hash_material = f"{report.id}::{report.report_title}::{report.executive_summary}::{report.full_report_content}::{now.isoformat()}"
    calculated_hash = hashlib.sha256(raw_hash_material.encode("utf-8")).hexdigest()

    report.final_pdf_hash = calculated_hash
    report.signed_at = now
    report.is_frozen = True

    if audit:
        audit.is_frozen = True
        audit.audit_status = "FINALIZADO"
        if hasattr(audit, "progress"):
            setattr(audit, "progress", 100)
        audit.updated_at = now

    author = current_user.username or "Auditor Líder"
    db.add(ReportChangeLog(
        id=uuid.uuid4(),
        report_id=report.id,
        auditor_name=author,
        change_description=f"Firma digital y cierre formal: Expediente sellado de forma inmutable bajo ISO 27001. Huella SHA-256 estampada: {calculated_hash}.",
        changed_at=now,
    ))

    db.commit()
    db.refresh(report)
    if audit:
        db.refresh(audit)

    return _format_report_response(report, audit)


@router.post(
    "/{audit_id}/generate",
    response_model=ReportResponse,
    summary="Generar o regenerar borrador oficial con Gemini",
)
def generate_ai_draft(
    audit_id: str,
    payload: ReportGenerateRequest,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user),
) -> ReportResponse:
    audit: Optional[Audit] = None
    try:
        audit_uuid = uuid.UUID(audit_id)
        audit = db.query(Audit).filter(Audit.id == audit_uuid).first()
    except ValueError:
        audit = db.query(Audit).filter(Audit.audit_code == audit_id).first()

    if not audit:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Auditoría '{audit_id}' no encontrada."
        )

    if audit.is_frozen:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="No se puede regenerar el borrador: El expediente se encuentra firmado y congelado (ISO 27001)."
        )

    findings = db.query(AuditFinding).filter(AuditFinding.audit_id == audit.id).all()
    model = payload.model_used or "Gemini 2.5 Flash"

    total_exposure = sum(float(f.financial_exposure or 0.0) for f in findings)
    high_risks = [f for f in findings if f.risk_level in ["Alto", "Crítico", "HIGH"]]
    closed_count = sum(1 for f in findings if (f.status or "").lower() in ["cerrado", "solucionado", "subsanado"])
    clean_title = (audit.title or "").strip().rstrip(".")

    # Preparar resumen estructurado de los hallazgos para enviar a Gemini
    findings_context = []
    for f in findings:
        findings_context.append({
            "codigo": f.finding_code,
            "tipo": f.finding_type,
            "condicion": f.condition_text,
            "criterio": f.criteria_text,
            "causa": f.cause_text or "En evaluación de control interno",
            "efecto": f.effect_text or "Contingencia financiera y administrativa",
            "recomendacion": f.recommendation_text or "Regularizar según normativa vigente",
            "exposicion_soles": float(f.financial_exposure or 0.0),
            "nivel_riesgo": f.risk_level,
            "estado": f.status,
        })

    prompt = (
        "Actúa como Auditor Líder del Órgano de Control Institucional (OCI) de la "
        f"{audit.entity_name} (Perú). Redacta el Dictamen Final de Auditoría de Cumplimiento y Control Interno "
        "bajo las Normas Generales de Control Gubernamental, ISO 31000 e ISO/IEC 27001.\n\n"
        "REGLAS ESTRICTAS:\n"
        "1. NUNCA menciones inteligencia artificial, IA, modelos fundacionales, Gemini, GPT ni que el texto fue generado automáticamente.\n"
        "2. Redacta en español formal institucional en tercera persona, sin errores ortográficos ni signos duplicados.\n"
        "3. Respeta exactamente todos los códigos de hallazgo, montos en soles (S/) y cifras proporcionadas.\n"
        "4. Devuelve ÚNICAMENTE un objeto JSON válido con exactamente dos claves:\n"
        '   - "executive_summary": Párrafo ejecutivo conciso (4 a 6 líneas) con cifras totales y conclusión principal.\n'
        '   - "full_report_content": Dictamen completo en Markdown bien estructurado con las secciones:\n'
        "     # DICTAMEN FINAL DE AUDITORÍA DE CUMPLIMIENTO Y CONTROL INTERNO\n"
        "     ## 1. OBJETIVO Y ALCANCE DEL EXAMEN\n"
        "     ## 2. SÍNTESIS DE HALLAZGOS Y EVIDENCIAS DETERMINADAS\n"
        "     ## 3. ANÁLISIS DE RIESGOS Y EXPOSICIÓN FINANCIERA\n"
        "     ## 4. DICTAMEN TÉCNICO Y RECOMENDACIONES VINCULANTES\n\n"
        f"DATOS DEL EXPEDIENTE:\n"
        f"- Código: {audit.audit_code}\n"
        f"- Entidad: {audit.entity_name}\n"
        f"- Área Auditada: {audit.target_area}\n"
        f"- Año Fiscal: {audit.fiscal_year}\n"
        f"- Objetivo: {clean_title}\n"
        f"- Total Hallazgos: {len(findings)} (Críticos/Altos: {len(high_risks)}, Subsanados: {closed_count})\n"
        f"- Exposición Económica Total: S/ {total_exposure:,.2f}\n"
        f"- Detalle de Hallazgos (JSON): {json.dumps(findings_context, ensure_ascii=False)}"
    )

    ai_result = _call_gemini_json(prompt, model_hint=model)

    if ai_result and ai_result.get("executive_summary") and ai_result.get("full_report_content"):
        new_summary = _clean_institutional_text(str(ai_result["executive_summary"]))
        new_content = _clean_institutional_text(str(ai_result["full_report_content"]))
    else:
        # Respaldo institucional limpio si la API no está disponible
        new_summary = (
            f"Como resultado del examen especial orientado a {clean_title.lower()}, "
            f"se consolidaron {len(findings)} hallazgo(s) de control interno correspondientes al ejercicio fiscal {audit.fiscal_year}. "
            f"La exposición económica proyectada asciende a S/ {total_exposure:,.2f}, identificándose {len(high_risks)} "
            "observación(es) de criticidad alta o crítica en materia remunerativa y de cumplimiento normativo."
        )

        findings_md = ""
        for idx, f in enumerate(findings[:10], start=1):
            findings_md += (
                f"### Hallazgo #{idx}: {f.finding_code} - {f.finding_type}\n"
                f"- **Condición:** {f.condition_text}\n"
                f"- **Criterio:** {f.criteria_text}\n"
                f"- **Impacto Económico:** S/ {float(f.financial_exposure or 0):,.2f}\n"
                f"- **Nivel de Riesgo:** {f.risk_level}\n\n"
            )
        if len(findings) > 10:
            findings_md += f"*(Nota de Control: Se han consolidado {len(findings) - 10} hallazgos adicionales debidamente detallados en el expediente de auditoría).*\n\n"

        new_content = (
            f"# DICTAMEN FINAL DE AUDITORÍA DE CUMPLIMIENTO Y CONTROL INTERNO\n\n"
            f"**Expediente Oficial:** {audit.audit_code}\n"
            f"**Entidad:** {audit.entity_name}\n"
            f"**Área Auditada:** {audit.target_area}\n"
            f"**Fecha de Emisión:** {datetime.now(timezone.utc).strftime('%d/%m/%Y %H:%M UTC')}\n\n"
            "## 1. OBJETIVO Y ALCANCE DEL EXAMEN\n"
            f"El presente dictamen evalúa el cumplimiento normativo y la integridad financiera en la {audit.target_area}, "
            f"con el objetivo de {clean_title.lower()}.\n\n"
            "## 2. SÍNTESIS DE HALLAZGOS Y EVIDENCIAS DETERMINADAS\n"
            f"{findings_md if findings_md else 'No se registraron hallazgos críticos pendientes de descargo.\n\n'}"
            "## 3. DICTAMEN TÉCNICO Y RECOMENDACIONES VINCULANTES\n"
            "Conforme a los estándares internacionales ISO 31000 e ISO/IEC 27001 y a las Normas Generales de Control Gubernamental, se recomienda a la Gerencia Municipal:\n"
            "1. Disponer la restitución o aclaración formal de los fondos señalados en los descargos dentro del plazo legal vigente.\n"
            "2. Fortalecer los controles previos y concurrentes en el cálculo de planillas, aportes de ley y marcaciones de asistencia.\n"
            "3. Remitir el expediente al Órgano de Control Institucional (OCI) para el seguimiento de recomendaciones vinculantes."
        )

    report = db.query(AuditGeneratedReport).filter(AuditGeneratedReport.audit_id == audit.id).first()
    if report:
        report.report_title = f"Dictamen Final: {clean_title} - Ejercicio {audit.fiscal_year}"[:250]
        report.executive_summary = new_summary
        report.full_report_content = new_content
        report.model_used = model
        report.report_status = "Borrador"
        report.report_version = "v1.0"
        report.generated_at = datetime.now(timezone.utc)
    else:
        report = AuditGeneratedReport(
            id=uuid.uuid4(),
            audit_id=audit.id,
            report_title=f"Dictamen Final: {clean_title} - Ejercicio {audit.fiscal_year}"[:250],
            executive_summary=new_summary,
            full_report_content=new_content,
            model_used=model,
            generated_at=datetime.now(timezone.utc),
            report_version="v1.0",
            report_status="Borrador",
            is_frozen=False,
        )
        db.add(report)
        db.flush()

    db.add(ReportChangeLog(
        id=uuid.uuid4(),
        report_id=report.id,
        auditor_name=current_user.username or "Auditor Líder",
        change_description=f"Generación de borrador oficial con consolidación de {len(findings)} hallazgo(s).",
        changed_at=datetime.now(timezone.utc),
    ))

    db.commit()
    db.refresh(report)

    return _format_report_response(report, audit)


@router.post(
    "/{id}/polish",
    response_model=ReportResponse,
    summary="Pulir redacción y corregir ortografía/inconsistencias del borrador con Gemini",
)
def polish_report_draft(
    id: uuid.UUID,
    payload: ReportPatchRequest,
    db: Session = Depends(get_db),
    current_user: SystemUser = Depends(get_current_user),
) -> ReportResponse:
    report = db.query(AuditGeneratedReport).filter(AuditGeneratedReport.id == id).first()
    if not report:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Informe no encontrado.")

    audit = db.query(Audit).filter(Audit.id == report.audit_id).first()
    if (audit and audit.is_frozen) or report.is_frozen or report.report_status == "Firmado/Emitido":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El informe ya está firmado y congelado (ISO 27001)."
        )

    summary_in = payload.executive_summary if payload.executive_summary is not None else (report.executive_summary or "")
    content_in = payload.full_report_content if payload.full_report_content is not None else (report.full_report_content or "")

    polish_prompt = (
        "Actúa como corrector de estilo senior de la Contraloría General de la República del Perú.\n"
        "Corrige errores ortográficos, tildes, puntuación, redacción e inconsistencias de tono del siguiente borrador de dictamen.\n"
        "REGLAS ESTRICTAS:\n"
        "1. NO alteres ningún monto en soles, código de hallazgo, DNI, nombre propio ni dato numérico.\n"
        "2. Elimina cualquier mención a IA, inteligencia artificial o modelos de lenguaje.\n"
        "3. Conserva el formato Markdown (títulos, negritas y listas).\n"
        '4. Devuelve ÚNICAMENTE un JSON válido con las claves "executive_summary" y "full_report_content".\n\n'
        f"RESUMEN EJECUTIVO:\n{summary_in}\n\n"
        f"DICTAMEN COMPLETO:\n{content_in}"
    )

    ai_polished = _call_gemini_json(polish_prompt, model_hint=report.model_used)

    if ai_polished and ai_polished.get("executive_summary") and ai_polished.get("full_report_content"):
        report.executive_summary = _clean_institutional_text(str(ai_polished["executive_summary"]))
        report.full_report_content = _clean_institutional_text(str(ai_polished["full_report_content"]))
    else:
        report.executive_summary = _clean_institutional_text(summary_in)
        report.full_report_content = _clean_institutional_text(content_in)

    old_version = report.report_version or "v1.0"
    new_version = _bump_version(old_version)
    report.report_version = new_version
    report.report_status = "En Revisión Humana"

    db.add(ReportChangeLog(
        id=uuid.uuid4(),
        report_id=report.id,
        auditor_name=current_user.username or "Auditor Asignado",
        change_description=f"Revisión ortográfica y depuración de estilo aplicada ({old_version} -> {new_version}).",
        changed_at=datetime.now(timezone.utc),
    ))

    db.commit()
    db.refresh(report)
    return _format_report_response(report, audit)


@router.get(
    "/export/{audit_id}",
    summary="Exportar Dictamen Final en PDF Institucional Oficial",
)
def export_report_pdf(
    audit_id: str,
    db: Session = Depends(get_db),
    token: Optional[str] = Query(None, description="Token JWT opcional para descargas directas vía navegador o enlaces web"),
    auth_credentials: Optional[HTTPAuthorizationCredentials] = Depends(security_bearer),
) -> Response:
    raw_token = None
    if auth_credentials and auth_credentials.credentials:
        raw_token = auth_credentials.credentials
    elif token and token.strip():
        raw_token = token.strip()

    if not raw_token:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token de autenticación requerido para exportar el documento oficial.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    try:
        payload = decode_access_token(raw_token)
        username = payload.get("sub")
        if not username:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Token de acceso inválido.",
                headers={"WWW-Authenticate": "Bearer"},
            )
    except Exception:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token de autenticación expirado o inválido.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    audit: Optional[Audit] = None
    try:
        audit_uuid = uuid.UUID(audit_id)
        audit = db.query(Audit).filter(Audit.id == audit_uuid).first()
    except ValueError:
        audit = db.query(Audit).filter(Audit.audit_code == audit_id).first()

    report: Optional[AuditGeneratedReport] = None
    if not audit:
        try:
            report_uuid = uuid.UUID(audit_id)
            report = db.query(AuditGeneratedReport).filter(AuditGeneratedReport.id == report_uuid).first()
            if report:
                audit = db.query(Audit).filter(Audit.id == report.audit_id).first()
        except ValueError:
            pass

    if not audit:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"No se encontró el expediente de auditoría '{audit_id}'."
        )

    if not report:
        report = db.query(AuditGeneratedReport).filter(AuditGeneratedReport.audit_id == audit.id).first()

    if not report:
        findings_count = db.query(AuditFinding).filter(AuditFinding.audit_id == audit.id).count()
        default_summary = (
            f"El examen especial practicado a {audit.title} correspondiente al ejercicio fiscal {audit.fiscal_year} "
            f"ha determinado la existencia de {findings_count} hallazgo(s) de control interno que requieren "
            "subsanación por las gerencias involucradas de la Municipalidad Distrital de Nueva Cajamarca."
        )
        default_body = (
            f"# DICTAMEN FINAL DE AUDITORÍA DE CUMPLIMIENTO Y CONTROL INTERNO\n\n"
            f"**Expediente:** {audit.audit_code}\n"
            f"**Entidad:** {audit.entity_name}\n"
            f"**Área Auditada:** {audit.target_area}\n"
            f"**Año Fiscal:** {audit.fiscal_year}\n\n"
            "## 1. INTRODUCCIÓN Y ALCANCE\n"
            "En cumplimiento del Plan Anual de Control Institucional y bajo las directrices de la Contraloría General de la República (ISO 27001 / ISO 31000), "
            "se evaluó la exactitud de planillas, aportes de ley y control de asistencias del personal municipal.\n\n"
            "## 2. CONCLUSIÓN Y RECOMENDACIONES\n"
            "1. Formalizar las directivas de control previo y concurrente en el área de Tesorería y Planillas.\n"
            "2. Remitir el presente dictamen al Órgano de Control Institucional (OCI) para las acciones de ley."
        )
        report = AuditGeneratedReport(
            id=uuid.uuid4(),
            audit_id=audit.id,
            report_title=f"Dictamen Final: {audit.title} - Ejercicio {audit.fiscal_year}"[:250],
            executive_summary=default_summary,
            full_report_content=default_body,
            model_used="Gemini 2.5 Flash",
            generated_at=datetime.now(timezone.utc),
            report_version="v1.0",
            report_status="Borrador",
            is_frozen=False,
            final_pdf_hash=None,
            signed_at=None,
        )
        db.add(report)
        db.commit()
        db.refresh(report)

    pdf_bytes = generate_audit_report_pdf(report, audit)

    safe_code = re.sub(r'[^a-zA-Z0-9_\-]', '_', audit.audit_code or "AUDIT")
    filename = f"Dictamen_Oficial_{safe_code}_{report.report_version or 'v1.0'}.pdf"

    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={
            "Content-Disposition": f'attachment; filename="{filename}"',
            "Cache-Control": "no-cache, no-store, must-revalidate",
            "Pragma": "no-cache",
            "Expires": "0",
        }
    )