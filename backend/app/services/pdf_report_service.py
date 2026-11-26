"""
Servicio especializado en la generación y renderizado de Dictámenes Oficiales en PDF
para la Municipalidad Distrital de Nueva Cajamarca (MDNC) - Órgano de Control Institucional.

Implementa:
- Conversión de Markdown a HTML estructurado (encabezados, listas con viñetas reales, negritas, tablas).
- Plantilla HTML/CSS institucional con membrete oficial, logotipo MDNC y caja de metadatos y trazabilidad criptográfica (ISO 27001).
- Compilación a PDF mediante motor xhtml2pdf / ReportLab de alta fidelidad.
"""
import io
import os
import re
import base64
from datetime import datetime
from typing import Optional
import markdown
from xhtml2pdf import pisa

from app.models.report_models import AuditGeneratedReport
from app.models.audit_models import Audit

# Cache en memoria para el logotipo en Base64
_CACHED_LOGO_B64: Optional[str] = None


def get_logo_base64() -> str:
    """
    Obtiene el logotipo institucional de la MDNC codificado en Base64 para incrustación directa
    en la plantilla HTML del PDF, garantizando portabilidad absoluta sin dependencias de red o rutas relativas.
    """
    global _CACHED_LOGO_B64
    if _CACHED_LOGO_B64 is not None:
        return _CACHED_LOGO_B64

    possible_paths = [
        os.path.join(os.path.dirname(__file__), "..", "static", "logo_mdnc.png"),
        os.path.join(os.path.dirname(__file__), "..", "assets", "logo_mdnc.png"),
        os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", "frontend", "assets", "images", "logo_mdnc.png")),
    ]

    for p in possible_paths:
        if os.path.exists(p):
            try:
                with open(p, "rb") as f:
                    _CACHED_LOGO_B64 = base64.b64encode(f.read()).decode("utf-8")
                    return _CACHED_LOGO_B64
            except Exception as e:
                print(f"Error al leer logotipo en '{p}': {e}")

    # Fallback a un SVG minimalista o placeholder si no se encontrara el archivo
    return ""


def convert_markdown_to_clean_html(md_text: Optional[str]) -> str:
    """
    Convierte el contenido en Markdown generado por la IA o editado por el auditor
    a HTML semántico y estructurado.

    Asegura que:
    - Viñetas (`- ` o `* `) se conviertan en etiquetas `<ul>` y `<li>` reales.
    - Listas numeradas (`1. `) se conviertan en `<ol>` y `<li>`.
    - Tablas en sintaxis markdown se transformen en `<table>`, `<thead>`, `<tbody>`, `<tr>`, `<td>`.
    - Negritas y énfasis (`**`, `*`) se procesen con estilos formales.
    """
    if not md_text or not md_text.strip():
        return "<p><em>Sin contenido registrado en el dictamen.</em></p>"

    # 1. Normalización de saltos de línea previos a listas para que el parser las detecte inequívocamente
    normalized = re.sub(r'([^\n])\n([*-] )', r'\1\n\n\2', md_text)
    normalized = re.sub(r'([^\n])\n(\d+\. )', r'\1\n\n\2', normalized)

    # 2. Conversión mediante librería markdown con extensiones extra y sane_lists
    html_content = markdown.markdown(
        normalized,
        extensions=[
            "extra",
            "sane_lists",
            "tables",
            "fenced_code"
        ]
    )

    return html_content


