import uuid
from datetime import datetime
from typing import Optional, List
from pydantic import BaseModel, ConfigDict, Field

class ReportChangeLogResponse(BaseModel):
    id: uuid.UUID
    report_id: uuid.UUID
    auditor_name: str
    change_description: str
    changed_at: Optional[datetime] = None

    model_config = ConfigDict(from_attributes=True)


class ReportPatchRequest(BaseModel):
    executive_summary: Optional[str] = Field(None, description="Resumen ejecutivo editado manualmente por el auditor")
    full_report_content: Optional[str] = Field(None, description="Cuerpo completo del dictamen editado")
    model_used: Optional[str] = Field(None, description="Modelo de IA seleccionado")
    change_comment: Optional[str] = Field(None, description="Nota o justificación de la edición realizada")
    auditor_name: Optional[str] = Field(None, description="Nombre o identificación del auditor")


class ReportGenerateRequest(BaseModel):
    model_used: Optional[str] = Field("GPT-4o (Audit-Tuned)", description="Modelo de IA para la generación del borrador")


class ReportResponse(BaseModel):
    id: uuid.UUID
    audit_id: uuid.UUID
    report_title: str
    executive_summary: str
    full_report_content: str
    model_used: Optional[str] = "GPT-4o (Audit-Tuned)"
    generated_at: Optional[datetime] = None
    report_version: str = "v1.0"
    report_status: str = "Borrador IA"
    is_frozen: bool = False
    final_pdf_hash: Optional[str] = None
    signed_at: Optional[datetime] = None
    changelogs: List[ReportChangeLogResponse] = []

    model_config = ConfigDict(from_attributes=True)