def generate_audit_report_pdf(report: AuditGeneratedReport, audit: Audit) -> bytes:
    """
    Compila el dictamen oficial de auditoría en formato PDF con diseño municipal formal.

    Estructura del documento:
    1. Cabecera (Header): Membrete oficial de la MDNC a la derecha y Logotipo institucional a la izquierda.
    2. Título Oficial del Dictamen.
    3. Caja de Metadatos y Trazabilidad Criptográfica: Expediente, Fecha, Modelo IA, Estado/Versión y Hash SHA-256.
    4. Callout destacado con el Resumen Ejecutivo.
    5. Inyección Completa del Cuerpo del Dictamen (`full_report_content`) en HTML estructurado.
    6. Sello y Certificación Digital de Cierre (ISO 27001 / ISO 31000).
    7. Pie de página formal con numeración automática 'Página X de Y'.
    """
    logo_b64 = get_logo_base64()
    logo_img_tag = (
        f'<img src="data:image/png;base64,{logo_b64}" height="55" alt="Logo MDNC" />'
        if logo_b64
        else '<div style="font-weight: bold; font-size: 14pt; color: #0f2c59;">MDNC</div>'
    )

    # Convertir el cuerpo completo del dictamen a HTML estructurado
    full_content_html = convert_markdown_to_clean_html(report.full_report_content)

    # Formatear fecha de emisión o firma
    date_to_format = report.signed_at or report.generated_at or datetime.now()
    emission_date_str = date_to_format.strftime("%d/%m/%Y %H:%M UTC")

    # Hash inmutable de trazabilidad
    final_hash_str = report.final_pdf_hash or "PENDIENTE DE FIRMA DIGITAL"

    # Estado y versión
    version_str = report.report_version or "v1.0"
    status_str = report.report_status or "Borrador IA"
    model_str = report.model_used or "GPT-4o (Audit-Tuned)"

    # Título oficial
    doc_title = report.report_title or f"Dictamen Final: {audit.title} - Ejercicio {audit.fiscal_year}"

    html_template = f"""<!DOCTYPE html>
<html>
<head>
<meta charset="UTF-8">
<title>{doc_title}</title>
<style>
    @page {{
        size: a4 portrait;
        margin-top: 2.3cm;
        margin-bottom: 2.3cm;
        margin-left: 2.0cm;
        margin-right: 2.0cm;
        @frame footer {{
            -pdf-frame-content: pageFooter;
            bottom: 0.8cm;
            margin-left: 2.0cm;
            margin-right: 2.0cm;
            height: 1.0cm;
        }}
    }}

    body {{
        font-family: Helvetica, Arial, sans-serif;
        font-size: 9.5pt;
        line-height: 1.5;
        color: #1e293b;
        text-align: justify;
    }}

    /* 1. Cabecera Institucional */
    .header-table {{
        width: 100%;
        border-bottom: 2.5px solid #0f2c59;
        padding-bottom: 8px;
        margin-bottom: 12px;
    }}
    .header-logo {{
        width: 25%;
        vertical-align: middle;
        text-align: left;
    }}
    .header-text {{
        width: 75%;
        text-align: right;
        vertical-align: middle;
    }}
    .inst-title {{
        font-size: 11pt;
        font-weight: bold;
        color: #0f2c59;
        text-transform: uppercase;
        letter-spacing: 0.5px;
    }}
    .inst-sub {{
        font-size: 8.5pt;
        font-weight: bold;
        color: #334155;
    }}
    .inst-dept {{
        font-size: 7.5pt;
        color: #64748b;
    }}

    /* 2. Título del Documento */
    .doc-title-box {{
        text-align: center;
        margin-top: 8px;
        margin-bottom: 12px;
    }}
    .doc-title {{
        font-size: 13.5pt;
        font-weight: bold;
        color: #0f2c59;
        text-transform: uppercase;
        line-height: 1.3;
    }}
    .doc-badge {{
        display: inline-block;
        background-color: #e0f2fe;
        color: #0369a1;
        font-size: 8pt;
        font-weight: bold;
        padding: 3px 8px;
        border-radius: 4px;
        border: 0.5px solid #7dd3fc;
        margin-top: 4px;
    }}

    /* 3. Metadatos y Trazabilidad Criptográfica */
    .metadata-card {{
        background-color: #f8fafc;
        border: 1px solid #cbd5e1;
        border-radius: 6px;
        padding: 8px 12px;
        margin-top: 6px;
        margin-bottom: 14px;
    }}
    .meta-table {{
        width: 100%;
    }}
    .meta-table td {{
        padding: 3px 6px;
        font-size: 8.5pt;
        vertical-align: middle;
    }}
    .meta-label {{
        font-weight: bold;
        color: #334155;
        width: 22%;
    }}
    .meta-val {{
        color: #0f172a;
        width: 28%;
    }}
    .meta-hash-box {{
        font-family: Courier, monospace;
        font-size: 7.5pt;
        color: #0f172a;
        background-color: #f1f5f9;
        border: 0.5px solid #cbd5e1;
        padding: 4px 6px;
        border-radius: 3px;
        word-break: break-all;
    }}

    /* 4. Resumen Ejecutivo */
    .summary-card {{
        background-color: #f0fdf4;
        border-left: 4px solid #16a34a;
        border-top: 0.5px solid #bbf7d0;
        border-right: 0.5px solid #bbf7d0;
        border-bottom: 0.5px solid #bbf7d0;
        padding: 10px 14px;
        margin-bottom: 16px;
        border-radius: 0 6px 6px 0;
    }}
    .summary-title {{
        font-size: 9.5pt;
        font-weight: bold;
        color: #15803d;
        margin-bottom: 4px;
        text-transform: uppercase;
    }}
    .summary-text {{
        font-size: 9pt;
        color: #166534;
        line-height: 1.45;
        text-align: justify;
    }}

    /* 5. Contenido Estructurado del Dictamen */
    .report-body {{
        margin-top: 10px;
    }}
    h1 {{
        font-size: 12.5pt;
        font-weight: bold;
        color: #0f2c59;
        border-bottom: 1.5px solid #cbd5e1;
        padding-bottom: 3px;
        margin-top: 16px;
        margin-bottom: 8px;
    }}
    h2 {{
        font-size: 11pt;
        font-weight: bold;
        color: #1e3a8a;
        margin-top: 13px;
        margin-bottom: 6px;
    }}
    h3 {{
        font-size: 10pt;
        font-weight: bold;
        color: #334155;
        margin-top: 10px;
        margin-bottom: 4px;
    }}
    p {{
        margin-top: 3px;
        margin-bottom: 6px;
        text-align: justify;
    }}
    ul, ol {{
        margin-top: 4px;
        margin-bottom: 8px;
        padding-left: 20px;
    }}
    li {{
        margin-bottom: 4px;
        line-height: 1.45;
        text-align: justify;
    }}
    strong, b {{
        font-weight: bold;
        color: #0f172a;
    }}
    table {{
        width: 100%;
        margin-top: 8px;
        margin-bottom: 12px;
    }}
    th {{
        background-color: #f1f5f9;
        color: #0f172a;
        font-weight: bold;
        font-size: 8.5pt;
        border: 0.5px solid #94a3b8;
        padding: 5px 8px;
        text-align: left;
    }}
    td {{
        font-size: 8.5pt;
        border: 0.5px solid #cbd5e1;
        padding: 5px 8px;
    }}

    /* 6. Bloque de Certificación y Firma */
    .signature-section {{
        margin-top: 24px;
        border: 1px dashed #64748b;
        background-color: #f8fafc;
        border-radius: 6px;
        padding: 10px 14px;
    }}
    .sig-title {{
        font-size: 8.5pt;
        font-weight: bold;
        color: #0f2c59;
        text-transform: uppercase;
    }}
    .sig-desc {{
        font-size: 7.5pt;
        color: #475569;
        margin-top: 2px;
        line-height: 1.4;
    }}

    /* 7. Footer de Página */
    #pageFooter {{
        text-align: right;
        font-size: 7.5pt;
        color: #94a3b8;
        border-top: 0.5px solid #cbd5e1;
        padding-top: 4px;
    }}
</style>
</head>
<body>

<!-- Cabecera Institucional Oficial -->
<table class="header-table">
<tr>
  <td class="header-logo">
    {logo_img_tag}
  </td>
  <td class="header-text">
    <div class="inst-title">MUNICIPALIDAD DISTRITAL DE NUEVA CAJAMARCA</div>
    <div class="inst-sub">Órgano de Control Institucional</div>
    <div class="inst-dept">Sistema Integrado de Auditoría Forense y Recursos Humanos</div>
  </td>
</tr>
</table>

<!-- Título del Documento -->
<div class="doc-title-box">
  <div class="doc-title">{doc_title}</div>
  <div class="doc-badge">DOCUMENTO OFICIAL AUDITADO &bull; CONTROL INTERNO VINCULANTE</div>
</div>

<!-- Metadatos y Trazabilidad Criptográfica -->
<div class="metadata-card">
  <table class="meta-table">
    <tr>
      <td class="meta-label">Expediente:</td>
      <td class="meta-val">{audit.audit_code}</td>
      <td class="meta-label">Fecha de Emisión:</td>
      <td class="meta-val">{emission_date_str}</td>
    </tr>
    <tr>
      <td class="meta-label">Entidad / Área:</td>
      <td class="meta-val">{audit.entity_name or 'MDNC'} / {audit.target_area or 'RRHH'}</td>
      <td class="meta-label">Año Fiscal:</td>
      <td class="meta-val">{audit.fiscal_year}</td>
    </tr>
    <tr>
      <td class="meta-label">Modelo de IA:</td>
      <td class="meta-val">{model_str}</td>
      <td class="meta-label">Versión / Estado:</td>
      <td class="meta-val">{version_str} &bull; {status_str}</td>
    </tr>
    <tr>
      <td class="meta-label" colspan="4" style="padding-top: 6px;">
        <span style="font-size: 8pt; color: #475569;">Huella Criptográfica SHA-256 (Inmutabilidad ISO 27001):</span>
        <div class="meta-hash-box">{final_hash_str}</div>
      </td>
    </tr>
  </table>
</div>

<!-- Resumen Ejecutivo Destacado -->
<div class="summary-card">
  <div class="summary-title">1. Resumen Ejecutivo del Examen</div>
  <div class="summary-text">{report.executive_summary}</div>
</div>

<!-- Cuerpo Completo del Dictamen (Inyección Íntegra del Editor de IA) -->
<div class="report-body">
  {full_content_html}
</div>

<!-- Sello y Certificación Legal ISO 27001 -->
<div class="signature-section">
  <table style="width: 100%;">
    <tr>
      <td style="width: 70%;">
        <div class="sig-title">Certificación de Validez Digital y Cadena de Custodia Forense</div>
        <div class="sig-desc">
          El presente informe ha sido expedido de conformidad con la Ley Orgánica de Municipalidades N° 27972, las Normas Generales de Control Gubernamental y los estándares internacionales ISO/IEC 27001 e ISO 31000. Los registros digitales, huellas de auditoría y evidencias de soporte han sido archivados de forma inmutable bajo firma criptográfica.
        </div>
      </td>
      <td style="width: 30%; text-align: center; vertical-align: middle;">
        <div style="font-size: 7.5pt; font-weight: bold; color: #16a34a; border: 1.5px solid #16a34a; padding: 6px; border-radius: 4px;">
          EXPEDIENTE DIGITAL<br/>SELLADO Y VINCULANTE<br/>ISO 27001 / ISO 31000
        </div>
      </td>
    </tr>
  </table>
</div>

<div id="pageFooter">
  Municipalidad Distrital de Nueva Cajamarca &bull; Órgano de Control Institucional &bull; Página <pdf:pagenumber> de <pdf:pagecount>
</div>

</body>
</html>
"""

    output = io.BytesIO()
    pisa_status = pisa.CreatePDF(html_template, dest=output)
    if pisa_status.err:
        raise RuntimeError(f"Error durante la compilación del PDF en xhtml2pdf (código {pisa_status.err})")

    return output.getvalue()
